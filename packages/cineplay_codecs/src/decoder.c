// Single worker owns all codec state. Commands cross the isolate boundary via
// atomics. Frame and input buffers remain owned until their Dart
// acknowledgement.
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/display.h>
#include <libavutil/time.h>
#include <libswresample/swresample.h>
#include <libswscale/swscale.h>
#include <math.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#define MA_NO_ENGINE
#define MA_NO_RESOURCE_MANAGER
#define MA_NO_GENERATION
#define MA_NO_ENCODING
#define MA_NO_DECODING
#define MA_NO_NODE_GRAPH
#define MINIAUDIO_IMPLEMENTATION
#include "miniaudio.h"
#ifdef _WIN32
#define API __declspec(dllexport)
#else
#define API __attribute__((visibility("default")))
#endif

typedef void (*Notify)(int, int64_t, int64_t);
enum { READ, READY, FRAME, END, ERROR_EVENT, CLOSED, CUE, STEP, BUFFERING };
enum {
  STOP,
  PLAY,
  LOOP,
  VOLUME,
  SPEED,
  SEEK,
  POSITION,
  AUDIO,
  ACK,
  INPUT_BYTES,
  SUB_ID,
  SUB_ACK,
  STEPS,
  LOCAL_FILE,
  COUNT
};
typedef struct {
  char *labels[384], *languages[128];
  int64_t ids[384], frame_us;
  int tracks, chapters, initial_audio;
  char cue[8193];
  int subtitles;
  Notify notify;
  _Atomic int64_t state[COUNT];
  int64_t size, offset, origin, duration, base, clock, start, deadline;
  int max_width, width, height, rotation, speed, video, audio, preview;
  uint8_t *pixels, *input;
  AVFormatContext *fmt;
  AVIOContext *io;
  AVCodecContext *v, *a;
  AVFrame *frame, *previous;
  int decoded, shown, steps;
  int64_t history[65], count, next_video;
  AVPacket *packet;
  struct SwsContext *scale;
  SwrContext *resample;
  ma_device device;
  ma_pcm_rb ring;
  int has_ring, has_device, started;
} Player;

API Player *cp_create(Notify notify, int64_t size, int width, int64_t start) {
  Player *p = calloc(1, sizeof(*p));
  if (!p)
    return NULL;
  p->notify = notify;
  p->size = size;
  p->preview = width > 0;
  p->max_width = width;
  p->start = start;
  p->state[VOLUME] = p->state[SPEED] = p->speed = 1000;
  p->state[SUB_ID] = p->state[SEEK] = p->state[AUDIO] = -1;
  return p;
}
API void cp_set(Player *p, int field, int64_t value) {
  p->state[field] = value;
}
API int64_t cp_get(Player *p, int field) { return p->state[field]; }
API uint8_t *cp_pixels(Player *p) { return p->pixels; }
API int cp_rotation(Player *p) { return p->rotation; }
API void cp_free(Player *p) {
  for (int i = 0; i < 384; i++)
    av_free(p->labels[i]);
  for (int i = 0; i < 128; i++)
    av_free(p->languages[i]);
  av_free(p->input);
  av_free(p->pixels);
  free(p);
}

static int interrupted(void *opaque) {
  Player *p = opaque;
  return p->state[STOP] || (p->deadline && av_gettime_relative() > p->deadline);
}
static int read_bytes(void *opaque, uint8_t *buf, int count) {
  Player *p = opaque;
  if (interrupted(p))
    return AVERROR_EXIT;
  if (p->offset >= p->size)
    return AVERROR_EOF;
  count = FFMIN(count, p->size - p->offset);
  count = FFMIN(count, 262144);
  p->state[INPUT_BYTES] = 0;
  p->notify(READ, p->offset, count);
  int64_t waiting = p->clock && p->state[PLAY] ? av_gettime_relative() : 0;
  int buffering = 0;
  while (!p->state[INPUT_BYTES]) {
    if (waiting && !buffering && av_gettime_relative() - waiting > 150000) {
      p->notify(BUFFERING, 1, 0);
      buffering = 1;
    }
    if (interrupted(p))
      return AVERROR_EXIT;
    av_usleep(1000);
  }
  if (buffering) {
    p->clock += av_gettime_relative() - waiting;
    p->notify(BUFFERING, 0, 0);
  }
  int n = p->state[INPUT_BYTES];
  if (n <= 0)
    return AVERROR(EIO);
  memcpy(buf, p->input, n);
  p->offset += n;
  return n;
}
// Caller checks the live session before supplying bytes. The worker never
// reuses or frees the target while a read is outstanding.
API void cp_supply(Player *p, const uint8_t *data, int count) {
  if (count > 0)
    memcpy(p->input, data, count);
  p->state[INPUT_BYTES] = count;
}
static int64_t seek_bytes(void *opaque, int64_t off, int whence) {
  Player *p = opaque;
  whence &= ~AVSEEK_FORCE;
  if (whence == AVSEEK_SIZE)
    return p->size;
  int64_t base = whence == SEEK_SET   ? 0
                 : whence == SEEK_CUR ? p->offset
                 : whence == SEEK_END ? p->size
                                      : -1;
  if (base < 0 || off < -base || off > p->size - base)
    return AVERROR(EINVAL);
  return p->offset = base + off;
}
static AVCodecContext *open_track(Player *p, int index) {
  if (index < 0 || index >= (int)p->fmt->nb_streams)
    return NULL;
  AVCodecParameters *par = p->fmt->streams[index]->codecpar;
  const AVCodec *codec = par->codec_id == AV_CODEC_ID_AV1
                             ? avcodec_find_decoder_by_name("libdav1d")
                             : avcodec_find_decoder(par->codec_id);
  if (!codec)
    return NULL;
  AVCodecContext *ctx = avcodec_alloc_context3(codec);
  if (!ctx || avcodec_parameters_to_context(ctx, par) < 0)
    goto fail;
  ctx->max_pixels = 4096 * 2304;
  ctx->thread_count = p->preview ? 1 : 3;
  if (avcodec_open2(ctx, codec, NULL) >= 0)
    return ctx;
fail:
  avcodec_free_context(&ctx);
  return NULL;
}

static void output(ma_device *device, void *out, const void *in,
                   ma_uint32 frames) {
  (void)in;
  Player *p = device->pUserData;
  float *dst = out;
  float gain = p->state[VOLUME] / 1000.f;
  while (frames && p->state[PLAY]) {
    ma_uint32 n = frames;
    void *src;
    if (ma_pcm_rb_acquire_read(&p->ring, &n, &src) != MA_SUCCESS || !n)
      break;
    for (unsigned i = 0; i < n * 2; i++)
      *dst++ = ((float *)src)[i] * gain;
    ma_pcm_rb_commit_read(&p->ring, n);
    frames -= n;
  }
  memset(dst, 0, frames * sizeof(float) * 2);
}
static int sound(Player *p, AVFrame *f) {
  if (!p->has_device) {
    ma_device_config cfg = ma_device_config_init(ma_device_type_playback);
    cfg.playback.format = ma_format_f32;
    cfg.playback.channels = 2;
    cfg.sampleRate = 48000;
    cfg.dataCallback = output;
    cfg.pUserData = p;
    if (!p->has_ring) {
      if (ma_pcm_rb_init(ma_format_f32, 2, 48000, NULL, NULL, &p->ring) !=
          MA_SUCCESS)
        return -1;
      p->has_ring = 1;
    }
    if (ma_device_init(NULL, &cfg, &p->device) != MA_SUCCESS)
      return -1;
    p->has_device = 1;
  }
  if (!p->started) {
    if (ma_device_start(&p->device) != MA_SUCCESS)
      return -1;
    p->started = 1;
    p->clock = av_gettime_relative();
    p->base = p->state[POSITION];
  }
  if (!p->resample) {
    AVChannelLayout stereo = AV_CHANNEL_LAYOUT_STEREO;
    if (swr_alloc_set_opts2(&p->resample, &stereo, AV_SAMPLE_FMT_FLT,
                            48000000 / p->speed, &f->ch_layout, f->format,
                            f->sample_rate, 0, NULL) < 0 ||
        swr_init(p->resample) < 0)
      return -1;
  }
  int capacity = swr_get_out_samples(p->resample, f->nb_samples);
  if (capacity < 1 || capacity > 480000)
    return -1;
  float *samples = av_malloc_array(capacity, 2 * sizeof(float));
  if (!samples)
    return -1;
  int n = swr_convert(p->resample, (uint8_t **)&samples, capacity,
                      (const uint8_t **)f->extended_data, f->nb_samples);
  for (int i = 0;
       i < n && p->state[PLAY] && !p->state[STOP] && p->state[SEEK] < 0;) {
    ma_uint32 chunk = n - i;
    void *dst;
    if (ma_pcm_rb_acquire_write(&p->ring, &chunk, &dst) != MA_SUCCESS)
      break;
    if (!chunk) {
      av_usleep(2000);
      continue;
    }
    memcpy(dst, samples + i * 2, chunk * 2 * sizeof(float));
    ma_pcm_rb_commit_write(&p->ring, chunk);
    i += chunk;
  }
  av_free(samples);
  return n < 0 ? -1 : 0;
}
static int picture(Player *p, AVFrame *f) {
  if (p->state[ACK])
    return 0; // consumer still displaying the preceding frame
  p->scale = sws_getCachedContext(p->scale, f->width, f->height, f->format,
                                  p->width, p->height, AV_PIX_FMT_RGBA,
                                  SWS_BILINEAR, NULL, NULL, NULL);
  if (!p->scale)
    return -1;
  int stride[4] = {p->width * 4};
  uint8_t *dst[4] = {p->pixels};
  if (sws_scale(p->scale, (const uint8_t *const *)f->data, f->linesize, 0,
                f->height, dst, stride) < 1)
    return -1;
  p->state[ACK] = 1;
  p->shown = 1;
  p->notify(FRAME, ((int64_t)p->width << 32) | p->height, p->start);
  return 0;
}
static int seek(Player *p, int64_t time) {
  if (p->started) {
    ma_device_stop(&p->device);
    p->started = 0;
  }
  if (p->has_ring)
    ma_pcm_rb_reset(&p->ring);
  swr_free(&p->resample);
  int64_t preroll = 1500000;
  if (p->steps < 0 && p->v) {
    AVRational rate =
        av_guess_frame_rate(p->fmt, p->fmt->streams[p->video], NULL);
    if (rate.num > 0 && rate.den > 0)
      preroll += av_rescale_q(-p->steps, av_inv_q(rate), AV_TIME_BASE_Q);
  }
  if (av_seek_frame(p->fmt, -1, FFMAX(0, time - preroll) + p->origin,
                    AVSEEK_FLAG_BACKWARD) < 0)
    return -1;
  if (p->a)
    avcodec_flush_buffers(p->a);
  if (p->v)
    avcodec_flush_buffers(p->v);
  p->base = p->start = p->state[POSITION] = time;
  p->clock = 0;
  p->shown = 0;
  p->next_video = 0;
  av_frame_unref(p->previous);
  return 0;
}

// Only decoded presentation timestamps are ordered for streams with B frames.
// Remember at most the current frame and 64 preceding frames.
static int step(Player *p, int64_t t) {
  if (t < 0 || (p->count && t <= p->history[(p->count - 1) % 65]))
    return 0;
  if (t > p->start) {
    if (p->steps < 0) {
      int64_t index = FFMAX(0, p->count - 1 + p->steps);
      p->notify(STEP, p->count ? p->history[index % 65] : t, 0);
      return 1;
    }
    if (--p->steps == 0) {
      p->notify(STEP, t, 0);
      return 1;
    }
  }
  p->history[p->count++ % 65] = t;
  return 0;
}

static int decode(Player *p, AVCodecContext *ctx, AVPacket *packet) {
  if (!ctx)
    return 0;
  if (avcodec_send_packet(ctx, packet) < 0)
    return 0;
  AVFrame *f = p->frame;
  int video = ctx == p->v;
  AVStream *stream = p->fmt->streams[video ? p->video : p->audio];
  while (avcodec_receive_frame(ctx, f) >= 0) {
    if (interrupted(p))
      return -1;
    if (video || !p->v)
      p->decoded = 1;
    int64_t t = f->best_effort_timestamp;
    // MPEG program streams often omit timestamps on trailing pictures.
    // Continue an established timeline instead of jumping back to the seek.
    if (t != AV_NOPTS_VALUE)
      t = av_sat_sub64(av_rescale_q(t, stream->time_base, AV_TIME_BASE_Q),
                       p->origin);
    else if (video && p->next_video > 0)
      t = p->next_video;
    else if (p->steps)
      return -1;
    else
      t = p->start;
    int64_t span = av_rescale_q(f->duration, stream->time_base, AV_TIME_BASE_Q);
    if (video && span > 0)
      p->next_video = av_sat_add64(t, span);
    if (p->steps) {
      if (step(p, t))
        return 1;
      continue;
    }
    // Packet duration can be nominal or missing. While seeking, retain the
    // last frame before the target until the next presentation timestamp.
    if (video && !p->shown) {
      if (t < p->start) {
        av_frame_unref(p->previous);
        av_frame_move_ref(p->previous, f);
        continue;
      }
      while (p->state[ACK] && !interrupted(p))
        av_usleep(1000);
      if (interrupted(p))
        return -1;
      AVFrame *first = t > p->start && p->previous->buf[0] ? p->previous : f;
      if (picture(p, first) < 0)
        return -1;
      av_frame_unref(p->previous);
      if (p->preview)
        return 1;
      if (first == f)
        continue;
    }
    if (!video && (t + FFMAX(1, span) <= p->start ||
                   (p->v && !p->shown && !p->state[PLAY])))
      continue;
    while (!p->state[STOP] && p->state[SEEK] < 0) {
      if (!p->state[PLAY]) {
        p->clock = 0;
        if (p->started) {
          ma_device_stop(&p->device);
          p->started = 0;
        }
        av_usleep(5000);
        continue;
      }
      int64_t now = av_gettime_relative();
      if (!p->clock) {
        p->clock = now;
        p->base = p->state[POSITION];
      }
      int64_t pos = p->base + (now - p->clock) * p->speed / 1000;
      if (p->speed != p->state[SPEED]) {
        p->speed = p->state[SPEED];
        p->base = pos;
        p->clock = now;
        swr_free(&p->resample);
      }
      p->state[POSITION] = p->duration ? FFMIN(pos, p->duration) : pos;
      if (t - pos < (video ? 2000 : 80000) || t - pos > 5000000)
        break;
      av_usleep(2000);
    }
    if (p->state[STOP] || p->state[SEEK] >= 0)
      return 0;
    if (video) {
      if (t + 120000 >= p->state[POSITION] && picture(p, f) < 0)
        return -1;
    } else if (sound(p, f) < 0)
      return -1;
  }
  return 0;
}

static char *tag(AVDictionary *dict, const char *key, const char *fallback) {
  const AVDictionaryEntry *entry = av_dict_get(dict, key, NULL, 0);
  return av_strndup(entry ? entry->value : fallback, 512);
}
static void metadata(Player *p) {
  p->initial_audio = p->audio;
  if (p->video >= 0) {
    AVRational rate =
        av_guess_frame_rate(p->fmt, p->fmt->streams[p->video], NULL);
    if (rate.num > 0 && rate.den > 0)
      p->frame_us = av_rescale_q(1, av_inv_q(rate), AV_TIME_BASE_Q);
  }
  for (unsigned i = 0; i < p->fmt->nb_streams && p->tracks < 64; i++) {
    AVStream *s = p->fmt->streams[i];
    int n;
    if (s->codecpar->codec_type == AVMEDIA_TYPE_AUDIO)
      n = p->tracks++;
    else if (s->codecpar->codec_type == AVMEDIA_TYPE_SUBTITLE &&
             p->subtitles < 64) {
      switch (s->codecpar->codec_id) {
      case AV_CODEC_ID_SUBRIP:
      case AV_CODEC_ID_WEBVTT:
      case AV_CODEC_ID_TEXT:
      case AV_CODEC_ID_MOV_TEXT:
      case AV_CODEC_ID_ASS:
      case AV_CODEC_ID_SSA:
        break;
      default:
        continue;
      }
      n = 64 + p->subtitles++;
    } else
      continue;
    p->ids[n] = i;
    p->labels[n] =
        tag(s->metadata, "title", avcodec_get_name(s->codecpar->codec_id));
    p->languages[n] = tag(s->metadata, "language", "");
  }
  for (unsigned i = 0; i < p->fmt->nb_chapters && p->chapters < 256; i++) {
    AVChapter *c = p->fmt->chapters[i];
    if (c->time_base.den <= 0 || c->time_base.num <= 0)
      continue;
    int n = 128 + p->chapters++;
    p->ids[n] = av_rescale_q(c->start, c->time_base, AV_TIME_BASE_Q);
    p->labels[n] = tag(c->metadata, "title", "");
  }
}
API const char *cp_label(Player *p, int i) {
  if (i == -129)
    return p->cue;
  return i < 0 ? p->languages[-i - 1] : p->labels[i];
}
API int64_t cp_info(Player *p, int i) {
  switch (i) {
  case -1:
    return p->tracks;
  case -2:
    return p->chapters;
  case -3:
    return p->frame_us;
  case -4:
    return p->initial_audio;
  case -5:
    return p->subtitles;
  default:
    return p->ids[i];
  }
}

// Only copy supported text packets. Do not load embedded fonts, pictures,
// styles, file references or external resources from subtitle data.
static void subtitle(Player *p, AVPacket *pkt) {
  if (pkt->size <= 0 || pkt->size > 8192 || pkt->pts == AV_NOPTS_VALUE)
    return;
  AVStream *s = p->fmt->streams[pkt->stream_index];
  const uint8_t *text = pkt->data;
  int length = pkt->size;
  if (s->codecpar->codec_id == AV_CODEC_ID_MOV_TEXT) {
    if (length < 2)
      return;
    length = FFMIN(length - 2, text[0] * 256 + text[1]);
    text += 2;
  } else if (s->codecpar->codec_id == AV_CODEC_ID_ASS ||
             s->codecpar->codec_id == AV_CODEC_ID_SSA) {
    for (int i = 0; i < 8; i++) {
      const uint8_t *comma = memchr(text, ',', length);
      if (!comma)
        return;
      length -= comma + 1 - text;
      text = comma + 1;
    }
  }
  int64_t t = av_rescale_q(pkt->pts, s->time_base, AV_TIME_BASE_Q) - p->origin;
  int64_t span = av_rescale_q(pkt->duration, s->time_base, AV_TIME_BASE_Q);
  while (p->state[SUB_ACK] && !p->state[STOP])
    av_usleep(1000);
  if (p->state[STOP])
    return;
  memcpy(p->cue, text, length);
  p->cue[length] = 0;
  p->state[SUB_ACK] = 1;
  p->notify(CUE, t, span);
}

// A sparse final PES timestamp can truncate the demuxer's duration estimate.
// For small local program streams, also measure the video packet durations.
// Limit both bytes and packets. Never make a second pass on a range reader.
static int measure_program_stream(Player *p) {
  if (!p->state[LOCAL_FILE] || p->video < 0 || p->size > 2 * 1024 * 1024 ||
      strcmp(p->fmt->iformat->name, "mpeg") != 0)
    return 0;
  int64_t ticks = 0;
  for (int i = 0; i < 4096; ++i) {
    if (interrupted(p))
      return -1;
    int result = av_read_frame(p->fmt, p->packet);
    if (result < 0) {
      if (result == AVERROR_EOF) {
        int64_t us = av_rescale_q(ticks, p->fmt->streams[p->video]->time_base,
                                  AV_TIME_BASE_Q);
        if (us > p->duration && us <= 3600LL * AV_TIME_BASE)
          p->duration = us;
      }
      break;
    }
    if (p->packet->stream_index == p->video && p->packet->duration > 0)
      ticks = av_sat_add64(ticks, p->packet->duration);
    av_packet_unref(p->packet);
  }
  avformat_flush(p->fmt);
  return avio_seek(p->io, 0, SEEK_SET) < 0 ? -1 : 0;
}

static int run(Player *p) {
  p->deadline = av_gettime_relative() + (p->preview ? 12000000 : 30000000);
  p->fmt = avformat_alloc_context();
  p->frame = av_frame_alloc();
  p->previous = av_frame_alloc();
  p->steps = p->state[STEPS];
  p->packet = av_packet_alloc();
  p->input = av_malloc(262144);
  uint8_t *buf = av_malloc(262144);
  if (!buf)
    return -1;
  p->io = avio_alloc_context(buf, 262144, 0, p, read_bytes, NULL, seek_bytes);
  if (!p->io) {
    av_free(buf);
    return -1;
  }
  if (!p->fmt || !p->frame || !p->previous || !p->packet || !p->input)
    return -1;
  p->fmt->pb = p->io;
  p->fmt->flags |= AVFMT_FLAG_CUSTOM_IO;
  p->fmt->max_streams = 64;
  p->fmt->probesize = 4 * 1024 * 1024;
  p->fmt->max_analyze_duration = 3000000;
  p->fmt->interrupt_callback = (AVIOInterruptCB){interrupted, p};
  if (avformat_open_input(&p->fmt, NULL, NULL, NULL) < 0 ||
      avformat_find_stream_info(p->fmt, NULL) < 0)
    return -1;
  p->duration = FFMAX(0, p->fmt->duration);
  p->origin = p->fmt->start_time == AV_NOPTS_VALUE ? 0 : p->fmt->start_time;
  p->video = av_find_best_stream(p->fmt, AVMEDIA_TYPE_VIDEO, -1, -1, NULL, 0);
  p->audio = av_find_best_stream(p->fmt, AVMEDIA_TYPE_AUDIO, -1, -1, NULL, 0);
  if (measure_program_stream(p) < 0)
    return -1;
  if (p->max_width < 0) {
    metadata(p);
    p->notify(READY, p->duration, 0);
    return 0;
  }
  if (p->video >= 0 &&
      !(p->fmt->streams[p->video]->disposition & AV_DISPOSITION_ATTACHED_PIC)) {
    p->v = open_track(p, p->video);
    if (!p->v || p->v->width <= 0 || p->v->height <= 0 || p->v->width > 8192 ||
        p->v->height > 8192)
      return -1;
    const AVPacketSideData *side =
        av_packet_side_data_get(p->v->coded_side_data, p->v->nb_coded_side_data,
                                AV_PKT_DATA_DISPLAYMATRIX);
    if (side && side->size >= 9 * sizeof(int32_t)) {
      double angle = av_display_rotation_get((int32_t *)side->data);
      if (isfinite(angle))
        p->rotation = (360 - (int)round(angle / 90) * 90) % 360;
    }
    // Convert non-square source pixels to square display pixels before
    // applying rotation and preview constraints.
    AVRational sar =
        av_guess_sample_aspect_ratio(p->fmt, p->fmt->streams[p->video], NULL);
    double width = p->v->width, height = p->v->height;
    if (sar.num > 0 && sar.den > 0)
      width *= av_q2d(sar);
    double axis = p->rotation % 180 ? height : width;
    double factor = p->preview ? fmin(1, p->max_width / axis) : 1;
    factor = fmin(factor, (p->preview ? 4096. : 3840.) / fmax(width, height));
    p->width = FFMAX(1, (int)round(factor * width));
    p->height = FFMAX(1, (int)round(factor * height));
    p->pixels = av_malloc((size_t)p->width * p->height * 4 + 64);
    if (!p->pixels)
      return -1;
  }
  if (!p->preview)
    p->a = open_track(p, p->audio);
  if (!p->v && !p->a)
    return -1;
  if (p->duration)
    p->start = FFMIN(p->start, FFMAX(0, p->duration - 1000));
  if (p->start > 0 && seek(p, p->start) < 0)
    return -1;
  if (!p->preview) {
    p->deadline = 0;
    metadata(p);
    p->notify(READY, p->duration, ((int64_t)p->width << 32) | p->height);
  }
  int ended = 0;
  while (!interrupted(p)) {
    int64_t target = atomic_exchange(&p->state[SEEK], -1);
    if (target >= 0) {
      int track = atomic_exchange(&p->state[AUDIO], -1);
      if (track == -2 && p->v) {
        avcodec_free_context(&p->a);
        p->audio = -1;
      } else if (track >= 0 && track != p->audio) {
        AVCodecContext *next = open_track(p, track);
        if (!next)
          return -1;
        avcodec_free_context(&p->a);
        p->a = next;
        p->audio = track;
      }
      // A paused seek to duration must still produce the final picture.
      if (seek(p, target) < 0)
        return -1;
      ended = 0;
    }
    if (ended) {
      av_usleep(5000);
      continue;
    }
    int result = av_read_frame(p->fmt, p->packet);
    if (result < 0) {
      if (result != AVERROR_EOF)
        return -1;
      int drain = decode(p, p->v, NULL);
      if (drain != 0)
        return drain;
      if (p->steps && p->count) {
        int64_t index = FFMAX(0, p->count - 1 + FFMIN(0, p->steps));
        p->notify(STEP, p->history[index % 65], 0);
        return 1;
      }
      if (p->previous->buf[0]) {
        while (p->state[ACK] && !interrupted(p))
          av_usleep(1000);
        if (interrupted(p) || picture(p, p->previous) < 0)
          return -1;
        av_frame_unref(p->previous);
        if (p->preview)
          return 1;
      }
      if (p->preview || decode(p, p->a, NULL) < 0 || !p->decoded)
        return -1;
      while (!p->state[PLAY] && !p->state[STOP] && p->state[SEEK] < 0)
        av_usleep(5000);
      while (p->started && p->state[PLAY] && !p->state[STOP] &&
             p->state[SEEK] < 0 && ma_pcm_rb_available_read(&p->ring))
        av_usleep(2000);
      if (p->state[SEEK] >= 0)
        continue;
      if (p->state[LOOP]) {
        if (seek(p, 0) < 0)
          return -1;
        continue;
      }
      ended = 1;
      p->state[PLAY] = 0;
      p->state[POSITION] = p->duration;
      p->notify(END, 0, 0);
      continue;
    }
    int index = p->packet->stream_index;
    if (index == p->state[SUB_ID])
      subtitle(p, p->packet);
    AVCodecContext *ctx = index == p->video   ? p->v
                          : index == p->audio ? p->a
                                              : NULL;
    int out = decode(p, ctx, p->packet);
    av_packet_unref(p->packet);
    if (out != 0)
      return out;
  }
  return -1;
}

API void cp_run(Player *p) {
  av_log_set_level(AV_LOG_QUIET);
  if (run(p) < 0 && !p->state[STOP])
    p->notify(ERROR_EVENT, 0, 0);
  if (p->has_device)
    ma_device_uninit(&p->device);
  if (p->has_ring)
    ma_pcm_rb_uninit(&p->ring);
  swr_free(&p->resample);
  sws_freeContext(p->scale);
  avcodec_free_context(&p->a);
  avcodec_free_context(&p->v);
  av_packet_free(&p->packet);
  av_frame_free(&p->frame);
  av_frame_free(&p->previous);
  avformat_close_input(&p->fmt);
  if (p->io)
    av_freep(&p->io->buffer);
  avio_context_free(&p->io);
  p->notify(CLOSED, 0, 0);
}

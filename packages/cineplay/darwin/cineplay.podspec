Pod::Spec.new do |s|
  s.name = 'cineplay'
  s.version = '1.0.0'
  s.summary = 'Native scrub previews for Cineplay.'
  s.homepage = 'https://github.com/iebb/cineplay'
  s.license = { :type => 'BSD-3-Clause', :file => '../LICENSE' }
  s.author = 'Cineplay contributors'
  s.source = { :path => '.' }
  s.source_files = 'cineplay/Sources/cineplay/**/*'
  s.ios.deployment_target = '14.0'
  s.osx.deployment_target = '12.0'
  s.ios.dependency 'Flutter'
  s.osx.dependency 'FlutterMacOS'
  s.swift_version = '5.0'
end

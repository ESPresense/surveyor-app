Pod::Spec.new do |s|
  s.name = 'SurveyorTracking'
  s.version = '0.1.0'
  s.summary = 'LiDAR-backed ARKit pose recording for ESPresense Surveyor'
  s.description = s.summary
  s.author = 'ESPresense contributors'
  s.homepage = 'https://github.com/ESPresense/surveyor-app'
  s.license = { :type => 'PolyForm-Perimeter-1.0.1', :file => '../../../LICENSE' }
  s.platforms = { :ios => '16.0' }
  s.source = { :git => 'https://github.com/ESPresense/surveyor-app.git' }
  s.static_framework = true
  s.dependency 'ExpoModulesCore'
  s.frameworks = 'ARKit', 'AVFoundation'
  s.swift_version = '5.9'
  s.source_files = '**/*.{h,m,mm,swift}'
end

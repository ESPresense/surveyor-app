# Run only against the staged upstream project, never the pinned submodule.
gem 'xcodeproj', '1.19.0'
require 'xcodeproj'
require 'fileutils'
require 'yaml'
root = File.expand_path('../..', __dir__)
staging = File.join(root, '.build/native/rtabmap/app/ios')
project = Xcodeproj::Project.open(File.join(staging, 'RTABMapApp.xcodeproj'))
identity = YAML.safe_load(File.read(File.join(root, 'app.yaml')))
store = identity.fetch('appStore')
ios = identity.fetch('ios')
target = project.targets.find { |t| t.name == 'RTABMapApp' }
target.build_configurations.each do |config|
  config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = store.fetch('bundle')
  config.build_settings['DEVELOPMENT_TEAM'] = ''
  config.build_settings['CODE_SIGN_STYLE'] = 'Automatic'
  config.build_settings['MARKETING_VERSION'] = ios.fetch('marketingVersion')
  config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = ios.fetch('deploymentTarget')
end
group = project.main_group.find_subpath('Surveyor', true)
group.path = 'Surveyor'
FileUtils.mkdir_p(File.join(staging, 'Surveyor'))
target.source_build_phase.files.to_a.each do |file|
  name = file.file_ref.display_name
  file.remove_from_project if name.end_with?('.swift') && name != 'RTABMap.swift'
end
target.resources_build_phase.files.to_a.each do |file|
  file.remove_from_project if %w[Settings.bundle Main.storyboard LaunchScreen.storyboard].include?(file.file_ref.display_name)
end
Dir[File.join(root, 'native/Sources/SurveyorCore/*.swift'), File.join(root, 'native/Overlay/*.{swift,cpp,h}')].each do |source|
  name = File.basename(source)
  FileUtils.cp(source, File.join(staging, 'Surveyor', name))
  reference = group.files.find { |f| f.path == name } || group.new_file(name)
  target.source_build_phase.add_file_reference(reference, true) unless name.end_with?('.h')
end
{
  'PrivacyInfo.xcprivacy' => File.join(root, 'native/Resources/PrivacyInfo.xcprivacy'),
  'APPLICATION-LICENSE.txt' => File.join(root, 'LICENSE'),
  'THIRD-PARTY-NOTICES.txt' => File.join(root, 'THIRD_PARTY_NOTICES.md'),
  'RTAB-MAP-LICENSE.txt' => File.join(root, 'vendor/rtabmap/LICENSE')
}.each do |name, source|
  FileUtils.cp(source, File.join(staging, 'Surveyor', name))
  reference = group.files.find { |f| f.path == name } || group.new_file(name)
  target.resources_build_phase.add_file_reference(reference, true)
end
project.save

require 'cfpropertylist'
info_path = File.join(staging, 'RTABMapApp/Info.plist')
info = CFPropertyList::List.new(file: info_path)
values = CFPropertyList.native_types(info.value)
values['CFBundleDisplayName'] = ios.fetch('displayName')
values['CFBundleName'] = ios.fetch('bundleName')
values['ITSAppUsesNonExemptEncryption'] = false
values['UIRequiredDeviceCapabilities'] = ['arm64', 'arkit', 'opengles-2']
%w[UIApplicationSceneManifest UIMainStoryboardFile UILaunchStoryboardName NSLocationWhenInUseUsageDescription].each { |key| values.delete(key) }
values['UILaunchScreen'] = {}
values['NSCameraUsageDescription'] = 'Use the rear camera and LiDAR to map walls and locate your phone on a saved floor plan.'
info.value = CFPropertyList.guess(values)
info.save(info_path, CFPropertyList::List::FORMAT_XML)

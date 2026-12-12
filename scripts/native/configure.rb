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
Dir[File.join(root, 'native/Sources/SurveyorCore/*.swift'), File.join(root, 'native/Overlay/*.swift')].each do |source|
  name = File.basename(source)
  FileUtils.cp(source, File.join(staging, 'Surveyor', name))
  reference = group.files.find { |f| f.path == name } || group.new_file(name)
  target.source_build_phase.add_file_reference(reference, true)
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
path = File.join(staging, 'RTABMapApp/ViewController.swift')
text = File.read(path)
replacements = {
  '    private let session = ARSession()' => "    private let surveyorHUD = SurveyorHUD()\n    private let session = ARSession()",
  '            SKStoreReviewController.requestReviewInCurrentScene()' => '            // Surveyor evaluation builds do not request App Store reviews.',
  '        let value = rtabmap?.render()' => "        let value = rtabmap?.render()\n        if let position = rtabmap?.surveyorCameraPosition() {\n            surveyorHUD.consumeMapPosition(x: position.x, y: position.y, z: position.z, acceptedMatch: false)\n        } else {\n            surveyorHUD.clearMapPosition()\n        }",
  '        super.viewDidLoad()' => "        super.viewDidLoad()\n        surveyorHUD.install(on: view)",
  '        var status = ""' => "        surveyorHUD.consume(frame)\n        var status = \"\"",
  '        // Present an error message to the user.' => "        surveyorHUD.invalidate()\n        // Present an error message to the user.",
  '            self.statusLabel.text = ""' => "            self.surveyorHUD.consumeMapPosition(x: x, y: y, z: z, acceptedMatch: loopClosureId > 0)\n            self.statusLabel.text = \"\"",
  '        print("State: \\(state)")' => "        surveyorHUD.setMode(state == .STATE_MAPPING ? \"mapping\" : state == .STATE_VISUALIZING_CAMERA ? \"localizing\" : \"idle\", database: openedDatabasePath)\n        print(\"State: \\(state)\")"
}
replacements.each do |from, to|
  raise "Upstream integration point changed: #{from}" unless text.scan(from).length == 1
  text = text.sub(from, to)
end
File.write(path, text)

rtab_path = File.join(staging, 'RTABMapApp/RTABMap.swift')
rtab_text = File.read(rtab_path)
from = "    func render() -> Int {"
to = <<~SWIFT
    func surveyorCameraPosition() -> SIMD3<Float>? {
        var xyz = [Float](repeating: 0, count: 3)
        guard getSurveyorCameraPositionNative(native_rtabmap, &xyz) else { return nil }
        return SIMD3(xyz[0], xyz[1], xyz[2])
    }
    func render() -> Int {
SWIFT
raise 'Upstream render interface changed' unless rtab_text.scan(from).length == 1
File.write(rtab_path, rtab_text.sub(from, to))

require 'cfpropertylist'
info_path = File.join(staging, 'RTABMapApp/Info.plist')
info = CFPropertyList::List.new(file: info_path)
values = CFPropertyList.native_types(info.value)
values['CFBundleDisplayName'] = ios.fetch('displayName')
values['CFBundleName'] = ios.fetch('bundleName')
values['ITSAppUsesNonExemptEncryption'] = false
values['UIRequiredDeviceCapabilities'] = ['arm64', 'arkit', 'opengles-2']
info.value = CFPropertyList.guess(values)
info.save(info_path, CFPropertyList::List::FORMAT_XML)

Pod::Spec.new do |s|
  s.name = 'base_kit'
  s.version = '1.0.0'
  s.summary = 'Abandoft filesystem, preference and URL services.'
  s.homepage = 'https://abandoft.com'
  s.author = 'Abandoft'
  s.license = { :type => 'MIT', :file => '../LICENSE' }
  s.source = { :path => '.' }
  s.source_files = 'base_kit/Sources/base_kit/*.swift'
  s.resource_bundles = { 'base_kit_privacy' => ['base_kit/Sources/base_kit/PrivacyInfo.xcprivacy'] }
  s.ios.dependency 'Flutter'
  s.osx.dependency 'FlutterMacOS'
  s.ios.deployment_target = '13.0'
  s.osx.deployment_target = '10.15'
  s.swift_version = '5.0'
end

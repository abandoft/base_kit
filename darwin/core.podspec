Pod::Spec.new do |s|
  s.name = 'core'
  s.version = '1.0.0'
  s.summary = 'Abandoft filesystem, preference and URL services.'
  s.homepage = 'https://abandoft.com'
  s.author = 'Abandoft'
  s.license = { :type => 'Copyright', :text => 'Copyright Abandoft.' }
  s.source = { :path => '.' }
  s.source_files = 'core/Sources/core/*.swift'
  s.resource_bundles = { 'core_privacy' => ['core/Sources/core/PrivacyInfo.xcprivacy'] }
  s.ios.dependency 'Flutter'
  s.osx.dependency 'FlutterMacOS'
  s.ios.deployment_target = '13.0'
  s.osx.deployment_target = '10.15'
  s.swift_version = '5.0'
end

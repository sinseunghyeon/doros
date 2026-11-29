Pod::Spec.new do |s|
  s.name             = 'doros_platform'
  s.version          = '0.1.0'
  s.summary          = 'Local platform plugin for Doros.'
  s.description      = 'Local platform plugin for Doros.'
  s.homepage         = 'https://github.com/sinseunghyeon/doros'
  s.license          = { :type => 'Proprietary' }
  s.author           = { 'Doros' => 'dev@doros.local' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.swift_version    = '5.0'
end

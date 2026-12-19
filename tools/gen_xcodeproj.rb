#!/usr/bin/env ruby
# 用 xcodeproj gem 生成现成的 TianYan.xcodeproj（等价于 project.yml）
require 'xcodeproj'
require 'fileutils'

ROOT = File.expand_path(ARGV[0] || '.')
PROJ_PATH = File.join(ROOT, 'TianYan.xcodeproj')

FileUtils.rm_rf(PROJ_PATH)
project = Xcodeproj::Project.new(PROJ_PATH)

# ---------- 工程级设置 ----------
project.root_object.attributes['LastUpgradeCheck'] = '1600'
project.build_configurations.each do |config|
  bs = config.build_settings
  bs['SDKROOT'] = 'iphoneos'
  bs['IPHONEOS_DEPLOYMENT_TARGET'] = '16.0'
  bs['SWIFT_VERSION'] = '5.0'
  bs['MARKETING_VERSION'] = '1.0.0'
  bs['CURRENT_PROJECT_VERSION'] = '1'
  bs['CODE_SIGN_STYLE'] = 'Automatic'
  bs['ENABLE_USER_SCRIPT_SANDBOXING'] = 'NO'
  bs['CLANG_ENABLE_MODULES'] = 'YES'
  bs['ALWAYS_SEARCH_USER_PATHS'] = 'NO'
  bs['SWIFT_OPTIMIZATION_LEVEL'] = '-Onone' if config.name == 'Debug'
  bs['SWIFT_COMPILATION_MODE'] = 'wholemodule' if config.name == 'Release'
end

# ---------- 分组 ----------
main = project.main_group
g_app  = main.new_group('TianYan', 'TianYan')
g_ovl  = g_app.new_group('Overlay', 'Overlay')
g_sha  = main.new_group('Shared', 'Shared')
g_bc   = main.new_group('Broadcast', 'Broadcast')

app_swift = %w[TianYanApp.swift AppDelegate.swift AppState.swift ContentView.swift
               MainView.swift Theme.swift IntroView.swift RadarRenderer.swift
               PIPRadarController.swift].map { |f| g_app.new_file(f) }
ovl_src   = %w[OverlayWindow.swift FloatingBall.swift ControlPanel.swift
               OverlayCanvasView.swift OverlayCoordinator.swift].map { |f| g_ovl.new_file(f) }
ovl_objc  = [g_ovl.new_file('OverlayLoader.m')]
sha_src   = %w[ColorSettings.swift DetectionEngine.swift SharedFrameStore.swift].map { |f| g_sha.new_file(f) }
bc_src    = [g_bc.new_file('SampleHandler.swift')]

# 只在 Xcode 里显示、不参与编译
g_app.new_file('Info.plist')
g_app.new_file('TianYan.entitlements')
g_bc.new_file('Info.plist')
g_bc.new_file('TianYanBroadcast.entitlements')

# ---------- 主 App ----------
app = project.new_target(:application, 'TianYan', :ios, '16.0')
app.add_file_references(app_swift + ovl_src + ovl_objc + sha_src)
app.build_configurations.each do |config|
  bs = config.build_settings
  bs['PRODUCT_NAME'] = 'TianYan'
  bs['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.cola.tianyan'
  bs['INFOPLIST_FILE'] = 'TianYan/Info.plist'
  bs['GENERATE_INFOPLIST_FILE'] = 'NO'
  bs['CODE_SIGN_ENTITLEMENTS'] = 'TianYan/TianYan.entitlements'
  bs['TARGETED_DEVICE_FAMILY'] = '1,2'
end

# ---------- 录屏扩展 ----------
ext = project.new_target(:app_extension, 'TianYanBroadcast', :ios, '16.0')
ext.add_file_references(bc_src + sha_src)
ext.build_configurations.each do |config|
  bs = config.build_settings
  bs['PRODUCT_NAME'] = 'TianYanBroadcast'
  bs['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.cola.tianyan.broadcast'
  bs['INFOPLIST_FILE'] = 'Broadcast/Info.plist'
  bs['GENERATE_INFOPLIST_FILE'] = 'NO'
  bs['CODE_SIGN_ENTITLEMENTS'] = 'Broadcast/TianYanBroadcast.entitlements'
  bs['TARGETED_DEVICE_FAMILY'] = '1,2'
  bs['SKIP_INSTALL'] = 'YES'
  bs['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
end

# ---------- 依赖 + 嵌入 ----------
app.add_dependency(ext)
embed = app.new_copy_files_build_phase('Embed App Extensions')
embed.dst_subfolder_spec = Xcodeproj::Constants::COPY_FILES_BUILD_PHASE_DESTINATIONS[:plug_ins]
bf = embed.add_file_reference(ext.product_reference)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

project.save

# ---------- 共享 Scheme ----------
scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(app)
scheme.add_build_target(ext)
scheme.set_launch_target(app)
scheme.save_as(PROJ_PATH, 'TianYan', true)

puts "生成完成: #{PROJ_PATH}"

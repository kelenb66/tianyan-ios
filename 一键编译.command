#!/bin/bash
# ============================================================
#  天眼 TianYan iOS · 一键编译脚本（macOS）
#  by可乐
#  用法：双击本文件。没有 Xcode 会提示先装。
# ============================================================
set -u
cd "$(dirname "$0")"

step() { printf "\n\033[1m== %s ==\033[0m\n" "$1"; }

step "1/4 检查环境"
if ! xcode-select -p >/dev/null 2>&1; then
  echo "✘ 这台 Mac 没装 Xcode（或没装 Command Line Tools）。"
  echo "  请先从 App Store 安装 Xcode（免费，约 10GB），装完再双击本脚本。"
  read -r -n 1 -s -p "按任意键退出..."
  exit 1
fi
xcodebuild -version | head -2

step "2/4 准备 Xcode 工程"
if [ -d TianYan.xcodeproj ]; then
  echo "✔ 包里已自带 TianYan.xcodeproj，直接用，不需要 xcodegen / Homebrew"
else
  echo "包里没有现成工程，用 xcodegen 生成（仅此情况需要）"
  if ! command -v xcodegen >/dev/null 2>&1; then
    if command -v brew >/dev/null 2>&1; then
      brew install xcodegen || { echo "✘ XcodeGen 安装失败"; exit 1; }
    else
      echo "✘ 没装 Homebrew。先执行下面这行装 Homebrew，再重新双击本脚本："
      echo '  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'
      read -r -n 1 -s -p "按任意键退出..."
      exit 1
    fi
  fi
  xcodegen generate || { echo "✘ xcodegen 生成失败"; read -r -n 1 -s -p "按任意键退出..."; exit 1; }
fi

step "3/4 免签名编译（产出未签名 IPA，可直接 TrollStore 安装）"
xcodebuild \
  -project TianYan.xcodeproj \
  -scheme TianYan \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  build 2>&1 | tail -n 40

APP="build/Build/Products/Release-iphoneos/TianYan.app"
if [ -d "$APP" ]; then
  rm -rf Payload TianYan-unsigned.ipa
  mkdir -p Payload
  cp -R "$APP" Payload/
  zip -qry TianYan-unsigned.ipa Payload
  echo "✔ 编译成功，已生成：$(pwd)/TianYan-unsigned.ipa"
  echo "  （TrollStore 直接装；普通未越狱设备需要用自己的证书重签）"
else
  echo "✘ 编译没有产出 .app —— 把上面 40 行日志发给可乐，逐条改。"
fi

step "4/4 打开 Xcode 工程"
echo "  想真机调试：Xcode 里选中 TianYan → Signing & Capabilities → 选自己的 Apple ID 团队"
echo "  → 把 App Group 改成你账号下唯一的 group.xxx.tianyan（三处一起改）→ 选设备 Run"
open TianYan.xcodeproj 2>/dev/null || true

read -r -n 1 -s -p "按任意键关闭窗口..."

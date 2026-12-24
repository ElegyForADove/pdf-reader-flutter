#!/usr/bin/env bash
# Flutter PDF 阅读器 —— 本地构建脚本
#
# 用法：
#   ./tool/build.sh apk        构建 release APK
#   ./tool/build.sh apk-debug  构建 debug APK
#   ./tool/build.sh run        跑在连接的设备上
#   ./tool/build.sh analyze    只做静态检查
#   ./tool/build.sh test       跑单元测试
#   ./tool/build.sh clean      清理

set -euo pipefail

cd "$(dirname "$0")/.."

# ---- 找 flutter ----
if ! command -v flutter >/dev/null 2>&1; then
  if [ -n "${FLUTTER_ROOT:-}" ] && [ -x "$FLUTTER_ROOT/bin/flutter" ]; then
    export PATH="$FLUTTER_ROOT/bin:$PATH"
  else
    echo "✗ 找不到 flutter"
    echo "  请设置 FLUTTER_ROOT 环境变量，或把 flutter 加进 PATH"
    echo "  Flutter 3.50.4 / Dart 3.14.4"
    exit 1
  fi
fi

echo "使用: $(command -v flutter)"
flutter --version | head -2
echo

case "${1:-apk}" in
  apk)
    echo "▸ 构建 release APK（按 ABI 拆分）"
    flutter pub get
    flutter analyze
    flutter test
    flutter build apk --release --split-per-abi
    echo
    echo "产物："
    ls -lh build/app/outputs/flutter-apk/*.apk
    echo
    echo "装到手机："
    echo "  adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"
    ;;

  apk-debug)
    echo "▸ 构建 debug APK"
    flutter pub get
    flutter build apk --debug
    ls -lh build/app/outputs/flutter-apk/*.apk
    ;;

  run)
    echo "▸ 跑在连接的设备上"
    flutter pub get
    flutter devices
    flutter run
    ;;

  analyze)
    flutter pub get
    flutter analyze
    ;;

  test)
    flutter pub get
    flutter test
    ;;

  clean)
    flutter clean
    rm -rf .dart_tool
    echo "✓ 已清理"
    ;;

  *)
    echo "用法: $0 {apk|apk-debug|run|analyze|test|clean}"
    exit 1
    ;;
esac

#!/usr/bin/env bash
# 在标准 Flutter + Android SDK 环境验证、构建、验签。
set -euo pipefail
cd "$(dirname "$0")/.."
flutter --version
flutter pub get
flutter analyze --no-pub
flutter test --no-pub --concurrency=1
if ! test -f android/key.properties; then
  echo '未配置私有签名，Gradle 将使用本机调试证书，仅供试用。'
fi
flutter build apk --release --no-pub --target-platform android-arm64
apk=build/app/outputs/flutter-apk/app-release.apk
test -s "$apk"
sdk=${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}
if test -z "$sdk"; then
  sdk=$(sed -n 's/^sdk.dir=//p' android/local.properties)
fi
signer=$(find "$sdk/build-tools" -type f -name apksigner | sort | tail -1)
"$signer" verify --verbose --print-certs "$apk"
if command -v sha256sum >/dev/null; then sha256sum "$apk"; else shasum -a 256 "$apk"; fi

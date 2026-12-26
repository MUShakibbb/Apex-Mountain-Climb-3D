#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-/home/antigravity/.local/bin/godot}"
ANDROID_SDK="${ANDROID_SDK_ROOT:-/opt/android-sdk}"
JAVA_HOME_DIR="${JAVA_HOME:-/usr/lib/jvm/java-1.21.0-openjdk-amd64}"

mkdir -p "${PROJECT_DIR}/builds" "${PROJECT_DIR}/keystore" "${HOME}/.config/godot"

# Generate signing keystores if absent
if [ ! -f "${PROJECT_DIR}/keystore/debug.keystore" ]; then
  keytool -genkeypair -v -keystore "${PROJECT_DIR}/keystore/debug.keystore" \
    -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass android -keypass android \
    -dname "CN=Android Debug,O=Android,C=US"
fi

REL_PASS="${RELEASE_KEYSTORE_PASS:-changeit_local_pass}"
if [ ! -f "${PROJECT_DIR}/keystore/release.keystore" ]; then
  keytool -genkeypair -v -keystore "${PROJECT_DIR}/keystore/release.keystore" \
    -alias apexmountain -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass "${REL_PASS}" -keypass "${REL_PASS}" \
    -dname "CN=Apex Mountain Climb 3D,OU=Mobile Games,O=ApexOffroad,L=MountainView,S=CA,C=US"
fi

cat << EOF > "${HOME}/.config/godot/editor_settings-4.8.tres"
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "${ANDROID_SDK}"
export/android/java_sdk_path = "${JAVA_HOME_DIR}"
export/android/debug_keystore = "${PROJECT_DIR}/keystore/debug.keystore"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
EOF

export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="${PROJECT_DIR}/keystore/debug.keystore"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER="androiddebugkey"
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="android"
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="${PROJECT_DIR}/keystore/release.keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="apexmountain"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${REL_PASS}"

echo "==> Importing project resources..."
"${GODOT_BIN}" --headless --path "${PROJECT_DIR}" --import

echo "==> Exporting Signed Android ARM64 Debug APK..."
"${GODOT_BIN}" --headless --path "${PROJECT_DIR}" --export-debug "Android ARM64 Debug" "${PROJECT_DIR}/builds/MountainClimbRacing3D-arm64-debug.apk"

echo "==> Exporting Signed Android ARM64 Release APK..."
"${GODOT_BIN}" --headless --path "${PROJECT_DIR}" --export-release "Android ARM64 Release" "${PROJECT_DIR}/builds/MountainClimbRacing3D-arm64-release.apk"

APKSIGNER="$(find "${ANDROID_SDK}/build-tools" -name apksigner | sort -V | tail -n 1)"
AAPT2="$(find "${ANDROID_SDK}/build-tools" -name aapt2 | sort -V | tail -n 1)"

echo "==> Verifying APK signatures and ARM64 native packaging..."
for APK in "${PROJECT_DIR}/builds/MountainClimbRacing3D-arm64-debug.apk" "${PROJECT_DIR}/builds/MountainClimbRacing3D-arm64-release.apk"; do
  echo "--- Inspecting $(basename "${APK}") ---"
  ls -lh "${APK}"
  stat -c "Exact bytes: %s" "${APK}"
  "${APKSIGNER}" verify --verbose --print-certs "${APK}" | head -n 18
  "${AAPT2}" dump badging "${APK}" | grep -E "package:|sdkVersion:|targetSdkVersion:|application-label:|native-code:|screen"
done

echo "==> Android ARM64 Debug & Release APK builds succeeded!"

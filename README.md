# Apex Mountain Climb 3D v2.0 (Android ARM64)

### 📲 [TAP HERE TO DOWNLOAD ANDROID APK (v2.0.0 — 26 MB)](https://github.com/MUShakibbb/Apex-Mountain-Climb-3D/raw/main/releases/MountainClimbRacing3D-arm64-release.apk)

Share this repository or direct download link with **Nasrullah**, **Mahir**, and **Sakib** — tap the link above on any Android smartphone to download and install **`MountainClimbRacing3D-arm64-release.apk`**, then tap **🌐 ONLINE MULTIPLAYER** in-game to race together using a 5-letter Room Code!

---

# Apex Mountain Climb 3D — Android Installation & Developer Guide

A complete, standalone 3D off-road mountain climbing racing game built with **Godot 4.8**, **GDScript**, **Godot 3D Physics Engine (`VehicleBody3D` / `VehicleWheel3D`)**, and the **Vulkan Mobile (`mobile`)** renderer for **Android ARM64 (`arm64-v8a`)** smartphones.

All physics, graphics, procedural multi-biome shaders, and real-time synthesized engine/SFX audio run **100% locally offline on your Android device** with zero cloud or server dependencies.

---

## 1. Installing & Playing on Your Android Smartphone

Two signed ARM64 (`arm64-v8a`) installable builds are provided:

1. **`MountainClimbRacing3D-arm64-release.apk`** *(Recommended)* — Optimized, signed Release build for best frame rate and lowest battery usage.
2. **`MountainClimbRacing3D-arm64-debug.apk`** — Signed Debug build with diagnostic logging enabled.

### Step-by-Step Installation (Sideloading via Phone Browser or File Manager)
1. Download **`MountainClimbRacing3D-arm64-release.apk`** to your Android phone (or transfer via USB cable / Google Drive / Nearby Share).
2. Open your phone's **Files** / **Downloads** app and tap **`MountainClimbRacing3D-arm64-release.apk`**.
3. If Android displays *"For your security, your phone currently isn't allowed to install unknown apps from this source"*:
   - Tap **Settings** -> toggle **Allow from this source** ON -> go back and tap **Install**.
4. If Google Play Protect shows *"Unrecognized app developer"* (expected for self-signed APKs not yet uploaded to Google Play):
   - Tap **More details** -> **Install anyway**.
5. Tap **Open**! Rotate your phone horizontally (**Landscape**).

### Optional: Installing via `adb` from a Computer
```bash
adb install -r MountainClimbRacing3D-arm64-release.apk
```

---

## 2. Gameplay Controls & Tips

- **Bottom-Left (`◀ LEFT` / `▶ RIGHT`)**: Speed-sensitive front-wheel steering. Supports full multi-touch and sliding your left thumb smoothly between Left and Right while holding pedals with your right thumb.
- **Bottom-Right (`▲ ACCEL`)**: Progressive engine throttle. The load-sensing 5-speed transmission automatically holds lower gears on steep mountain inclines to maximize climbing torque.
- **Bottom-Right (`▼ BRAKE / R`)**: Applies 4-wheel hydraulic disc brakes while moving forward; holding once stopped engages **Reverse (`R`)** with white reverse lamps.
- **Bottom-Right (`((P)) H-BRAKE`)**: Rear-wheel handbrake for holding stationary on steep 30° slopes or pivoting tight mountain switchbacks.
- **Top-Right (`🎥 CAM`)**: Cycles between *Close Chase*, *Standard Chase*, *Mountain Panorama*, and *Hood Trail Cam* (fine zoom adjustment is also available in the Pause menu).
- **Top-Right (`↺ RESET`)**: Instant upright recovery to your last cleared mountain checkpoint if you overturn or get wedged in boulders.
- **Settings Menu**: Switch between **Low / Medium / High** graphics presets, **30 FPS / 60 FPS** target frame rate, dynamic sun shadows, steering sensitivity, and audio volume.

---

## 3. Rebuilding From Source

### Requirements
- **Godot Engine 4.8-stable** (Standard GDScript edition) + **4.8 Export Templates**
- **Android SDK** (`platform-tools`, `platforms;android-36`, `build-tools;36.1.0`)
- **OpenJDK 21** (or OpenJDK 17+)

### One-Command CLI Build
```bash
chmod +x tools/build_android.sh
GODOT_BIN=/path/to/godot ANDROID_SDK_ROOT=/path/to/android-sdk JAVA_HOME=/path/to/jdk ./tools/build_android.sh
```

### Automated GitHub Actions Build
Push the unzipped repository to GitHub — `.github/workflows/build-android-apk.yml` automatically runs the headless 3D physics QA suite and publishes signed `arm64-v8a` Debug and Release APKs as downloadable workflow artifacts.

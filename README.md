# Apex Mountain Climb 3D — v4.0.0 AAA Legends Overhaul (Android ARM64)

A complete AAA-overhauled 3D supercar & off-road racing game built with **Godot 4.8**, **GDScript**, **Godot 3D Vehicle Physics (`VehicleBody3D` / `VehicleWheel3D`)**, and the **Vulkan Mobile** renderer.

## What's New in v4.0.0 (Complete AAA Overhaul)
- **High-Resolution `1024x1024` Seamless PBR Texture & 44.1 kHz Stereo Audio Suite**:
  - Expanded from a 26 MB procedural build to a rich multi-texture PBR + stereo soundtrack build featuring `1024x1024` VRAM-mipmapped (`ETC2/ASTC`) Albedo, Roughness, Normal, Emission, and Water Foam textures plus `44.1 kHz` stereo electronic racing music, showroom soundtrack, environmental ambience loops, and tire-screech/blow-off vehicle SFX.
- **10 Completely Distinct High-Quality Racing Maps (Race & Semi-Open Free-Roam)**:
  1. **Alpine Mountain Pass**: Snow-capped peaks, drivable **3D lighted mountain tunnels**, alpine chalets, and suspension bridges.
  2. **Tropical Island**: Vast reflective **3D Fresnel turquoise ocean coastline**, golden sandy beaches, curved 7-frond coconut palms, and lagoon causeways.
  3. **Tokyo Night City**: Nighttime urban expressway, illuminated **3D neon skyscrapers**, expressway sign gantries, streetlights, and lighted urban tunnels.
  4. **Dubai Highway**: Wide **6-lane luxury super-highway**, supertall glass & gold towers, desert sand dunes, and golden sunset lighting.
  5. **Amazon Jungle**: Dense multi-canopy kapok rainforest, muddy off-road rally tracks, rushing river crossings, suspension bridges, and **cascading 3D waterfalls**.
  6. **European Countryside**: Stucco & timber village cottages, wooden pasture fences, broadleaf oak forests, and grand-tourer country highways.
  7. **Desert Canyon**: Towering tiered red-rock mesas, **natural stone sky-arches & rock tunnels**, saguaro cacti, and chasm bridges.
  8. **Snow Valley**: Snow-covered mountain tracks, **wide drivable Frozen Glacial Lake**, snow-laden pine forests, winter ski chalets, and active snowfall.
  9. **Coastal Highway**: Sheer sea cliffs alongside open ocean surf, coastal rock tunnels, lighthouses, and cable-stayed bridges.
  10. **Industrial City**: Corrugated steel factories, smoking chimneys, stacked shipping container yards, overhead pipe bridges, and night illumination.
- **Zero Floating Vegetation & Buildings**: Exact triangle-interpolated terrain height/normal placement grounds all 5 multi-part 3D tree species, understory bushes, 3D grass tufts, rocks, and buildings directly into the 230m-wide terrain mesh.
- **Moving AI Highway Traffic & Interactive Physics Obstacles**: Object-pooled forward & oncoming traffic vehicles (coupes, sedans, vans, cargo trucks) plus construction chicanes, fallen trees, rockfalls, and knockable `RigidBody3D` barrels & cones.
- **Crash-Proof 5-Mode Camera System & Live 3D Interior Cockpit**:
  - NaN-safe orthonormal basis camera math eliminating `look_at_from_position` collinearity crashes across **Third-Person Chase**, **Close Chase**, **Hood Camera**, **First-Person Cockpit**, and **Cinematic Camera**.
  - **First-Person Cockpit** renders a carbon-fiber 3D dashboard, **rotating 3D flat-bottom steering wheel** driven by real steering angle, and live Speedometer (`KM/H`), RPM tachometer + 10-LED shift strip, Gear (`R/N/1..6`), and Nitro (`0..100%`) indicators.
- **Complete Asphalt-Style UI & 11 Functioning Engine Settings**:
  - Clean non-overlapping Montserrat typography, animated transitions, loading screen, `3.. 2.. 1.. GO!!` start sequence, and all 11 engine-backed settings: *Graphics Quality, 3D Resolution, Shadow Quality, Texture Quality, Anti-Aliasing, Motion Blur, Frame Rate, Sound Volume, Music Volume, Camera Selection, and Control Sensitivity*.
- **All Beloved v3.0 Features Preserved**:
  - **12-Car Dealership + Infinite Cash (`∞`)**: `SAKIB`, `NASRULLAH`, `MAHIR` God-Tier hyper-4x4s + `Lamborghini Sterrato V10`, `McLaren 765LT Raid`, `Rolls-Royce Cullinan V12`, `Porsche 911 Dakar`, `BMW M4 Dakar XDrive`, `Bugatti Chiron Raid W16`, `Mercedes-AMG G63 4x4²`, `Wrangler Rubicon 392`, and `Titan Raptor R 4x4`.
  - **100-Level 3-Star Career Campaign**, **Real 3D Nitro Boost**, **Dynamic 3D Headlights**, and **Dhaka ↔ Barisal WSS Cloud & Hotspot LAN Multiplayer**.

## 1-Tap Smartphone Installation
1. Download **`MountainClimbRacing3D-arm64-release.apk`** directly on your Android smartphone:
   - Direct APK Link: `https://github.com/MUShakibbb/Apex-Mountain-Climb-3D/raw/main/releases/MountainClimbRacing3D-arm64-release.apk`
2. Tap the downloaded `.apk` file in your browser or **Files / Downloads** app (if updating from v2.0/v3.0, tap **Update** — same release signature preserves your save!).
3. Launch **Apex Mountain Climb 3D** in landscape mode!

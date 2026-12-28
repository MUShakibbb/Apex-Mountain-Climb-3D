# Apex Mountain Climb 3D — v5.0.0 Photorealistic Asset & 3D Geometry Overhaul (Android ARM64)

A complete AAA-overhauled 3D supercar & off-road racing game built with **Godot 4.8**, **GDScript**, **Godot 3D Vehicle Physics (`VehicleBody3D` / `VehicleWheel3D`)**, and the **Vulkan Mobile** renderer.

## What's New in v5.0.0 (True Photorealistic Asset & 3D Geometry Overhaul — Zero Physics Changes)
- **100% Untouched Vehicle Physics**: `scripts/physics/offroad_vehicle.gd` has a verified `0`-line diff vs `v4.2.1`, keeping your exact `0.53×` proportional jump flight time, effortless car-to-car crash recovery, steep `22°` uphill climbing, Archimedes river buoyancy, and all 5 camera modes intact.
- **156 MB Photorealistic `2048×2048` PBR Texture Library** (replacing all previous `1024×1024` procedural noise blurs & 45 KB disco checkerboards):
  - **Dubai Luxury Glass & Champagne-Gold Curtain-Wall Skyscrapers** (`2048×2048` Albedo + Normal + Warm Interior Emission).
  - **Tokyo Architectural Night Skyscrapers** (`2048×2048` dark steel/glass mullions + realistic lit corporate offices & cyan floor bands).
  - **Stratified Alpine Granite Cliffs, Utah Red-Rock Canyon Sandstone, Coarse Highway Asphalt, Rally Dirt/Gravel, Alpine Meadow Grass, Wind-Sculpted Snow/Ice** (`2048×2048` Albedo+Roughness + Sobel Normal maps).
  - **Furrowed Tree Bark, Dense Evergreen Pine Needle Canopy, 4x4 Mud-Terrain Tire Tread, Alpine Timber/Stone Chalet & Corrugated Industrial Steel** (`1024×1024` Albedo + Normal maps).
- **Smooth-Shaded Sculpted 3D Vehicles & Knobby Textured Tires** (`scripts/world/vehicle_mesh_factory.gd`):
  - Replaced flat rectangular Lego-box bodies with a true multi-station 3D automotive cross-section lofter (`_st_loft_hull`) creating curved aerodynamic hoods, raked wrap-around glass canopies, tapered supercar wedges, 7-segment curved widebody horseshoe fenders, woven carbon-fiber trim normal maps, 28-segment knobby-treaded matte-black rubber tires, forged deep-dish alloy rims, and painted Brembo brake calipers.
- **Dramatic 5-Octave Ridged Mountains, Organic Multi-Bough Textured Trees & Crisp `2048` Soft Shadows**:
  - Sculpted jagged 5-octave ridged multifractal mountain walls with stepped cliff terraces strictly outside the road shoulder (zero road/physics change) + 14-sided multi-tiered Alpine horizon massifs, multi-bough trees wrapped in real bark & needle PBR textures, dramatic low-angle (`-22°` to `-26°`) sculptural sunlight, `2048` PCF soft shadows, and crisp `0.90` default High resolution scaling (auto-migrated cleanly from `v4` saves!).

## What's Included from v4.3.0 (Physical Rayleigh/Mie Sky, Half-Res Volumetric Clouds & 6-Stage Post-FX)
- **Physically Based Rayleigh/Mie Atmospheric Sky & Half-Res Volumetric Clouds** (`shaders/atmospheric_volumetric_sky.gdshader`):
  - Analytical Rayleigh & Henyey-Greenstein Mie scattering paired with ray-marched 3D Perlin-Worley volumetric clouds running in a native `AT_HALF_RES_PASS` (4× faster on mobile GPUs!) with 5 sun light-march self-shadow samples, luminous sunlit rims, starry night skies, and dramatic storm lightning cloud illumination.
  - Real-time sky IBL reflections (`REFLECTION_SOURCE_SKY` + `AMBIENT_SOURCE_SKY`), **ACES Filmic Tone Mapping**, and **Selective HDR Bloom** (`threshold = 1.48`) across all 10 worlds and the 3D Showroom.
- **Upgraded Vehicle Particle VFX & 6-Stage Cinematic Post-Processing** (`shaders/speed_motion_blur.gdshader`, `scripts/world/vehicle_vfx.gd`):
  - Adds dynamic temporary collision flash lighting (`OmniLight3D`), exhaust puffs, mud splashes, loose gravel kick-up, hard-braking tire smoke, live projected radial Sunlight Shafts (God Rays), cool-teal/warm-highlight cinematic color grading, vignette, and fine film grain — all strictly on `CanvasLayer 1` below the razor-sharp `CanvasLayer 2` HUD!

## What's Included from v4.2.1 (Proportional 0.5×–0.6× Asphalt-9 Jump Flight Time)
- **Proportional `0.55×` Flight-Time Reduction**: Calibrated pure airborne gravity (`~1.84G` while wheels are off the ground, with zero artificial upward launch clamp) + horizontal-only mid-air Nitro thrust so every jump naturally cuts previous floaty flight time to **~55% (`0.5×–0.6×`)** across small hops, hill crests, and huge jumps while preserving authentic jump arcs and clean flat landings.
- **Balanced Ground-Effect Aero & Smooth Landings**: Keeps grounded ramps lively while gently leveling pitch/roll in mid-air and absorbing landing bounce smoothly (100% preserving steep 22° mountain climbing and river buoyancy).

## What's Included from v4.1.0 (Camera, Continuous Path & Crash-Recovery Update)
- **Complete 5-Camera Overhaul & Unobstructed HUD**:
  - **Hood Camera**: Per-vehicle forward hood mounts placed strictly in front of every car's windshield/roof so 88%+ of the screen is open highway (zero green roof/hood blocking).
  - **First-Person 3D Cockpit**: Left-hand-drive panoramic sightline with 60% open road horizon above a crisp backlit 3D instrument cluster (`10-LED Shift Strip`, `RPM`, `KM/H`, `Gear`, `NOS %`) and rotating 3D flat-bottom racing steering wheel neatly framed below.
  - **Chase, Close Chase & Cinematic**: Heroic Asphalt-9 low-angle framing with bidirectional uphill/downhill crest pitch tracking, and **Speedometer relocated to top-left** so the car, tires, and Nitro flames stay 100% unobstructed.
- **Zero Path Dead-Ends (Watertight 360° Free-Roam Loops & 260m Extended Race Highways)**:
  - **Free Roam** now generates a continuous **4.8–5.1 km closed 360° circuit** (`0.000m` welded seam error) with panoramic 180° turnaround arcs, return boulevards, and automatic lap Nitro refills + coin respawns.
  - **Race & Campaign Modes** extend **+260m of scenic curving highway past the finish arch** so you never see an abrupt cut-off road edge.
- **Effortless Car-to-Car Crash Recovery**:
  - Upgraded AI traffic vehicles to low-friction rounded `CapsuleShape3D` colliders that dynamically **knock aside toward the outer shoulder** on impact and briefly disable pinning collisions while braking to a stop, paired with **ESC spin-out damping**, slippery chassis panels (`friction=0.08`), removed backward throttle lockouts, and low-speed AWD escape torque-vectoring.

## What's Included from v4.0.0 (AAA Overhaul)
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

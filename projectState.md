# Project State & Blueprint — Loop Dice Maze (`pm_uas - Copy`)

Dokumen ini berfungsi sebagai **dokumentasi arsitektur lengkap sekaligus blueprint pemulihan (*rebuild specification*) dari nol** apabila proyek mengalami *over-engineering* atau *deadlock*. Seluruh skema data, konstanta fisika, alur fase Run 1/Run 2, struktur berkas, kontrak *Level Maker*, dan pemetaan modul praktikum (`MP-PM-02` s.d. `MP-PM-06`) tercantum secara eksak di bawah ini.

---

## 1. Ringkasan Proyek & Stack Teknis

**Loop Dice Maze** adalah game puzzle labirin 2D bergaya retro pixel-art yang dibangun dengan **pure Flutter** (tanpa Flame dan tanpa physics engine eksternal), berjalan **100% offline**.

- **Dart SDK:** `^3.13.7` (`pubspec.yaml`)
- **Dependencies:**
  - `flutter` (SDK)
  - `provider: ^6.1.5+1`
  - `sensors_plus: ^7.1.1`
  - `shared_preferences: ^2.5.6`
  - `cupertino_icons: ^1.0.8`
  - `image_picker: ^1.2.4`
  - `permission_handler: ^13.1.1`
  - `path_provider: ^2.1.7`
  - `audioplayers: ^6.8.1`
- **Dev Dependencies:** `flutter_test` (SDK), `flutter_lints: ^6.0.0`
- **Assets (`pubspec.yaml`):**
  - `assets/audio/` (`bgm_main_menu.ogg`, `bgm_run1.ogg`, `bgm_run2.ogg`, `win.ogg` + mapping SFX `.ogg` ekstensibel)
  - `assets/levels/`
  - `assets/sprite/`
  - `assets/sprite/ui/`
  - `assets/sprite/actors/`
  - `assets/sprite/tiles/`
- **Konfigurasi Build Android (`android/app/build.gradle.kts` & `android/gradle.properties`):**
  - `compileSdk = 37` (`android/app/build.gradle.kts`), diperlukan oleh `permission_handler_android` (`14.2.1`).
  - `kotlin.incremental=false` dan `kotlin.compiler.execution.strategy=in-process` (mengatasi kegagalan lock file `.tab` Windows pada plugin `sensors_plus` dan `shared_preferences_android`).
  - `android.useAndroidX=true`, `android.newDsl=false`, `android.builtInKotlin=false`.

### Alur Gameplay Inti (Two-Run Deterministic Loop)
1. **Run 1 (Recording + Dice Placement):** Pemain mengendalikan bola **Normal** (`DiceEffect.none`) menuju `EXIT`. Jika level menyediakan *dice placement pool* (`dicePlacementPoolSize > 0`), pemain dapat menjatuhkan ubin dadu efek (`Sticky`, `Shrink`, `Glide`, `Grow`, `Bounce`, `Phase`) di lantai. Seluruh sampel posisi/radius/massa (`ReplaySample`) dan event injakan *pressure plate* direkam per tick `60 Hz` oleh `RouteRecorder`.
2. **Run 1 Dwell Check:** Saat menyentuh `EXIT`, sistem memeriksa seluruh plate yang memiliki `requiredDwellSeconds > 0`. Jika belum terpenuhi (`insufficientDwellPlates`), pemain diberi prompt untuk mengulang/melanjutkan agar Ghost Run 2 valid.
3. **Run 2 (Ghost + Sentient Dice Effects):** *Ghost* memutar ulang rekaman Run 1 (`GhostPlayer`) dengan massa Normal (`1.0`). Pemain memulai dengan `startingBallType` milik level dan mengaktifkan ubin dadu yang ditempatkan di Run 1 untuk melewati mekanisme khusus (pintu bertaut plate, pit, tripwire, moving wall, arrow chain, phase barrier) menuju `EXIT`. Pintu dengan `openInRun1: true` terbuka di Run 1 agar Run 1 selalu solvable dengan bola Normal, lalu menutup di Run 2 hingga dibuka plate/tripwire terkait.

---

## 2. Struktur Berkas Proyek (`lib/`, `assets/`, `test/`)

```text
pm_uas - Copy/
├── lib/
│   ├── main.dart                                  # Entry point, init DependencyInjector & Provider
│   ├── app/
│   │   ├── app.dart                               # LoopDiceMazeApp, MaterialApp & route generator
│   │   ├── routes.dart                            # AppRoutes (/, /subject-profile, /levels, /calibration, /game, /results, /settings, /level-maker)
│   │   └── theme.dart                             # AppTheme, PixelPanel, PixelButton
│   ├── config/
│   │   ├── app_config.dart                        # AppConfig (appTitle, defaultSubjectName/Tag, tilt sensitivity/deadzone bounds, totalLevels=26)
│   │   └── dependency_injector.dart               # DependencyInjector merakit repositories ke AppStateProvider
│   ├── data/
│   │   └── level_catalog.dart                     # LevelEntry (+ displayCode `01`,`1B`,`2A–6C`,`07–15`) & LevelCatalog.entries (26 level)
│   ├── game/
│   │   ├── game_controller.dart                   # Core simulation engine, Run1/Run2 state, plate/door/wall/arrow/hazard logic
│   │   ├── game_loop.dart                         # Flutter Ticker fixed-timestep accumulator (60 Hz)
│   │   ├── game_renderer.dart                     # CustomPainter labirin, sprite/fallback rendering & COL VIZ overlay
│   │   ├── game_state.dart                        # RunPhase, PlayStatus, GameHudSnapshot, PlacedDiceTile
│   │   ├── sprite_atlas.dart                      # SpriteAssetPaths & preload/dispose 27 ui.Image PNG
│   │   ├── input/
│   │   │   ├── input_controller.dart              # Abstraksi InputController & InputVector
│   │   │   ├── joystick_input.dart                # Virtual joystick (dead zone & unit-circle clamp)
│   │   │   └── tilt_input.dart                    # Accelerometer sensors_plus + kalibrasi netral & timeout fallback
│   │   ├── maze/
│   │   │   ├── level_definition.dart              # LevelDefinition, MazeRect, PressurePlateDef, DoorDef, MovingWallDef/Waypoint, ArrowTileDef, TripwireDef, SpikeDef, PitDef, WallDef, CheckpointDef
│   │   │   ├── level_editor_ops.dart              # Pick terkecil, pick overlapping waypoint (last-added wins), move/resize/erase/paintGridRect
│   │   │   ├── level_loader.dart                  # Parser JSON level & konverter objek/properti
│   │   │   ├── level_serializer.dart              # Export LevelDefinition -> JSON, blankTemplate, import legacy index.html JSON, LevelValidationResult
│   │   │   ├── maze_map.dart                      # Grid char parsing (S, E, #, P, .)
│   │   │   └── tile.dart                          # TileType enum
│   │   ├── mechanics/
│   │   │   ├── checkpoint.dart                    # CheckpointState atomic snapshot
│   │   │   ├── dice_effect.dart                   # DiceEffect (none, sticky, shrink, glide, grow, bounce, phase) + pipCount 1..6
│   │   │   ├── door.dart                          # DoorState (linked plates AND/OR, openUntilTick, openInRun1)
│   │   │   ├── hazard.dart                        # HazardEvent & HazardEventType
│   │   │   ├── moving_wall_state.dart             # Multi-waypoint traversal (pingPong/loop), speed/pause/strength per segmen, Grow resistance
│   │   │   └── pressure_plate.dart                # PressurePlateState & PlateSnapshot
│   │   ├── physics/
│   │   │   ├── ball.dart                          # Ball state (x, y, vx, vy, radius, mass, bounceBoostTicks, attachedWallId, arrowChainCount, cooldowns)
│   │   │   ├── collision_system.dart              # SolidRect & circle-vs-AABB iteratif (6 iterasi)
│   │   │   └── movement_config.dart               # MovementConfig & EffectiveBallParams (Speed 1..5, Friction 1..5, penalty, caps)
│   │   └── replay/
│   │       ├── ghost_player.dart                  # Playback ReplaySample per tick di Run 2
│   │       ├── replay_sample.dart                 # ReplaySample & PlateEvent
│   │       └── route_recorder.dart                # Perekam Run 1 + dwell tracking + truncateToTick pada rewind
│   ├── models/
│   │   ├── custom_sprite_pack.dart                # SpriteSlotCatalog (27 slot) & CustomSpritePack (enable toggle + local overrides)
│   │   ├── level_progress.dart                    # LevelProgress + recordCompletion(totalLevels)
│   │   ├── player_settings.dart                   # PlayerSettings & ControlMode (tilt, joystick)
│   │   └── run_result.dart                        # RunResult (best time, penalties, rewinds, falls, ghostTouches)
│   ├── providers/
│   │   └── app_state_provider.dart                # ChangeNotifierProvider global state (settings, progress, customSprites)
│   ├── repositories/
│   │   ├── custom_level_repository.dart           # Abstraksi draft JSON Level Maker
│   │   ├── custom_level_repository_impl.dart      # SharedPreferences key `ldm_custom_levels_v1`
│   │   ├── custom_sprite_repository.dart          # Abstraksi custom sprite pack
│   │   ├── custom_sprite_repository_impl.dart     # SharedPreferences key `ldm_custom_sprite_pack_v1`
│   │   ├── progress_repository.dart               # Abstraksi progres level
│   │   ├── progress_repository_impl.dart          # SharedPreferences keys `ldm_highest_unlocked_level`, `ldm_best_times_ms`
│   │   ├── settings_repository.dart               # Abstraksi pengaturan & profil subjek
│   │   └── settings_repository_impl.dart          # SharedPreferences keys `ldm_subject_*`, `ldm_control_mode`, `ldm_tilt_sensitivity`, `ldm_*_enabled`
│   ├── screens/
│   │   ├── main_menu_screen.dart                  # Menu utama (PLAY CHAMBERS, LEVEL MAKER, CUSTOM SPRITES, SUBJECT PROFILE, SETTINGS)
│   │   ├── custom_sprites_screen.dart             # Studio Custom Sprites (Kamera/Galeri, crop 128x128, toggle & revert ke original)
│   │   ├── level_select_screen.dart               # ListView.separated 26 chamber + badge kode & best time
│   │   ├── subject_profile_screen.dart            # Form profil subjek + validasi GlobalKey<FormState>
│   │   ├── calibration_screen.dart                # Kalibrasi tilt netral & reticle visual
│   │   ├── settings_screen.dart                   # Mode kontrol, sensitivitas, audio, getar, Custom Sprites, reset progres
│   │   ├── game_screen.dart                       # HUD 2-baris, kanvas game, pool penempatan dadu, Run 1/Run 2 & Playtest debug bar
│   │   ├── results_screen.dart                    # Ringkasan Run 1 + Run 2 + penalti + next chamber
│   │   └── level_maker_screen.dart                # Editor adaptif (Desktop 3-kolom & Mobile <840px), Undo, Playtest, Import/Export/Drafts
│   ├── services/
│   │   ├── audio_manager.dart                     # AudioManager (BGM loop Run1/Run2/Menu, ducking saat Pause, lifecycle pause, SFX .ogg ekstensibel)
│   │   └── camera_sprite_service.dart             # image_picker + center-crop 128x128 PNG untuk custom sprites
│   ├── utils/
│   │   ├── app_logger.dart                        # Debug-only logging (`kDebugMode`)
│   │   ├── device_permissions.dart                # Least-privilege runtime permission helper (camera/gallery, MP-PM-10)
│   │   ├── level_file_exporter.dart               # Abstraksi ekspor file level JSON
│   │   ├── level_file_exporter_io.dart            # Ekspor IO untuk Windows/Android/Desktop
│   │   ├── level_file_exporter_stub.dart          # Stub fallback web
│   │   ├── sprite_file_store.dart                 # Abstraksi baca/tulis PNG custom sprite (`_io` / `_stub`)
│   │   └── validators.dart                        # Sanitasi & validasi profil subjek
│   └── widgets/
│       ├── custom_text_field.dart
│       ├── level_editor_canvas.dart               # EditorViewport & LevelEditorPainter (grid, waypoints, selection, preview)
│       ├── level_inspector_panel.dart             # Live property inspector semua tipe objek + multi-waypoint + plate options
│       ├── pixel_dice_widget.dart                 # PixelDiceFace (sprite + custom pip 2/3) & DiceHudWidget
│       ├── stat_row.dart
│       └── virtual_joystick.dart
├── assets/
│   ├── audio/                                     # Track .ogg (bgm_main_menu, bgm_run1, bgm_run2, win) + SFX ekstensibel
│   ├── levels/                                    # Stage I–IV JSON files
│   └── sprite/{ui,actors,tiles}/                  # 27 PNG aset retro pixel-art
└── test/                                          # Test suite (`flutter test`) termasuk audio_manager_test & custom_sprites_test
```

---

## 3. Spesifikasi Data & Skema JSON Level (`level_*.json`)

### A. Root Schema
```json
{
  "id": "level_3_keep_rolling",
  "order": 3,
  "name": "Chamber 03: Keep Rolling",
  "subtitle": "Glide (#3) momentum, arrow chaining & wall boost",
  "startingBallType": "none",
  "dicePlacementPoolSize": 2,
  "allowedDiceFaces": ["sticky", "shrink", "glide", "grow", "bounce", "phase"],
  "allowMultipleDiceOnTile": false,
  "grid": ["###################", "#S...#"],
  "objects": [ /* ... */ ],
  "tutorialHints": ["RUN 1: ...", "RUN 2: ..."]
}
```
- **Grid Legend:** `#` (solid wall `grid_wall_*`), `.` / `,` (floor), `S` (spawn 1×1), `E` (exit 1×1), `P` (pit `grid_pit_*` 1×1).
- **`startingBallType`:** `"none" | "sticky" | "shrink" | "glide" | "grow" | "bounce" | "phase"` (default `"none"`).

### B. Tipe `objects[]` & Properti (`props`)
1. **`wall`** (`WallDef`):
   - `{ "x", "y", "w", "h", "props": { "phase": false, "bouncy": false } }`
2. **`barrier`** (`WallDef`, phase-only barrier):
   - `{ "x", "y", "w", "h", "props": { "phase": true, "bouncy": false, "barrier": true } }` (diparse sebagai `isBarrier: true`).
3. **`pit`** (`PitDef`):
   - `{ "x", "y", "w", "h" }`. Aturan Grow: `isGrowSafe == (w == 1.0 || h == 1.0)`. Pit berdimensi `2×2` atau lebih (`min(w, h) >= 2`) fatal untuk Grow.
4. **`plate`** (`PressurePlateDef`):
   - `props`:
     - `minWeight` (`double`, default `1.0`; Heavy plate = `2.0`+)
     - `requiredDwell` (`double` detik, dwell minimal pada Run 1 agar Ghost valid di Run 2)
     - `activationDelay` (`double` detik, lama injakan kontinyu sebelum output plate aktif)
     - `durationMode`: `"whileHeld"` (aktif selama diinjak) | `"timed"` (aktif selama `effectDuration` detik) | `"permanent"` (latch sekali aktif untuk sisa run / hingga rewind) | `"semiPermanent"` *(alias: `"perPress"`, `"step"`, `"repeatable"` — aktif per tekanan tanpa latch permanen; rotasi arrow berakumulasi tiap injakan, target disable di-toggle)*
     - `targetAction`: `"disable"` (menutup pit, menonaktifkan spike/tripwire/arrow, atau menghentikan moving wall) | `"rotateArrow"` (memutar `ArrowTileDef` sebesar `arrowRotationDelta`)
     - `arrowRotationDelta`: `double` derajat (default `90.0`, mis. `-90`, `90`, `180`)
     - `targets`: `List<String>` ID pit / movingWall / tripwire / spike / arrow
     - `effectDuration`: `double` detik (untuk `timed`)
     - `refreshOnStay`: `bool` (default `true`), `endOnRelease`: `bool` (default `false`), `label`: `String?`
5. **`door`** (`DoorDef`):
   - `props`: `plates` (`List<String>`), `logic` (`"and"` | `"or"`), `phase` (`bool`), `openInRun1` (`bool`).
6. **`mwall`** (`MovingWallDef`):
   - `props`: `toX`, `toY`, `speed` (`default 2.0`), `pause` (`default 0.5`), `strength` (`default 1.5`), `loopMode` (`"pingPong"` | `"loop"`), `attachable` (`bool`, default `true`), `phase` (`bool`), `bouncy` (`bool`), dan opsional `waypoints`: `[{ "x", "y", "speed", "pause", "strength" }, ...]`. Bila `waypoints` kosong, `[toX, toY]` menjadi 1-waypoint otomatis (`effectiveWaypoints`).
7. **`spike`** (`SpikeDef`):
   - `props`: opsional `parentWallId` (`String?`), `offsetX` (`double`), `offsetY` (`double`). Posisi dunia dihitung dari posisi parent moving wall setiap tick agar tidak drift.
8. **`tripwire`** (`TripwireDef`):
   - `props`: `action` (`"reset"` | `"door"` alias `TripwireAction.openDoor`), `target` (`targetDoorId`), `duration` (`openDuration`, `0` = permanen), `lowSensor` (`bool`).
9. **`arrow`** (`ArrowTileDef`):
   - `props`: `dir` (`right=0°`, `downright=45°`, `down=90°`, `downleft=135°`, `left=180°`, `upleft=225°`, `up=270°`, `upright=315°`) atau `angle` (`double`), `force` (`double`, default `18.0`).
10. **`checkpoint`** (`CheckpointDef`): posisi save/rewind atomik tanpa properti wajib tambahan.
11. **`spawn` / `exit`** opsional di `objects[]` untuk koordinat non-grid saat impor legacy.

---

## 4. Konstanta Fisika & Mesin Simulasi Deterministik

### A. Konstanta `MovementConfig`
- `fixedDt = 1/60` detik (`60 Hz`), `maxFrameDt = 0.1s` (anti-spike saat pause/resume), `substeps = 2`, `CollisionSystem` = solver circle-vs-AABB iteratif `6` iterasi.
- **Base:** `baseRadius = 0.275`, `baseMass = 1.0`, `baseFriction = 3.5`, `baseAccel = 20.0`, `baseMaxSpeed = 10.0`, `hardSpeedLimit = 55.0`.
- **Skala Speed Dasar (1–5, khusus akselerasi input; momentum eksternal & kombo tidak dipangkas ke batas dasar):** `1 -> 5.0`, `2 -> 7.5`, `3 -> 10.0`, `4 -> 11.5`, `5 -> 13.5`.
- **Skala Friction (1–5):** `1 -> 0.45`, `2 -> 1.80`, `3 -> 3.50`, `4 -> 6.50`, `5 -> 14.00`.
- **Tuning Spesifik Bounce (`MovementConfig`, mudah diubah untuk playtest):**
  - `bounceBoostDurationTicks = 24` (`0.4s`), `bounceCooldownTicks = 10` (`~0.17s` setelah bounce selesai).
  - `bounceRestitution = 0.96`, `bouncySurfaceRestitution = 1.10`, `bounceMinLaunchSpeed = 9.0`, `bouncySurfaceMinLaunchSpeed = 11.5`, `normalWallKick = 0.75`, `bouncySurfaceWallKick = 2.0`.
  - `bounceBoostFriction = 0.95`, `bounceAirControlFactor = 0.35`.
  - **Celeste Wall-Redirect / Super tech:** `bounceTechInputThreshold = 0.5`, `bounceTechAwayDotThreshold = 0.25`, `bounceTechSteerBlend = 0.45`, `bounceTechBonusSpeed = 3.5`.
- **Tuning Profil Lain:**
  - `stickyGrabMargin = 0.16`, `stickyWallCoyoteTicks = 9` (menempel ke moving wall, dinding statis, maupun pintu dalam radius + grab margin bahkan saat moving wall pause; tetap bisa bergerak & berpindah dinding di atas pit dengan coyote grace ala Celeste).
  - `glideWallBoostSpeed = 4.5`, `glideWallBoostCap = 24.0`, `glideArrowChainStep = 2.0`, `glideArrowChainMaxBonus = 6.0`.
  - `growWallStrengthTolerance = 0.3` (`mass - strength > 0.3` -> wall berhenti; `|diff| <= 0.3` -> wall lambat `0.35x`; `mass - strength < -0.3` -> wall mendorong Grow).
- **Penalti Waktu Run 2:** `ghostTouchPenalty = 3.0s`, `pitPenalty = 2.0s`, `spikePenalty = 2.0s`, `tripwirePenalty = 2.0s`, `run2RewindPenalty = 3.0s` (rewind Run 1 gratis & memotong rekaman `RouteRecorder.truncateToTick`).

### B. Pemetaan Sisi Dadu (`DiceEffect` — sinkron `Ball_Mechanics.md`)
| Pip | Efek | Speed | Friction | Radius | Massa | Perilaku Khas |
|---:|---|---:|---:|---:|---:|---|
| 0 | `Normal` (`none`) | 3 (`10.0`) | 3 (`3.5`) | `0.275` | `1.0` | Profil standar Run 1 & Ghost |
| 1 | `Sticky` | 2 (`2.5`*) | 5 (`14.0`) | `0.275` | `1.0` | Menempel pada semua dinding (moving wall `attachable` termasuk saat pause, dinding statis, pintu) dalam grab margin `0.16`, tetap bisa bergerak di dinding + `9`-tick Celeste coyote grace, kebal pit saat menempel/coyote, abaikan arrow |
| 2 | `Shrink` | 4 (`11.5`) | 2 (`1.8`) | `0.1375` | `0.4` | Lewat celah `0.4` sel, kebal semua tripwire, tidak menekan plate `minWeight >= 1.0` |
| 3 | `Glide` | 5 (`13.5`) | 1 (`0.45`) | `0.275` | `1.0` | Momentum persisten, boost kontak moving wall, chaining akselerasi arrow tanpa potong batas dasar |
| 4 | `Grow` | 1 (`5.0`) | 4 (`6.5`) | `0.426` | `2.5` | Menekan heavy plate `>=2.0`, lawan strength moving wall, aman di pit `min(w,h)==1.0` |
| 5 | `Bounce` | 3 (5*) | 3 (`0.95`*) | `0.275` | `1.0` | Pantul langsung di dinding mana saja (pad `bouncy` lebih kuat) + skalasi kecepatan masuk + *Super Redirect*; `24` tick kebal pit/arrow lalu `bounceCooldownTicks` |
| 6 | `Phase` | 3 (`10.0`) | 3 (`3.5`) | `0.275` | `1.0` | Tembus dinding/pintu/moving wall bertanda `phaseCompatible: true` |

---

## 5. Level Maker, Playtest, Routing & Persistence

### A. Routing & State (`AppRoutes`, `AppStateProvider`)
- `AppRoutes`: `/` (`MainMenuScreen`), `/subject-profile` (`SubjectProfileScreen`), `/levels` (`LevelSelectScreen`), `/calibration` (`CalibrationScreen`), `/settings` (`SettingsScreen`), `/game` (`GameScreen`), `/results` (`ResultsScreen`), `/level-maker` (`LevelMakerScreen`).
- `SharedPreferences` keys:
  - Settings: `ldm_subject_name`, `ldm_subject_tag`, `ldm_control_mode`, `ldm_tilt_sensitivity`, `ldm_tilt_dead_zone`, `ldm_bgm_enabled`, `ldm_sound_enabled`, `ldm_bgm_volume`, `ldm_sfx_volume`, `ldm_vibration_enabled`.
  - Progress: `ldm_highest_unlocked_level`, `ldm_best_times_ms` (JSON map `levelId -> ms`).
  - Custom Level Drafts: `ldm_custom_levels_v1` (JSON array `{id, name, updatedAtIso, jsonString}`).

### B. Kontrak Level Maker & Playtest (`LevelMakerScreen`, `LevelEditorOps`, `LevelSerializer`)
- **Layout Adaptif:** Desktop (`width >= 840`) memakai 3 kolom (sidebar `TOOLS` + tombol `UNDO CHANGE` + `CHAMBER SETTINGS`; kanvas tengah; sidebar kanan `INSPECTOR` + `LEVEL JSON`). Mobile (`< 840`) memakai metadata bar, banner seleksi horizontal dengan tombol nudge + `+ MAP WP` + `BASE`, toolstrip bawah (termasuk `Undo` dan `Pan`), serta bottom sheet Inspector.
- **Interaksi Kanvas:** Klik/drag untuk menempatkan/mengubah ukuran pada grid sesuai `_snapStep` (`1`, `0.5`, `0.25`, `0.1`), pan (klik-tengah/kanan, `Space+drag`, atau mode `Pan`), zoom (wheel). Mode `Select`: pilih objek terkecil di koordinat (`pickObject`); bila objek terpilih adalah `MovingWall`, klik kotak waypoint `#1..#N` memilih dan menggeser waypoint tersebut (**saat multiple waypoint tumpang tindih, indeks terakhir yang ditambahkan diprioritaskan** via `pickMovingWallWaypoint`). Resize melalui handle `10×10` sudut kanan-bawah.
- **Impor & Ekspor:** `LevelSerializer` mengimpor format sandbox legacy (`index.html`) maupun JSON schema Flutter, memvalidasi ID duplikat/target/ukuran pit Grow (`LevelSerializer.validate`), menyimpan ke `CustomLevelRepository`, dan mengekspor file lewat `LevelFileExporter`.
- **Playtest Mode (`GameScreen` `isPlaytest: true`):** Membungkus `GameController` langsung dari memori Level Maker dengan debug bar (`COL VIZ` overlay collider/grid/route/links, `STATS` telemetry velocity/radius/mass/tick, `STEP (N)` memajukan tepat `1` tick via `stepSingleFrame()`, serta switcher Run 1 / Run 2).

---

## 6. Katalog 26 Chamber Handcrafted (`assets/levels/`)

Seluruh chamber (`AppConfig.totalLevels = 26`) menggunakan `"startingBallType": "none"` dengan jalur Run 1 solvable oleh bola Normal (`openInRun1: true`), badge `displayCode` di `LevelSelectScreen`, pinch-to-zoom + camera follow di `GameScreen`/`LevelMakerScreen`, objek per-run (`runMode`: `both`/`run1Only`/`run2Only`), serta ubin dadu terauthor (`DiceTileDef` 1–6) di Map Maker:
- **Dasar Loop & Sandbox:** `01 First Loop`, `1B Dice Toybox` (pool `6`, showcase semua dadu).
- **Sticky (`2A–2C`):** `2A Sticky Hands` (abaikan angin arrow & tempel moving wall), `2B Sticky Situation` (jembatan pit `5×2`), `2C Ghost Ferry` (ferry + pintu ghost `D1`).
- **Glide (`3A–3C`):** `3A Slip & Boost` (boost wall vs Sticky), `3B Beat the Laser` (`TW_door` `1.12s` wajib Glide), `3C Corner Slingshot` (Ghost `semiPermanent` `rotateArrow` `90°` + rantai arrow).
- **Grow (`4A–4C`):** `4A Heavyweight` (`MW_WEAK` + Heavy Plate `2.0`), `4B Pit Geometry` (aturan pit `1×3` & `6×1` aman vs `2×2` fatal), `4C Bigger Problems` (`MW_WEAK` vs `MW_STRONG` + `5×1` pit).
- **Shrink (`5A–5C`):** `5A Mousehole & Laser` (celah `0.4` + kebal laser), `5B Too Light to Click` (`0.4` massa gagal `P1` sehingga Ghost wajib menekan), `5C Wind Tunnel Squeeze` (dorongan ringan arrow + celah).
- **Bounce (`6A–6C`):** `6A First Ricochet` (pantul & arc pit `2×4`), `6B Ping, Wait, Pong` (dua hop dipisahkan masa cooldown), `6C Velocity Slingshot` (kombo 2-dadu **Glide → Bounce** melompati `pit_abyss`).
- **Lanjutan (`07–10`):** `07 Through the Barrier` (Phase `#6`), `08 Three Keys` (Stage III 17×17 Hub + `openInRun1` Exit `E` → Anchor `1→4` North, Shrink `2` West, Glide `3` East), `09 The Long Safe Way` (Stage III 17×17 koridor panjang: Slingshot `2→3` North, Phase `6` SW, Grow `4` SE + `pit_hub_2x2`), `10 A Wall That Helps`.
- **Stage III–IV Baru (`11–15`):** `11 The Weight of a Ghost` (2 dwell plate berurutan + Heavy Plate Grow), `12 Don't Stop Here` (Glide timed door `0.9s` → Sticky rem & kebal angin Run 2), `13 A Very Narrow Escape` (Shrink celah `0.4` + laser → Grow HVY & pit `5×1`), `14 The Bounce Is the Key` (2 arc Bounce atas angin & pit + cooldown), `15 The Wrong Profile` (Grow lintas pit `5×1` gagal celah exit → Shrink).

---

## 7. Pemetaan Modul Praktikum (`D:\Project\PMUTS\reference`)

- **Pertemuan 2 (`MP-PM-02.md`) — Widget, Layout & SoC:** Pemisahan `StatelessWidget` vs `StatefulWidget`, layout adaptif `Column`/`Row`/`Stack`/`LayoutBuilder`/`Expanded`/`Flexible`, komponen tema `PixelPanel`/`PixelButton`, pemisahan modul `screens/`, `widgets/`, `game/`, dan branch workflow.
- **Pertemuan 3 (`MP-PM-03.md`) — Lifecycle & Form:** `initState`/`dispose` untuk controller, focus, ticker, sensor, & `SpriteAtlas` agar bebas leak; `GlobalKey<FormState>` + `CustomTextField` di `SubjectProfileScreen`; *Least Privilege* `setState` untuk state lokal saja.
- **Pertemuan 4 (`MP-PM-04.md`) — Provider & Penyimpanan Lokal:** `ChangeNotifierProvider<AppStateProvider>` (`watch` vs `read`), penyimpanan non-sensitif di `SharedPreferences` (settings, progress, custom drafts).
- **Pertemuan 5 (`MP-PM-05.md`) — `ListView` & Logging Aman:** `ListView.separated` di `LevelSelectScreen` + daftar scrollable di `LevelMakerScreen`/`LevelInspectorPanel`; `AppLogger` terbatas `kDebugMode` tanpa data sensitif. *(Package `http`, `flutter_secure_storage`, dan `.env` sengaja dihilangkan karena game 100% offline.)*
- **Pertemuan 6 (`MP-PM-06.md`) — SOLID, Repository, DI, Dartdoc & Test:** SRP/OCP/LSP/ISP/DIP lewat `InputController`, empat pasangan abstraksi-implementasi Repository (`Settings`, `Progress`, `CustomLevel`, `CustomSprite`), `DependencyInjector`, `AppConfig`, `Validators.sanitize` (`test/utils/validators_test.dart`), Dartdoc `///`, serta pipeline `SpriteAtlas` PNG + fallback Canvas dengan `FilterQuality.none`.
- **Pertemuan 10 (`MP-PM-10.md`) — Kamera, Galeri & Interaksi Sentuh:** Fitur **Custom Sprites** (`CustomSpritesScreen`, `CameraSpriteService`, `DevicePermissionHelper`, `CustomSpritePack`) memungkinkan pemain mengambil foto via kamera/galeri dengan *least-privilege runtime permission* (`image_picker` + `permission_handler`), otomatis *center-crop* ke PNG `128×128`, masker bulat + cincin warna profil untuk bola/ghost, *pinch-to-zoom* pratinjau detail, toggle aktif/nonaktif global, dan revert ke sprite original per slot atau seluruhnya.

---

## 8. Status Verifikasi Terakhir

- `flutter analyze`: **No issues found!**
- `flutter test`: Terverifikasi pada **10 berkas test** (`controls_and_persistence_test.dart`, `custom_sprites_test.dart`, `level_maker_test.dart`, `maze_and_levels_test.dart`, `physics_and_effects_test.dart`, `replay_ghost_plates_rewind_test.dart`, `sprite_assets_test.dart`, `stage2_levels_test.dart`, `widget_test.dart`, dan `utils/validators_test.dart`); 5 test lama yang bergantung kecepatan/tick di `physics_and_effects_test.dart`, `replay_ghost_plates_rewind_test.dart` (`6C`), dan `stage2_levels_test.dart` (`08`, `11`) masih sensitif terhadap tuning kecepatan manual di `movement_config.dart`.

# Project State — Loop Dice Maze (`pm_uas - Copy`)

Dokumen ini mendokumentasikan arsitektur, alur pembangunan, pemetaan modul praktikum (`MP-PM-02` s.d. `MP-PM-06`), serta bagian khusus untuk pengetahuan/teknik pengembangan game yang berada di luar modul praktikum.

---

## 1. Ringkasan Proyek

**Loop Dice Maze** adalah game puzzle labirin 2D bergaya retro pixel-art yang dibangun dengan **pure Flutter** (tanpa Flame dan tanpa physics engine eksternal). Setiap level dimainkan dalam dua fase:
1. **Run 1 (Recording):** Pemain mengarahkan bola-makhluk lab menuju `EXIT` sambil mengisi *pressure plate*. Posisi dan durasi injakan plate direkam secara deterministik.
2. **Run 2 (Ghost + Sentient Dice):** *Ghost* transparan memutar ulang rute Run 1 untuk membantu membuka pintu, sementara dadu sentien mengaktifkan urutan efek fisika deterministik (`Sticky`, `Glide`, `Shrink`, `Grow`, `Bounce`, `Phase`).

---

## 2. Pemetaan Modul Praktikum (`D:\Project\PMUTS\reference`)

### A. Pertemuan 2 (`MP-PM-02.md`) — Widget Dasar, Layout, Separation of Concerns & Git Branch
1. **StatelessWidget vs StatefulWidget:**
   - `StatelessWidget` digunakan untuk komponen statis atau yang hanya bergantung pada data dari parent/Provider: `MainMenuScreen`, `LevelSelectScreen`, `ResultsScreen`, `SettingsScreen`, `PixelPanel`, `PixelButton`, `PixelDiceFace`, `DiceHudWidget`, `StatRow`, `CustomTextField`.
   - `StatefulWidget` digunakan untuk UI dengan state lokal atau lifecycle aktif: `SubjectProfileScreen`, `CalibrationScreen`, `GameScreen`, `VirtualJoystickWidget`.
2. **Widget Layout Dasar:**
   - `Column` & `Row` untuk penyusunan HUD 2-baris di `GameScreen`, kartu level di `LevelSelectScreen`, dan tombol aksi di seluruh layar.
   - `Stack` & `Positioned` pada `GameScreen` (menumpuk kanvas labirin, banner status toast, overlay Pause, dan overlay Run 1 Complete) serta pada reticle kalibrasi di `CalibrationScreen`.
   - `Expanded` & `Flexible` digunakan agar area kanvas `CustomPaint` mengisi ruang vertikal yang tersedia tanpa overflow dan teks timer/tombol tidak terpotong di layar sempit (`360x740`).
   - `Container`, `BoxDecoration`, dan `EdgeInsets` dibungkus menjadi komponen reusable `PixelPanel` dan `PixelButton` di `lib/app/theme.dart`.
3. **Separation of Concerns (SoC):**
   - Widget reusable dipisah ke `lib/widgets/` (`custom_text_field.dart`, `pixel_dice_widget.dart`, `stat_row.dart`, `virtual_joystick.dart`).
   - Halaman dipisah ke `lib/screens/`.
   - Logika simulasi game terpisah total dari rendering (`GameController` vs `GameRenderer`).
4. **Git Branch Workflow (Langkah 9 `MP-PM-02`):**
   - Setiap kelompok fitur dikembangkan di branch terpisah (`chore/project-setup`, `feat/models-and-repositories`, `feat/provider-state-and-theme`, `feat/maze-physics-and-replay`, `feat/ui-screens-and-subject-form`, `test/unit-and-widget-tests`, `docs/project-state-and-readme`, `feat/png-sprite-pipeline`) lalu di-merge dengan `--no-ff` ke `main` dan branch fitur dihapus setelah merge.

---

### B. Pertemuan 3 (`MP-PM-03.md`) — StatefulWidget Lifecycle, Form Handling & Prinsip Least Privilege
1. **Siklus Hidup `StatefulWidget`:**
   - `initState()` digunakan di `SubjectProfileScreen` (mengisi nilai awal `TextEditingController`), `CalibrationScreen` (inisialisasi `TiltInput`), dan `GameScreen` (mendaftarkan `WidgetsBindingObserver`, inisialisasi kontrol & memuat level JSON).
   - `dispose()` selalu dipanggil untuk membersihkan resource (`_nameController.dispose()`, `_tagController.dispose()`, `_tiltInput.dispose()`, `_joystickInput.dispose()`, `_loop?.dispose()`, `_keyboardFocus.dispose()`, `WidgetsBinding.instance.removeObserver(this)`) agar tidak terjadi *memory leak*.
2. **Form & Validasi Input (`Form`, `GlobalKey<FormState>`, `TextFormField`):**
   - Diimplementasikan pada `SubjectProfileScreen` (`lib/screens/subject_profile_screen.dart`) dan widget reusable `CustomTextField` (`lib/widgets/custom_text_field.dart`).
   - Menggunakan `_formKey = GlobalKey<FormState>()` untuk memicu `validate()`, menampilkan pesan error secara langsung di bawah field, dan dialog konfirmasi saat penyimpanan berhasil.
3. **Prinsip *Least Privilege* pada `setState`:**
   - `setState()` hanya dipanggil untuk state lokal UI minimal (seperti `_isSaving`, `_calibrated`, `_hintDismissed`, `_loadError`), bukan untuk membungkus seluruh state global aplikasi.

---

### C. Pertemuan 4 (`MP-PM-04.md`) — State Management (`Provider`) & Penyimpanan Lokal (`SharedPreferences`)
1. **State Management dengan Package `provider` (Latihan 4 `MP-PM-04`):**
   - Menggantikan *prop drilling* dengan `ChangeNotifierProvider<AppStateProvider>` di `lib/main.dart`.
   - `AppStateProvider` (`lib/providers/app_state_provider.dart`) meng-extend `ChangeNotifier` dan memanggil `notifyListeners()` saat pengaturan atau progres level berubah.
   - Screen membaca state secara reaktif dengan `context.watch<AppStateProvider>()` (`MainMenuScreen`, `LevelSelectScreen`, `SettingsScreen`, `ResultsScreen`, `CalibrationScreen`, `GameScreen`) dan memanggil aksi mutasi tanpa rebuild dengan `context.read<AppStateProvider>()`.
2. **Penyimpanan Lokal `SharedPreferences` & Keamanan Data:**
   - Hanya data non-sensitif (nama subjek uji, tag lab, mode kontrol, sensitivitas tilt, toggle suara/getar, level terbuka tertinggi, dan best time per level) yang disimpan via `SharedPreferences`.
   - Tidak ada kredensial, token, atau password plaintext yang disimpan di `SharedPreferences`.

---

### D. Pertemuan 5 (`MP-PM-05.md`) — Logging Aman & `ListView`
1. **`ListView.separated`:**
   - Digunakan di `LevelSelectScreen` (`lib/screens/level_select_screen.dart`) untuk merender daftar chamber secara modular dengan pemisah yang konsisten.
2. **Logging Aman:**
   - `AppLogger` (`lib/utils/app_logger.dart`) membatasi log hanya pada mode debug (`kDebugMode`) dan hanya mencatat tag serta status event, tanpa membocorkan data sensitif.
3. *(Catatan HTTP & `flutter_secure_storage` dijelaskan pada Bagian Khusus di bawah karena cakupan game MVP adalah 100% offline.)*

---

### E. Pertemuan 6 (`MP-PM-06.md`) — Prinsip RPL (SOLID), Repository Pattern, Validasi/Sanitasi, DI, Dartdoc & Unit Test
1. **Prinsip SOLID:**
   - **SRP (Single Responsibility):** Tiap kelas memiliki satu tanggung jawab jelas (`CollisionSystem` untuk tabrakan, `RouteRecorder` untuk perekaman Run 1, `GhostPlayer` untuk playback Run 2, `GameRenderer` khusus visual Canvas, `Validators` khusus validasi/sanitasi).
   - **OCP (Open/Closed):** Efek dadu baru maupun tipe objek/level baru didefinisikan secara data-driven di `DiceEffect` dan JSON level tanpa mengubah logika inti game loop.
   - **LSP (Liskov Substitution):** `TiltInput` dan `JoystickInput` sama-sama mengimplementasikan abstraksi `InputController` dan dapat ditukar kapan saja saat runtime maupun pengujian.
   - **ISP (Interface Segregation):** `SettingsRepository` (`load`/`save`) dan `ProgressRepository` (`load`/`save`/`reset`) dipisah menjadi antarmuka kecil yang spesifik.
   - **DIP (Dependency Inversion):** `AppStateProvider` bergantung pada abstraksi `SettingsRepository` dan `ProgressRepository`, bukan langsung pada implementasi `SharedPreferences`.
2. **Repository Pattern:**
   - Abstraksi: `lib/repositories/settings_repository.dart`, `lib/repositories/progress_repository.dart`.
   - Implementasi: `lib/repositories/settings_repository_impl.dart`, `lib/repositories/progress_repository_impl.dart`.
3. **Dependency Injection (`DependencyInjector`):**
   - `lib/config/dependency_injector.dart` merakit instance repository ke `AppStateProvider` dan memudahkan injeksi mock saat pengujian.
4. **Konfigurasi Terpusat (`AppConfig`):**
   - `lib/config/app_config.dart` menyimpan konstanta konfigurasi aplikasi sehingga tidak tersebar sebagai *magic value* di UI.
5. **Validasi Sisi Klien & Sanitasi Input:**
   - `Validators` (`lib/utils/validators.dart`) menyediakan `sanitize()` (menghapus tag HTML/`<script>`) serta `validateSubjectName()` dan `validateSubjectTag()`.
   - `SettingsRepositoryImpl.load()` juga memvalidasi ulang data sebelum dipakai.
6. **Dokumentasi Dartdoc (`///`) & Unit Testing:**
   - Seluruh API publik pada model, repository, validator, provider, dan komponen game didokumentasikan dengan komentar `///`.
   - Pengujian unit `Validators` (Latihan 5 `MP-PM-06`) ditulis di `test/utils/validators_test.dart` bersama suite test lainnya.

---

## 3. Bagian Khusus: Pengetahuan & Implementasi di Luar Modul Praktikum

Bagian ini mencatat materi teknis penting pada proyek **Loop Dice Maze** yang **tidak dibahas** di modul `MP-PM-02` s.d. `MP-PM-06`:

1. **Alasan Omission Fitur HTTP, `flutter_secure_storage`, dan `.env` (`MP-PM-05` & `MP-PM-06`):**
   - Sesuai spesifikasi MVP (`Loop_Dice_Maze_MVP_Updated.md` §3 & §7), Loop Dice Maze adalah game **100% offline** tanpa akun online, REST API, maupun API key rahasia. Oleh karena itu, package `http`, `flutter_secure_storage`, dan `flutter_dotenv` sengaja tidak ditambahkan agar proyek tetap ramping tanpa dependency yang tidak terpakai.
2. **Game Loop Deterministik dengan `Ticker` (`lib/game/game_loop.dart` & `game_controller.dart`):**
   - Menggunakan Flutter `Ticker` dan *fixed-timestep accumulator* (`fixedDt = 1/60` detik, batas `maxFrameDt = 0.1s`) sehingga simulasi fisika dan timer berjalan independen terhadap *refresh rate* layar (60 Hz / 120 Hz) serta aman dari lonjakan delta waktu saat *pause/resume* atau app pindah ke background (`WidgetsBindingObserver`).
3. **Rendering 2D Pixel-Art via `CustomPainter` & `Canvas` (`lib/game/game_renderer.dart`):**
   - Menggambar grid lantai lab, dinding bevel pixel, pit, pressure plate + bar dwell, pintu, moving wall, tripwire, arrow tile, ghost transparan, serta bola makhluk dengan mata yang mengikuti arah gerak.
   - Menggunakan skala seragam (`min(availW / width, availH / height)`) agar proporsi kotak tile tidak terdistorsi di berbagai ukuran layar ponsel.
4. **Sistem Fisika 2D & Anti-Tunneling (`lib/game/physics/`):**
   - Kinematika sederhana berbasis koordinat sel grid: akselerasi vektor input, gaya *arrow tile* (`force / mass`), redaman eksponensial `exp(-friction * dt)`, batas kecepatan maksimum, dan **2 substeps** per tick dengan solver tumbukan **circle-vs-AABB iteratif (6 iterasi)** di `CollisionSystem`.
5. **Integrasi Sensor Akselerometer (`sensors_plus` pada `lib/game/input/tilt_input.dart`):**
   - Membaca stream akselerometer, menyimpan offset posisi netral dari `CalibrationScreen`, menerapkan *dead zone* (`0.08`) dan *sensitivity*, serta mendeteksi ketiadaan sensor (error stream atau timeout `1.5s`) untuk menampilkan fallback ke `VirtualJoystickWidget`.
6. **Sistem Perekaman Run 1, Ghost Run 2 & Cek Dwell (`lib/game/replay/`):**
   - `RouteRecorder` merekam `ReplaySample` per tick 60 Hz serta menghitung durasi *dwell* di setiap plate. Jika Run 1 selesai dengan dwell di bawah `requiredDwellSeconds`, `GameScreen` menampilkan peringatan jelas agar pemain dapat mengulang Run 1.
   - `GhostPlayer` memutar ulang rekaman pada Run 2 (tetap di posisi akhir setelah rekaman selesai), menekan plate sesuai posisi/massa rekaman, dan menerapkan penalti sentuh ghost (`+3s`) dengan *spawn grace guard* agar tidak langsung terkena penalti di `t = 0`.
7. **State Machine Efek Dadu Deterministik & Atomic Rewind (`lib/game/mechanics/`):**
   - Enam efek (`Sticky`, `Glide`, `Shrink`, `Grow`, `Bounce`, `Phase`) didefinisikan secara terpisah dari `MovementConfig` dasar.
   - `CheckpointState` menangkap dan memulihkan secara atomik posisi/kecepatan bola, tick simulasi, indeks urutan dadu, efek aktif, trigger yang sudah terpakai, timer pintu, dan `ghostTick` (gratis di Run 1 dengan memotong rekaman `truncateToTick`, penalti `+3s` di Run 2).
8. **Level Data-Driven JSON (`assets/levels/*.json` & `LevelLoader`):**
   - Tiga chamber handcrafted (`Chamber 01: First Echo`, `Chamber 02: The Attic`, `Chamber 03: The Cellar`) didefinisikan murni sebagai data JSON, mendukung grid ASCII sekaligus objek sub-sel (celah sempit `0.4` sel, *moving wall*, *low-sensor tripwire*, *phase barrier*, *crossSpeed pit*).
9. **Optimasi Build Android & Responsivitas Layar Ponsel:**
   - Penambahan `kotlin.incremental=false` dan `kotlin.compiler.execution.strategy=in-process` pada `android/gradle.properties` untuk mengatasi kegagalan penutupan cache incremental Kotlin (`.tab`) di Windows pada plugin `sensors_plus` & `shared_preferences_android`.
   - Penyesuaian layout `_buildTopHud` 2-baris pada `GameScreen` agar tidak terjadi overflow horizontal maupun pembungkusan teks timer vertikal pada layar ponsel sempit (`360px`).
10. **Pipeline Sprite PNG (`assets/sprite/`), `SpriteAtlas` & Fallback Otomatis:**
   - Seluruh aset visual menggunakan file `.png` terstruktur di bawah `assets/sprite/` dengan subfolder **`ui/`** (background menu `180×320`, logo `256×64`, wajah dadu `32×32`), **`actors/`** (bola per efek & ghost `16×16` s.d. `48×48`), dan **`tiles/`** (ubin lantai, dinding, barrier, pit, plate, pintu, moving wall `48×26`, arrow `32×32`, checkpoint, dice trigger, tripwire `32×8`). Setiap subfolder didaftarkan eksplisit di `pubspec.yaml` dan didokumentasikan di `sprite_list.md`.
   - `SpriteAtlas` (`lib/game/sprite_atlas.dart`) melakukan *preload* `rootBundle` menjadi `ui.Image` secara asinkron saat `GameScreen._initLevel()` dan membersihkannya via `dispose()` (menerapkan manajemen resource `MP-PM-03`).
   - `GameRenderer`, `PixelDiceFace`, dan `MainMenuScreen` merender PNG menggunakan **`FilterQuality.none`** (`isAntiAlias = false`) agar pixel art tetap tajam, serta memiliki **fallback otomatis ke gambar primitif `Canvas` / teks** apabila suatu aset PNG gagal dimuat atau belum tersedia.

---

## 4. Status Verifikasi Terakhir

- `flutter analyze`: **No issues found**
- `flutter test`: **Seluruh unit & widget test lulus** (`validators_test.dart`, `controls_and_persistence_test.dart`, `maze_and_levels_test.dart`, `physics_and_effects_test.dart`, `replay_ghost_plates_rewind_test.dart`, `sprite_assets_test.dart`, serta `widget_test.dart`).

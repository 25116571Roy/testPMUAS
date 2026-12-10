# Sprite & Pixel-Size Specification — Loop Dice Maze

All sprites are stored under **`assets/sprite/`** and exported as **`.png`** with transparent backgrounds (except full-screen backgrounds, which can be `.png` or `.jpg`), and rendered with **`FilterQuality.none`** (`isAntiAlias = false`) so pixel art stays crisp.

*(Note: your custom root sample `assets/sprite/Dice.png` is preserved in `assets/sprite/`, while in-game sprites live cleanly inside `ui/`, `actors/`, and `tiles/`.)*

**Base Grid Unit:** `1 grid cell = 32 × 32 px` (clean 16-bit/32-bit retro scale; `16 × 16 px` also works if you prefer chunkier pixels, as long as all tiles use the same base size).

---

## 1. UI & Menu Assets

| Asset File (`assets/sprite/...`) | Implemented Size (px) | Notes |
|---|---:|---|
| `ui/menu_bg.png` | `180 × 320` | 9:16 portrait forgotten-lab background; scales cleanly with `BoxFit.cover` + `FilterQuality.none`. |
| `ui/game_logo.png` | `256 × 64` | Title banner displayed on `MainMenuScreen` (with automatic text fallback). |
| `ui/dice_sleep.png` | `32 × 32` | Dormant/asleep sentient die face (used in Run 1 / `DiceEffect.none`). |
| `ui/dice_1_sticky.png` | `32 × 32` | Die face 1 pip — Sticky (lime green accent `#9CCC65`). |
| `ui/dice_2_glide.png` | `32 × 32` | Die face 2 pips — Glide (frost cyan accent `#80DEEA`). |
| `ui/dice_3_shrink.png` | `32 × 32` | Die face 3 pips — Shrink (amber yellow `#FFD54F`). |
| `ui/dice_4_grow.png` | `32 × 32` | Die face 4 pips — Grow (crimson `#EF5350`). |
| `ui/dice_5_bounce.png` | `32 × 32` | Die face 5 pips — Bounce (orange `#FF8A50`). |
| `ui/dice_6_phase.png` | `32 × 32` | Die face 6 pips — Phase (violet `#BA68C8`). |

---

## 2. Player Ball, Effects & Ghost Sprites

> **Rendering note:** In `GameRenderer`, the creature sprite is mapped directly to its collision diameter (`2 * radius`). Keep the circular body touching the edges of the square PNG (minimal empty margin) so visual edges match wall collisions accurately.

| Asset File (`assets/sprite/...`) | Implemented Size (px) | In-Game Scale | Notes |
|---|---:|---|---|
| `actors/ball_normal.png` | `32 × 32` | `0.55` cell | Base living lab ball-creature (cyan). |
| `actors/ball_sticky.png` | `32 × 32` | `0.55` cell | Sticky state (gooey green droplets/rim). |
| `actors/ball_glide.png` | `32 × 32` | `0.55` cell | Glide state (icy/smooth glossy highlight). |
| `actors/ball_shrink.png` | `16 × 16` | `0.275` cell | Shrunken tiny form (fits `0.4`-cell gaps). |
| `actors/ball_grow.png` | `48 × 48` | `0.85` cell | Heavy giant form (presses heavy plates). |
| `actors/ball_bounce.png` | `32 × 32` | `0.55` cell | Elastic spring-ring look. |
| `actors/ball_phase.png` | `32 × 32` | `0.55` cell | Semi-transparent purple energy form. |
| `actors/ghost.png` | `32 × 32` | `0.55` cell | Run 2 ghost replay (semi-transparent cyan silhouette). |

*(Optional: export a `64 × 32` or `128 × 32` horizontal spritesheet per state if you later add multi-frame roll animation.)*

---

## 3. Maze Tiles & Interactive Objects (`1 cell = 32 × 32 px`)

| Asset File (`assets/sprite/...`) | Implemented Size (px) | Grid Footprint in Levels | Notes |
|---|---:|---|---|
| `tiles/floor_a.png` | `32 × 32` | `1.0 × 1.0` | Dark lab tile A (checkerboard). |
| `tiles/floor_b.png` | `32 × 32` | `1.0 × 1.0` | Dark lab tile B (subtle rivet/panel variation). |
| `tiles/wall.png` | `32 × 32` | `1.0 × 1.0` (and tiled) | Top-lit lab wall block. |
| `tiles/barrier_phase.png` | `32 × 32` | `1.0 × 1.0` – `3.0 × 1.0` | Purple phaseable energy grid (repeated cleanly across wide barriers). |
| `tiles/pit.png` | `32 × 32` | `1.0 × 1.0` – `7.0 × 1.0` | Dark abyss pit tile (tiled horizontally across `7.0 × 1.0` in Level 2). |
| `tiles/spawn.png` | `32 × 32` | `1.0 × 1.0` | Starting chamber pad. |
| `tiles/exit.png` | `32 × 32` | `1.0 × 1.0` | Glowing green escape portal. |
| `tiles/plate_idle.png` | `32 × 32` | `1.0 × 1.0` – `1.2 × 1.2` | Unpressed amber pressure plate. |
| `tiles/plate_pressed.png` | `32 × 32` | `1.0 × 1.0` – `1.2 × 1.2` | Active/depressed glowing plate. |
| `tiles/plate_heavy.png` | `32 × 32` | `1.0 × 1.0` | Distinct heavy-weight plate for `minWeight > 1.0` when idle. |
| `tiles/door_closed.png` | `32 × 32` | `1.0 × 1.0` | Locked blast door / laser barrier. |
| `tiles/door_open.png` | `32 × 32` | `1.0 × 1.0` | Retracted/open floor door track. |
| `tiles/moving_wall.png` | `48 × 26` | `1.5 × 0.8` (Level 3) | Industrial sliding hazard block. |
| `tiles/arrow_right.png` | `32 × 32` | `1.5 × 1.0` (Level 3) | Pointing **right (`0°`)**; `GameRenderer` rotates it automatically for any `angleDegrees`. |
| `tiles/checkpoint_idle.png` | `32 × 32` | `1.0 × 1.0` | Inactive cyan checkpoint pad. |
| `tiles/checkpoint_active.png` | `32 × 32` | `1.0 × 1.0` | Captured green checkpoint beacon. |
| `tiles/dice_trigger.png` | `32 × 32` | `1.0 × 1.0` | Floor pad that rolls the sentient die in Run 2. |
| `tiles/tripwire.png` | `32 × 8` | `1.2 × 0.25` – `7.0 × 0.25` | Standard laser sensor beam. |
| `tiles/tripwire_low.png` | `32 × 8` | `1.2 × 0.25` – `7.0 × 0.25` | Dashed cyan `lowSensor` tripwire (bypassable when shrunk). |

---

## 4. Recommended Audio Companion List (`assets/audio/`)

| Asset File | Format | Usage |
|---|---|---|
| `audio/bgm_menu.ogg` | `.ogg` | Looping Main Menu / Level Select theme |
| `audio/bgm_lab.ogg` | `.ogg` | Looping in-chamber background music |
| `audio/sfx_roll.ogg` | `.ogg` / `.wav` | Short seamless loop scaled by `ball.speed` |
| `audio/sfx_wall_hit.wav` | `.wav` | Soft thud on wall contact (with cooldown) |
| `audio/sfx_bounce.wav` | `.wav` | Spring rebound sound during `Bounce` effect |
| `audio/sfx_dice_roll.wav` | `.wav` | Sentient die effect change |
| `audio/sfx_plate_door.wav` | `.wav` | Pressure plate / door open click |
| `audio/sfx_hazard.wav` | `.wav` | Pit fall / tripwire / ghost touch alert |
| `audio/sfx_rewind.wav` | `.wav` | Tape-rewind sweep on checkpoint restore |
| `audio/sfx_victory.wav` | `.wav` | Chamber cleared jingle |

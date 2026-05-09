# SoundEngine.lua -- Documentation

## Purpose
Sound effects system for Air Hockey.  Documents all sound types with
detailed synthesis parameters from the original Web Audio API
implementation.  All playback is TODO(MAKER) -- the MAKER port should
use UrhoX audio playback with pre-generated sound files or the UrhoX
audio API.

## Dependencies
None (standalone module).

## Sound Types

### 1. Paddle Hit (shape-specific)
Triggered on puck-paddle collision with impulse > 0.5.

#### Circle/Polygon (sides=0 or >4, symmetryTier <= 7)
- **Noise burst**: bandpass filter at 1800 + intensity*2400 Hz, Q=0.8
  - Volume: 0.15..0.75 * 0.7
  - Duration: 0.06 + intensity*0.03 seconds
- **Triangle oscillator**: freq = 220 + intensity*280 Hz, dropping to 40%
  - Volume: 0.15..0.75 * 0.5
  - Duration: 0.1s
- **Sub-bass** (intensity > 0.5): 80Hz sine, duration 0.12s

#### Triangle (sides=3, symmetryTier <= 7)
- **Metallic ding**: sine at 1200+intensity*600 Hz, dropping to 400Hz
  - Volume: 0.5 of base, Duration: 0.15s
- **Harmonic**: sine at 2400+intensity*400 Hz, dropping to 800Hz
  - Volume: 0.25 of base, Duration: 0.1s
- **Click**: noise burst at 5000Hz, Q=2.0, Duration: 0.03s
- **Sub-bass** (intensity > 0.5): 80Hz sine

#### Square (sides=4, symmetryTier <= 7)
- **Thud**: sine 100+intensity*60 Hz, dropping to 40Hz
  - Volume: 0.7 of base, Duration: 0.12s
- **Sub-bass**: triangle 60Hz dropping to 30Hz
  - Volume: 0.5 of base, Duration: 0.15s
- **Attack**: noise at 800Hz, Q=0.5, Duration: 0.04s

#### High Asymmetry (symmetryTier > 7)
Random selection from 4 categories:
1. **Rubber duck quack**: square 800->300Hz + square 600->200Hz
2. **Spring boing**: sine 200->1200Hz + sine 150->900Hz
3. **Glass shatter**: noise 6000Hz + noise 8000Hz + sine 2000->800Hz
4. **Cartoon bonk**: triangle 600->100Hz + square 1200->400Hz + noise

### 2. Wall Hit
- Single sine oscillator: 600 + intensity*400 Hz, dropping to 200Hz
- Volume: clamp(0.08 + intensity*0.25, 0.08, 0.3)
- Duration: 0.05s

### 3. Goal
#### Player Goal (scored)
- Ascending arpeggio: 440, 554, 659, 880 Hz
- Gap: 0.08s between notes
- Volume: 0.3
- Each note: sine, 0.25s, fast attack (0.02s), exponential decay

#### AI Goal (conceded)
- Descending arpeggio: 440, 370, 311, 220 Hz
- Gap: 0.1s between notes
- Volume: 0.25
- Each note: sine, 0.25s, fast attack (0.02s), exponential decay

## API

### M.playPaddleHit(intensity, sides, symmetryTier)
TODO(MAKER): Plays shape-specific paddle hit sound.
- `intensity`: 0..1 normalised collision strength
- `sides`: paddle polygon sides (0=circle, 3=triangle, 4=square, etc.)
- `symmetryTier`: 1..12 (>7 = silly sounds)

### M.playWallHit(intensity)
TODO(MAKER): Plays wall bounce sound.
- `intensity`: 0..1 normalised impact speed

### M.playGoal(isPlayerGoal)
TODO(MAKER): Plays goal scored sound.
- `isPlayerGoal`: true = ascending celebration, false = descending sad

### M.processSoundQueue(soundEvents)
Processes a list of sound events from `Juice.getSoundTriggers()`.
Each event has a `type` field: "paddleHit", "wallHit", or "goal".

### M.init()
TODO(MAKER): Initialises the UrhoX audio system.

## MAKER Implementation Notes

### Option A: Pre-generated Sound Files
Generate sound files offline matching the synthesis parameters above.
Suggested files:
- `Sounds/hit_circle.wav` -- circle/polygon hit
- `Sounds/hit_triangle.wav` -- metallic ding
- `Sounds/hit_square.wav` -- heavy thud
- `Sounds/hit_silly_1.wav` through `_4.wav` -- quirky sounds
- `Sounds/wall_hit.wav` -- soft tok
- `Sounds/goal_player.wav` -- ascending arpeggio
- `Sounds/goal_ai.wav` -- descending arpeggio

Vary pitch and volume at runtime based on intensity.

### Option B: UrhoX Audio API
Use SoundSource components with programmatic waveform generation
if the engine supports it.

### Option C: AI-Generated Sounds
Use AI tools to generate sound effects matching the descriptions
above, then load as UrhoX Sound resources.

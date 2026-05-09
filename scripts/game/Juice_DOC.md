# Juice.lua -- Documentation

## Purpose
Manages all "game juice" (visual feedback) state as pure data with no
rendering.  The rendering layer (TableBuilder.lua) reads juice state
each frame and applies visual effects accordingly.

Ported from `index.html` -- the `juice` object, collision-triggered
juice in `resolvePuckVsPaddleShape()`, goal juice in
`containPuckOrScore()`, and per-frame decay in `renderScene()`.

## Dependencies
- `game.Config` -- constants only

## API

### M.createJuiceState() -> table
Returns a fresh mutable juice-state record with all fields at their
default values:

| Field | Default | Description |
|-------|---------|-------------|
| shakeIntensity | 0 | Current screen shake amplitude |
| shakeDecay | 0.88 | Per-frame multiplicative decay for shake |
| hitFreezeFrames | 0 | Remaining hitstop frames |
| hitFlashPlayer | 0 | Player paddle emissive flash (0..1) |
| hitFlashPuck | 0 | Puck emissive flash (0..1) |
| hitScalePlayer | 1.0 | Player paddle scale pulse |
| hitScalePuck | 1.0 | Puck scale pulse |
| goalFlash | 0 | Full-screen white flash overlay (0..1) |
| cameraZoomOffset | 0 | Camera Y offset for zoom effect |
| puckCurve | 0 | Current curve-shot lateral force |
| puckCurveDir | 0 | Curve direction (-1 or 1) |
| puckCurveDecay | 0.97 | Per-frame curve decay |
| puckSizeMut | 1.0 | Current puck visual scale multiplier |
| puckSizeMutTarget | 1.0 | Target puck scale (interpolated to) |
| screenTilt | 0 | Screen rotation in degrees |

### M.triggerCollisionJuice(juice, impulse, intensity, sides, symTier, label, isSlowMo, skillState)
Called when the puck collides with a paddle.  Sets:
- Screen shake proportional to intensity
- Hit flash on puck (and player if label="player")
- Scale pulse on both puck and player paddle
- Hitstop frames on strong hits (impulse > 14)
- Curve shot if symmetryTier > 3 and label="player"
- Screen tilt if symmetryTier > 6 and label="player"
- Slow-mo visual feedback if isSlowMo is true
- Queues a "paddleHit" sound event

### M.triggerPuckSizeMutation(juice, sizeTier)
Sets `puckSizeMutTarget` based on DNA size tier:
- sizeTier >= 4: larger puck (1.3 + ...)
- sizeTier <= 2: smaller puck (0.75 - ...)
- sizeTier == 3: normal (1.0)

### M.triggerGoalJuice(juice, isPlayerGoal)
Sets strong shake (0.5), goal flash (1.0), camera zoom (2.5),
resets puck curve and size.  Queues a "goal" sound event.

### M.triggerWallJuice(juice, wallSpeed)
Queues a "wallHit" sound event with intensity proportional to wall
speed.

### M.updateJuice(juice, dt)
Decays all juice values per frame.  Call once per render frame.
Handles exponential decay for shake, flash, scale, tilt, and
interpolation for puck size mutation.

### M.getSoundTriggers(juice) -> table
Returns the list of queued sound events and clears the queue.
Each event is a table like:
```lua
{type="paddleHit", intensity=0.5, sides=3, symTier=6}
{type="wallHit",   intensity=0.3}
{type="goal",      isPlayerGoal=true}
```

### M.resetJuice(juice)
Resets all juice values to defaults.  Call on round reset.

## Rendering Notes
The actual visual rendering of juice effects (screen shake, flash
overlays, emissive materials, scale transforms, screen tilt CSS) is
TODO(MAKER) in `TableBuilder.lua`.  This module only manages the
numerical state that drives those visuals.

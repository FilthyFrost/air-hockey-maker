# InputHandler.lua -- Documentation

## Purpose
Input processing for Air Hockey.  Converts raw screen coordinates to
table-space positions, calculates strike velocity from pointer
movement deltas, and manages pointer state tracking.

Ported from `index.html`: `screenToTablePoint()`,
`screenToPlayerTarget()`, `clampPaddleTarget()`, and the pointer
event handlers for mouse and touch.

## Dependencies
- `game.Config` -- physics constants (strikeVelocityScale, maxStrikeSpeed)
- `game.Skills` -- optional, for processSkillActivation

## API

### M.createInputState() -> table
Returns a fresh input-state record:
```lua
{lastPointer=nil, activePointerId=nil, useSkillFlag=false}
```

`lastPointer` tracks the previous pointer event for velocity
calculation:
```lua
{x=screenX, y=screenY, time=timestamp, tablePoint={x,y}}
```

### M.screenToTablePoint(screenX, screenY, camera, tablePlane) -> table|nil
Converts screen pixel coordinates to a 3D point on the table plane.
Returns `{x, z}` in table coordinates, or nil if the ray misses.

**TODO(MAKER)**: Uses UrhoX camera raycast:
```lua
local ray = camera:GetScreenRay(nx, ny)
local hitDist = ray:HitDistance(Plane(Vector3.UP, 0))
local hitPoint = ray.origin + ray.direction * hitDist
return {x = hitPoint.x, z = hitPoint.z}
```

### M.processPointerMove(inputState, screenX, screenY, eventTime, player, cfg)
Main input processing function.  Called on every mousemove/touchmove:
1. Converts screen coords to table point
2. Clamps target to valid play area (X: -4.2..4.2, Y: 1+radius..9-radius)
3. Calculates strike velocity from pointer delta:
   - `dt = clamp((now - lastTime) / 1000, 1/120, 0.08)`
   - `rawVel = delta * strikeVelocityScale / dt`
   - Clamped to `maxStrikeSpeed`
4. Updates `player.targetPos`, `player.inputVel`, `player.strikeVel`
5. Stores pointer state for next frame

### M.processSkillActivation(skillState, player, puck, cfg) -> boolean
Checks if skill can be activated (cooldown=0, not active, not stunned)
and delegates to `Skills.activateSkill()`.

### M.clearPointer(inputState)
Clears pointer tracking.  Call on touchend/pointerup.

### M.setupInputHandlers(inputState, gameState, player, cfg)
TODO(MAKER): Registers UrhoX input event handlers for touch and mouse.

## Input Flow

```
Screen Event (touchmove/mousemove)
  |
  v
screenToTablePoint(screenX, screenY)  -- TODO(MAKER): UrhoX raycast
  |
  v
Clamp to play area
  |
  v
Calculate strike velocity from delta
  |
  v
Update player.targetPos, inputVel, strikeVel
```

## Play Area Bounds
- X: -4.2 to 4.2 (table half-width minus margin)
- Y: 1.0 + playerRadius to 9.0 - playerRadius (player's half only)

## Velocity Calculation
Strike velocity is calculated from successive pointer positions:
- `strikeVelocityScale = 1.65` (from Config.physics)
- `maxStrikeSpeed = 48.0`
- Input velocity decays at `strikeMemoryDecay = 8.5` per second in the
  physics step (not in this module)

## MAKER Implementation Notes
- The key challenge is `screenToTablePoint()` which requires UrhoX
  camera raycast
- For touch devices, use `TouchMove`/`TouchEnd` events
- For mouse, use `MouseMove`/`MouseButtonDown` events
- Skill activation can use click/tap or a dedicated UI button
- The original JS supports both simultaneous mouse (movement) and
  click (skill) -- replicate via UrhoX event system

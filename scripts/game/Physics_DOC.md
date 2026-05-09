# Physics.lua -- Module Documentation

## Purpose

Pure-math puck and paddle physics for Air Hockey. Handles velocity clamping, paddle tracking (exponential spring), puck integration with drag/sleep, and wall/goal containment. No rendering or engine dependencies.

## Original JS Location References

| Lua function              | JS source (index.html)      | JS function              |
|---------------------------|-----------------------------|--------------------------|
| `M.limitVelocity`         | line 1940                   | `limitVelocity`          |
| `M.clampPuckSpeed`        | lines 1945-1947             | `clampPuckSpeed`         |
| `M.movePaddleToTarget`    | lines 1949-1958             | `movePaddleToTarget`     |
| `M.updatePuck`            | lines 2362-2367             | inline in `updatePhysicsStep` |
| `M.containPuckOrScore`    | lines 2227-2284             | `containPuckOrScore`     |

## Core Algorithm Descriptions

### limitVelocity / clampPuckSpeed
Simple magnitude clamp: if `|v| > maxSpeed`, scale vector to `maxSpeed` while preserving direction.

### movePaddleToTarget (Exponential Spring)
Each frame the paddle moves toward `targetPos` by a fraction determined by `response` and `dt`:
```
fraction = 1 - exp(-response * dt)
step = (targetPos - pos) * fraction
step = clamp(step, maxSpeed * dt)
pos += step
vel = step / dt
```
This creates smooth, framerate-independent tracking with configurable responsiveness.

### updatePuck (Integration + Drag + Sleep)
1. Position integration: `pos += vel * dt * slowFactor`
2. Exponential drag: `vel *= exp(-(linearDrag + surfaceMicroFriction) * dt)`
3. Sleep: if `|vel| < sleepSpeed`, zero the velocity.

The `slowFactor` parameter (default 1.0) supports the slow-motion skill without altering drag behavior.

### containPuckOrScore (Wall Bounce + Goal Detection)
1. NaN guard -- returns `"nan_reset"` if any puck value is non-finite.
2. Side walls (X): clamp position, reflect velocity with `wallRestitution`.
3. End walls (Y): if `|pos.x| < goalWidth/2`, it is a goal (returns `"ai"` or `"player"`). Otherwise bounce off end wall.

The return convention: `nil` = no goal, `"ai"` = AI concedes, `"player"` = player concedes, `"nan_reset"` = error state.

## TODO Items for MAKER AI

- [ ] Add banana-curve-shot integration (currently in JS juice layer, lines 2369-2379). Decide whether curve belongs in Physics or in a Juice module.
- [ ] Paddle containment (clamping paddle to its half of the table) is done in the JS game loop, not here. Consider adding `M.clampPaddleToHalf(paddle, config, label)`.
- [ ] The JS `strikeMemoryDecay` exponential on `inputVel`/`strikeVel` is applied in the game loop (line 2306-2308). May want a helper here.

## Dependencies

- `Config.lua` (caller passes `Config.physics` as the `config` parameter)

No UrhoX, THREE, or engine calls.

## How to Test

```lua
local Physics = require("scripts.game.Physics")

-- limitVelocity
local vx, vy = Physics.limitVelocity(30, 40, 25)  -- |v|=50, clamped to 25
local len = math.sqrt(vx*vx + vy*vy)
assert(math.abs(len - 25) < 0.001, "limitVelocity failed")

-- movePaddleToTarget
local paddle = {
    pos = {x=0, y=0}, vel = {x=0, y=0}, prevPos = {x=0, y=0},
    targetPos = {x=5, y=0}, response = 30, maxSpeed = 50,
}
Physics.movePaddleToTarget(paddle, 1/120)
assert(paddle.pos.x > 0, "paddle should move toward target")

-- updatePuck
local Config = require("scripts.game.Config")
local puck = {
    pos = {x=0, y=0}, vel = {x=10, y=0}, prevPos = {x=0, y=0},
    radius = 0.6,
}
Physics.updatePuck(puck, 1/120, Config.physics)
assert(puck.pos.x > 0, "puck should advance")

-- containPuckOrScore
puck.pos.x = 0; puck.pos.y = -11; puck.vel.y = -5
local result = Physics.containPuckOrScore(puck, Config, Config.physics)
assert(result == "ai", "should be AI goal")

print("Physics.lua: all assertions passed")
```

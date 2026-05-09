# AI.lua -- Module Documentation

## Purpose

AI.lua implements the AI opponent's decision-making: target position selection
based on puck state, corner-stuck detection and recovery, and boundary clamping.
The AI does not directly move the paddle -- it sets `targetPos`, and the physics
layer's `movePaddleToTarget()` handles the actual movement with speed limits.

## Original JS Location

| Component                | index.html lines |
|---------------------------|------------------|
| AI block in `updatePhysicsStep()` | 2317-2357 |
| Corner-stuck detection    | 2322-2341        |
| Normal tracking           | 2343-2349        |
| Home position return      | 2350-2353        |
| Bounds clamping           | 2354-2355        |

## Core Algorithms

### Corner-Stuck Detection

The AI detects when the puck is trapped in a corner of the AI half:

```
nearCorner = puckInAIHalf
    AND |puck.x| > (tableW/2 - puckRadius - 1.5)
    AND puck.y < -(tableL/2 - puckRadius - 2.5)

isStuck = nearCorner AND puckSpeed < 3.0
```

Frame counter logic:
```
if isStuck:  cornerStuckFrames += 1
else:        cornerStuckFrames = max(0, cornerStuckFrames - 3)
```

The decay rate of 3 means stuck status lingers briefly but clears quickly
once the puck escapes.

### Stuck Recovery (> 60 frames)

When stuck for more than 60 frames (~0.5 seconds at 120Hz):
- AI retreats to center: `targetPos = (0, -4.5)`
- This creates space for the puck to escape the corner naturally

### Forced Nudge (> 120 frames, speed < 1.5)

When deeply stuck:
```
puck.vel.x += -sign(puck.x) * 3.0   -- push toward center X
puck.vel.y += 2.0                     -- push toward player half
cornerStuckFrames = 0                 -- reset counter
```

### Normal Tracking (puck in AI half)

```
trackX = puck.x * 0.86              -- slight center bias
cornerAvoid = nearCorner ? -sign(puck.x) * 1.2 : 0
targetPos.x = trackX + cornerAvoid
targetPos.y = puck.y - 1.1          -- stay behind puck
```

The 0.86 multiplier prevents the AI from chasing the puck to extreme X
positions, maintaining better center coverage.

### Home Position (puck in player half)

```
targetPos = (0, -5.8)
```

The AI waits near the center of its half, ready to react.

### Bounds Clamping

```
targetPos.x = clamp(targetPos.x, -4.2, 4.2)
targetPos.y = clamp(targetPos.y, -8.65, -1.15)
```

- X bounds: 0.8 units inside each wall (tableW/2 = 5.0)
- Y bounds: bottom = near AI goal line, top = just past center line

## TODO Items (MAKER)

- [ ] **Difficulty levels**: Current AI is single-difficulty; add speed/reaction
      modifiers for easy/medium/hard
- [ ] **Skill awareness**: AI currently ignores field effects and skills;
      could dodge swamp zones, avoid vortex centers, react to freeze ray
- [ ] **Prediction**: AI tracks current puck position; could predict trajectory
      for more challenging gameplay
- [ ] **Slow-Mo response**: During slow-mo (skill type 8), JS sets
      `a.maxSpeed = 2` -- this should be integrated with the physics layer
- [ ] **Paddle shape awareness**: AI bounds are fixed rectangles; could account
      for the AI paddle's actual collision profile shape
- [ ] **movePaddleToTarget**: The movement function itself is not in this module;
      it lives in the physics layer and applies speed limits, smoothing

## Dependencies

- No external dependencies (pure logic module)
- Expects paddle/puck tables with `pos`, `vel`, `radius`, `targetPos` fields
- `config` table must provide `tableW`, `tableL`

## How to Test

```lua
local AI = require("scripts.game.AI")

local aiState  = AI.createAIState()
local aiPaddle = { pos = {x=0, y=-5.8}, targetPos = {x=0, y=-5.8}, radius = 0.8 }
local puck     = { pos = {x=0, y=0}, vel = {x=0, y=0}, radius = 0.6 }
local config   = { tableW = 10, tableL = 20 }

-- Puck in player half: AI should go home
AI.updateAI(aiState, aiPaddle, puck, config)
assert(aiPaddle.targetPos.x == 0)
assert(aiPaddle.targetPos.y == -5.8)

-- Puck in AI half: AI should track
puck.pos.y = -3
puck.vel.y = -2
AI.updateAI(aiState, aiPaddle, puck, config)
assert(aiPaddle.targetPos.x == 0)        -- puck.x=0 * 0.86 = 0
assert(aiPaddle.targetPos.y == -3 - 1.1) -- -4.1

-- Corner stuck: simulate 70 frames of corner position
puck.pos.x = 4.0
puck.pos.y = -8.5
puck.vel.x = 0.5
puck.vel.y = 0.5
for i = 1, 70 do
    AI.updateAI(aiState, aiPaddle, puck, config)
end
assert(aiPaddle.targetPos.x == 0,    "Should retreat to center X")
assert(aiPaddle.targetPos.y == -4.5, "Should retreat to center Y")

-- Bounds clamping
puck.pos.x = 100
puck.pos.y = -3
aiState.cornerStuckFrames = 0
AI.updateAI(aiState, aiPaddle, puck, config)
assert(aiPaddle.targetPos.x <= 4.2, "X should be clamped")
assert(aiPaddle.targetPos.y >= -8.65, "Y should be clamped")
```

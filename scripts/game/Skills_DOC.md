# Skills.lua -- Module Documentation

## Purpose

Skills.lua implements the complete skill system for the air hockey game: 8 unique
skills mapped to paddle polygon side counts, activation logic, per-frame updates,
field effects (zone-based environmental modifiers), and fission puck spawning.

## Original JS Location

| Component               | index.html lines |
|--------------------------|------------------|
| `SKILL_DEFS`             | 554-563          |
| `skill` state object     | 565-576          |
| `chaosB / chaosR`        | 579-580          |
| `initSkill()`            | 582-600          |
| `activateSkill()`        | 602-681          |
| `updateSkill()`          | 683-820          |
| `spawnFieldEffect()`     | 836-857          |
| `updateFieldEffects()`   | 859-960          |
| `spawnFissionPucks()`    | 975-994          |
| `updateFissionPucks()`   | 996-1030         |

## Core Algorithms

### Chaos Parameter

`chaosT = (symmetryTier - 1) / 11` maps symmetry tier [1..12] to [0..1].
Higher chaos makes skills stronger but less predictable.

- `chaosB(base, range, t) = base + range * t^1.5` (steeper scaling)
- `chaosR(base, range, t) = base + range * t^1.3` (gentler scaling)

### Cooldown Formula

```
maxCooldown = baseCd * (0.7 + sizeTier * 0.12)
```

At sizeTier=1: cd = baseCd * 0.82; at sizeTier=5: cd = baseCd * 1.30.

### Skill Behaviors

| sides | Name         | Type       | Behavior |
|-------|-------------|------------|----------|
| 0     | Vortex      | 2s paint   | Places vortex zones; puck gets perpendicular force = `(3 + 12*t^1.5) * dt` |
| 3     | Freeze Ray  | Projectile | Shoots ray at speed `14 + 16*t^1.2`; bounces `1 + 4*t^1.3` times; freezes target for `chaosB(0.8, 1.8)` seconds |
| 4     | Swamp       | 2s paint   | Places slow zones; drag formula: `vel *= max(minSpeed/speed, 1-(1-slowFactor)*0.08)` per frame; single-application |
| 5     | Fission     | Next-hit   | Arms puck; on hit spawns `floor(2 + 2*t^1.5)` pucks at spread `(15+35*t^1.3) deg` |
| 6     | Honeycomb   | Trap zone  | Captures puck, holds `0.3 + 0.2*bounces` sec, launches at `speed * (1.5+1.5*t^1.5)` |
| 8     | Slow-Mo     | Duration   | World at 8% speed, player normal; accumulates energy; releases `min(stored, maxEnergy)` on end |
| 10    | Ice Trail   | 2s paint   | Puck path creates ice zones; speed boost = `1 + (mul-1)*dt*2` per frame, capped at `mul` |
| 12    | Mirror Rush | Teleport   | Teleports to mirror Y + random X offset; returns after `chaosB(0.8, 1.2)` sec with 0.3s stun |

### Field Effect Zone Logic

Zone effects use **single-application per frame** to prevent stacking:
```
puckZoneApplied = { swamp=false, ice=false, vortex=false }
-- First zone of each type encountered sets the flag
-- After iterating all zones, apply effects ONCE
```

- **Swamp**: `vel *= max(minSpeed/speed, 1-(1-factor)*0.08)` where `minSpeed = 1.2`
- **Ice**: `vel *= min(1 + (mul-1)*dt*2, mul)`
- **Vortex**: perpendicular force = `(-toPuckY, toPuckX).normalize() * force * dt`
- **Trap**: capture -> hold -> launch at `capturedSpeed * launchSpeedMul` at randomized angle

### Fission Puck Spread

```
baseAngle = atan2(mainVel.y, mainVel.x)
for i in 1..count-1:
    offset = i * spreadAngle / count * alternating_sign
    speed  = mainSpeed * (0.7 + random()*0.3)
```

Fission pucks bounce off walls, score goals, expire after 4 seconds.

### Freeze Ray Collision

Ray checks three targets each frame:
1. AI paddle: `dist < aiRadius + 0.3` -> freeze AI for `freezeDur` seconds
2. Puck: `dist < puckRadius + 0.2` -> freeze puck for `freezeDur * 0.8` seconds
3. Self (if `canHitSelf` and `bounces > 0`): stun player for `freezeDur * 0.6` seconds

`canHitSelf` probability: `t^1.8` (only triggers at high chaos).

## TODO Items (MAKER)

- [ ] **Visual field effects**: Create UrhoX zone meshes (circle geometry,
      semi-transparent materials per zone type)
- [ ] **Ray beam rendering**: Animated beam trail for freeze ray
- [ ] **Fission puck visuals**: Smaller colored cylinders with fade-out
- [ ] **clampPuckSpeed integration**: Several places mark TODO for speed capping;
      wire up to physics config `maxPuckSpeed = 38`
- [ ] **SFX hooks**: Replace JS `SFX.*` calls with UrhoX `SoundSource` triggers
- [ ] **Juice effects**: Shake, flash, particles on skill activation/hit

## Dependencies

- No external dependencies (pure logic module)
- Expects caller to provide paddle/puck tables matching the documented format
- Field effects are returned as spawn-request tables; the rendering layer creates
  actual visuals

## How to Test

```lua
local Skills = require("scripts.game.Skills")

-- Create and init
local sk = Skills.createSkillState()
Skills.initSkill(sk, 4, 6, 3) -- Swamp, symmetryTier=6, sizeTier=3
assert(sk.type == 4)
assert(sk.chaosT == 5/11)
assert(sk.maxCooldown == 6 * (0.7 + 3 * 0.12)) -- 6 * 1.06 = 6.36

-- Activate
local player = { pos = {x=0, y=5}, targetPos = {x=0, y=5}, prevPos = {x=0, y=5}, radius = 0.8 }
local puck   = { pos = {x=0, y=0}, vel = {x=2, y=-3}, radius = 0.6 }
local spawns = Skills.activateSkill(sk, player, puck, {})
assert(sk.active == true)
assert(sk.activeTimer == 2.0)

-- Update produces paint zones
local config = { tableW = 10, tableL = 20 }
for i = 1, 4 do
    local newFx = Skills.updateSkill(sk, 1/120, player, puck, nil, config)
    if i == 4 then assert(#newFx > 0, "Should spawn a swamp zone on frame 4") end
end

-- Fission
local fList = {}
Skills.spawnFissionPucks(fList, {x=3, y=-5}, 3, math.rad(30), {x=0, y=0}, 0.6)
assert(#fList == 2)

-- Fission update with goal
fList[1].pos.y = -9.5
fList[1].vel.y = -2
local goals = Skills.updateFissionPucks(fList, 0.5, config)
-- May or may not score depending on x position
```

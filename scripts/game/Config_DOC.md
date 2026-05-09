# Config.lua -- Module Documentation

## Purpose

Central constants module for the Air Hockey game port. Exports all tuning values, physics parameters, skill definitions, and default state structures as a single Lua table.

## Original JS Location References

| Lua field          | JS source (index.html) | JS variable          |
|--------------------|------------------------|----------------------|
| `M.tableW`, etc.   | lines 492-506          | `config` object      |
| `M.physics.*`      | lines 508-524          | `physicsConfig`      |
| `M.juiceDefaults`  | lines 530-551          | `juice` object       |
| `M.SKILL_DEFS`     | lines 554-563          | `SKILL_DEFS`         |
| `M.skillDefaults`  | lines 565-576          | `skill` object       |
| `M.GAME_STATE`     | line 490               | `GAME_STATE`         |

## Core Structures

### Table Dimensions
`tableW=10`, `tableL=20` -- the playing field is 10 units wide, 20 units long. Goal openings are `goalWidth=3.6` centered on each end.

### Physics Sub-table (`M.physics`)
All simulation parameters live here: tick rate (120 Hz), drag, restitution, speed caps, collision skin thickness, strike memory decay. These are the authoritative values consumed by `Physics.lua` and `Collision.lua`.

### Skill Definitions (`M.SKILL_DEFS`)
8 skills keyed by their original JS integer IDs (0, 3, 4, 5, 6, 8, 10, 12). Each entry has `name` (Chinese), `icon` (emoji), and `baseCd` (base cooldown in seconds).

### Juice Defaults (`M.juiceDefaults`)
Template for the visual-feedback state table (screen shake, hit flash, curve shot, puck size mutation, screen tilt). Game manager should deep-copy this at round start.

## TODO Items for MAKER AI

- [ ] Verify `dnaScaleFactor` matches the asset pipeline scaling in the Maker project.
- [ ] Add network-specific constants once the multiplayer layer is integrated (tick reconciliation, input buffer size).
- [ ] Consider splitting `M.physics` into a mutable "session config" for difficulty scaling vs. immutable base constants.

## Dependencies

None. This is a leaf module with no `require` calls.

## How to Test

```lua
local Config = require("scripts.game.Config")

-- Spot-check values
assert(Config.tableW == 10)
assert(Config.physics.dt == 1/120)
assert(Config.SKILL_DEFS[0].baseCd == 6)
assert(Config.maxLives == 5)
assert(Config.GAME_STATE.PLAYING == 2)
print("Config.lua: all assertions passed")
```

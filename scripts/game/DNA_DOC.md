# DNA.lua -- Module Documentation

## Purpose

DNA.lua handles deterministic paddle shape generation from a compact DNA descriptor.
It contains the PRNG (pseudo-random number generator), polygon vertex generation,
stat computation, and collision profile building -- everything needed to reconstruct
a paddle's gameplay-relevant data from a `{seed, sides, sizeTier, symmetryTier,
patternTier, hue}` table.

## Original JS Location

| Component               | index.html lines |
|--------------------------|------------------|
| `class PRNG`             | 1174-1182        |
| `class PaddleGenerator`  | 1252-1339        |
| `_getPoints(dna, rng)`   | 1297-1311        |
| `_stats(dna)`            | 1313-1324        |
| `_collisionProfile()`    | 1326-1338        |
| `polygonSignedArea()`    | 1343-1351        |
| `fallbackCirclePoints()` | 1353-1360        |
| `orientation() / segmentsIntersect()` | 1362-1374 |
| `hasSelfIntersection()`  | 1376-1389        |
| `sanitizeCollisionPoints()` | 1391-1413     |
| `buildCollisionProfile()`| 1415-1444        |

## Core Algorithms

### PRNG (Splitmix-style hash)

```
seed += 0x6D2B79F5
t = imul(t ^ (t >>> 15), t | 1)
t ^= t + imul(t ^ (t >>> 7), t | 61)
return ((t ^ (t >>> 14)) >>> 0) / 2^32
```

The Lua port uses `bit32` (or LuaJIT `bit`) for XOR/shift and a manual `imul`
implementation since Lua lacks 32-bit integer multiply.

### Vertex Generation

For polygons (sides = 3..12):
```
for i in 0..sides-1:
    angle = (i/sides)*2*pi + (rng()-0.5) * t * 0.5
    r     = baseRadius * (1 + (rng()-0.5) * t * 1.5) * scaleMap[sizeTier]
    point = (cos(angle)*r, sin(angle)*r)
```
Where `t = (symmetryTier - 1) / 11` controls randomness.

For circles (sides = 0): 12 control points are generated the same way, then
a Catmull-Rom spline is sampled to 72 points.

### Stat Formulas

| Stat             | Formula |
|------------------|---------|
| moveSpeed        | `round(100 - (sizeTier-1)*15)` |
| defenseCoverage  | `round(40 + (sizeTier-1)*15)` |
| control          | `round(20 + (sd-3)/9*40 + (12-symmetryTier)/11*40)` |
| angleThreat      | `round(100 - (sd-3)/9*40 - (12-symmetryTier)/11*40)` |
| selfRisk         | `round(100 - (12-symmetryTier)/11*60 - (sd-3)/9*20)` |

### Collision Profile

1. Raw polygon points are scaled by `dnaScaleFactor = 0.1454` (Y flipped)
2. `sanitizeCollisionPoints`: dedup, cap at 64 verts, validate area/winding
3. Edge segments computed with outward normals: `normal = (edgeY, -edgeX) / len`
4. Sharpness per segment: `clamp((1 - dot(prevNormal, nextNormal)) * 0.65 + chaos * 0.35, 0, 1)`

### Material

```
restitution      = clamp(0.96 + angleThreat/100 * 0.04, 0.94, 1.0)
friction         = clamp(0.018 + (1 - control/100) * 0.018, 0.012, 0.045)
velocityTransfer = clamp(0.85 + moveSpeed/100 * 0.1, 0.58, 0.72)
```

## TODO Items (MAKER)

- [ ] **Mesh generation**: Build UrhoX `CustomGeometry` from polygon points
      (equivalent to `THREE.ExtrudeGeometry` with bevel)
- [ ] **Pattern textures**: Port `createPatternTexture()` to UrhoX `Image` /
      `Texture2D` (5 pattern types: dots, stripes, checkerboard, waves, rings)
- [ ] **Handle geometry**: Port the lathe handle mesh (decorative, not gameplay)
- [ ] **Spline curve**: The Catmull-Rom approximation may diverge slightly from
      `THREE.SplineCurve`; validate with reference seeds

## Dependencies

- `bit32` or LuaJIT `bit` library (for PRNG bitwise operations)
- No UrhoX API dependencies (pure logic module)

## How to Test

```lua
local DNA = require("scripts.game.DNA")

-- Deterministic: same seed + DNA always produces identical output
local dna = { seed = 42, sides = 6, sizeTier = 3, symmetryTier = 1, patternTier = 1, hue = 200 }
local result = DNA.generatePaddle(dna)
assert(#result.collisionProfile.segments > 0)
assert(result.stats.moveSpeed == 100)

-- PRNG determinism
local rng1 = DNA.PRNG.new(12345)
local rng2 = DNA.PRNG.new(12345)
for i = 1, 100 do
    assert(rng1:next() == rng2:next(), "PRNG not deterministic at step " .. i)
end

-- Circle fallback
local dna0 = { seed = 99, sides = 0, sizeTier = 3, symmetryTier = 1, patternTier = 1, hue = 0 }
local res0 = DNA.generatePaddle(dna0)
assert(#res0.points == 72, "Circle should produce 72 spline points")
```

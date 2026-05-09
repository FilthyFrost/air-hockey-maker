# Collision.lua -- Module Documentation

## Purpose

Shape-based puck-vs-paddle collision detection and resolution for Air Hockey. Supports arbitrary convex/concave paddle shapes (player DNA) with edge-normal-driven impulse, plus circle-based fallback for AI paddles.

## Original JS Location References

| Lua function                | JS source (index.html)      | JS function                 |
|-----------------------------|-----------------------------|-----------------------------|
| `M.closestPointOnSegment`   | lines 1960-1966             | `closestPointOnSegment`     |
| `M.pointInPolygon`          | lines 1968-1979             | `pointInPolygon`            |
| `M.findNearestShapeSurface` | lines 2011-2035             | `findNearestShapeSurface`   |
| `M.resolvePuckVsPaddle`     | lines 2037-2225             | `resolvePuckVsPaddleShape`  |

## Core Algorithm Descriptions

### closestPointOnSegment
Projects point P onto line segment AB, returns the nearest point on AB. Uses the parametric form `t = dot(AP, AB) / |AB|^2`, clamped to [0,1].

### pointInPolygon
Standard ray-casting algorithm. Casts a horizontal ray from the test point and counts edge crossings. Odd count = inside.

### findNearestShapeSurface
For each polygon edge (segment), finds the closest point to the puck center in paddle-local space. Computes:
- **distance**: Euclidean distance from puck center to nearest edge point.
- **normal**: Direction from edge point toward puck center. If the puck is outside and the computed normal strongly opposes the pre-built edge normal (dot < -0.35), the edge normal overrides.
- **inside**: Whether the puck center is inside the polygon.
- **edgeIndex** and **sharpness**: Identity and sharpness of the contacted edge.

Returns the edge with the smallest distance.

### resolvePuckVsPaddle (Main Collision Resolver)

**Phase 1 -- Broad phase**:
Circle-circle test using `puck.radius + paddle.radius + velocity-based margin`. Early-out if too far.

**Phase 2 -- Normal selection**:
- **AI / no-shape paddles**: Circle normal only. Circle-based penetration push-out.
- **Player with shape profile**: 100% shape normal (no blending with circle). Shape-based penetration fix using actual surface distance. If the shape normal is nearly perpendicular to the circle normal (dot < 0.01), falls back to circle for safety.

**Phase 3 -- Guard check (shape paddles only)**:
Re-queries `findNearestShapeSurface` after penetration fix. If the puck is still further than `puck.radius + collisionSkin*2` from the shape edge and is outside the polygon, collision is rejected. This prevents false triggers from the circle broad-phase.

**Phase 4 -- Impulse**:
1. Contact velocity = paddle.vel + strikeVel (scaled 0.72 for player, 0.18 for AI).
2. Effective paddle velocity = contactVel * material.velocityTransfer.
3. Relative velocity along normal. If approaching or paddle is pushing, compute impulse:
   - `impulse = max(0, -(1+e) * normalSpeed) + paddlePush * 0.75`
   - Capped at `maxPuckSpeed * 1.05`.
4. Tangent friction strips lateral speed.
5. Shape spin/slice adds lateral velocity based on edge sharpness and paddle spin.
6. Minimum exit speed guarantee (9.0 units/s).

**Phase 5 -- Speed cap**: Final `clampPuckSpeed`.

## Collision Profile Structure

The profile is pre-built from the paddle's DNA mesh (see `buildCollisionProfile` in JS, lines 1415+). Expected structure:

```lua
profile = {
    localPoints  = { {x=..., y=...}, ... },  -- CCW polygon vertices
    boundsRadius = number,                     -- bounding circle radius
    segments     = {
        {
            a         = {x, y},    -- segment start
            b         = {x, y},    -- segment end
            normal    = {x, y},    -- outward edge normal
            index     = integer,   -- edge index
            sharpness = number,    -- corner sharpness value
        },
        ...
    },
    material = {
        restitution      = number,  -- e.g. 0.96
        friction         = number,  -- tangent friction, e.g. 0.018
        velocityTransfer = number,  -- e.g. 0.85
    },
}
```

## TODO Items for MAKER AI

- [ ] Port `buildCollisionProfile` and `sanitizeCollisionPoints` (JS lines 1391-1437) to generate profiles from DNA meshes at runtime.
- [ ] Port `findClosestShapeContact` (JS lines 1981-2009) if needed -- it is a variant of `findNearestShapeSurface` with penetration scoring used elsewhere.
- [ ] The juice triggers (SFX, particles, hitstop, curve shot, ghost pucks, fission) from lines 2147-2225 are NOT in this module. They should be handled by the game manager after checking `resolvePuckVsPaddle`'s return value.
- [ ] Verify `pointInPolygon` handles the edge case where `pj.y - pi.y` is exactly zero. The JS uses `|| 1e-8` to avoid division by zero; the Lua port adds `+ 1e-8` which behaves slightly differently for negative near-zero values. Consider using a guarded division.

## Dependencies

- `Config.lua` (caller passes `Config.physics` as the `config` parameter)
- No UrhoX, THREE, or engine calls.

## How to Test

```lua
local Col = require("scripts.game.Collision")

-- closestPointOnSegment: point projects onto middle of segment
local cx, cy = Col.closestPointOnSegment(1, 1,  0, 0,  2, 0)
assert(math.abs(cx - 1) < 0.001 and math.abs(cy - 0) < 0.001)

-- pointInPolygon: square
local square = {{x=0,y=0},{x=2,y=0},{x=2,y=2},{x=0,y=2}}
assert(Col.pointInPolygon(1, 1, square) == true,  "center should be inside")
assert(Col.pointInPolygon(3, 3, square) == false, "outside should be outside")

-- findNearestShapeSurface with a simple square profile
local profile = {
    localPoints = square,
    segments = {
        { a={x=0,y=0}, b={x=2,y=0}, normal={x=0,y=-1}, index=0, sharpness=0 },
        { a={x=2,y=0}, b={x=2,y=2}, normal={x=1,y=0},  index=1, sharpness=0 },
        { a={x=2,y=2}, b={x=0,y=2}, normal={x=0,y=1},  index=2, sharpness=0 },
        { a={x=0,y=2}, b={x=0,y=0}, normal={x=-1,y=0}, index=3, sharpness=0 },
    },
}
local result = Col.findNearestShapeSurface(1, -0.5, profile)
assert(result ~= nil, "should find nearest surface")
assert(result.edgeIndex == 0, "should be bottom edge")
assert(result.inside == false, "point is outside")

-- resolvePuckVsPaddle: basic circle collision (AI paddle, no profile)
local Config = require("scripts.game.Config")
local puck = {
    pos = {x=0, y=-0.5}, vel = {x=0, y=-10}, prevPos = {x=0,y=0},
    radius = 0.6, restitution = 0.96,
}
local paddle = {
    pos = {x=0, y=-1.5}, vel = {x=0, y=0}, prevPos = {x=0,y=-1.5},
    targetPos = {x=0,y=-1.5}, radius = 0.8,
    response = 30, maxSpeed = 50,
    strikeVel = {x=0, y=0}, inputVel = {x=0, y=0},
}
local hit = Col.resolvePuckVsPaddle(puck, paddle, 1/120, "ai", Config.physics)
assert(hit ~= nil, "should detect collision")
assert(hit.mode == "arcade-circle", "AI should use circle mode")
assert(puck.vel.y > 0, "puck should bounce upward")

print("Collision.lua: all assertions passed")
```

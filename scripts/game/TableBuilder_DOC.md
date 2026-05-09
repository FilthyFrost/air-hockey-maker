# TableBuilder.lua -- Documentation

## Purpose
3D scene construction and per-frame position synchronisation for the
Air Hockey game.  Documents the complete scene hierarchy from the
original Three.js implementation and provides stub functions for the
UrhoX/TapTap Maker port.

Almost all functions are TODO(MAKER) since they require UrhoX scene
graph API calls.

## Dependencies
- `game.Config` -- table dimensions, puck radius, dnaScaleFactor

## Complete Scene Structure

```
Scene (background: #1a1a1a)
  +-- Camera (PerspectiveCamera, FOV=50)
  |     Game view:  pos=(0, 26, 0)  up=(0,0,-1)  lookAt=(0,0,0)
  |     Generator:  pos=(0, 10, 9)  up=(0,1,0)   lookAt=(0,0.5,0)
  +-- AmbientLight (white, intensity=1.0)
  +-- DirectionalLight (white, intensity=1.5, pos=(10,20,10))
  +-- tableGroup
  |     +-- Table surface (white plane, red lines texture, Y=0.02)
  |     +-- Table frame (black rounded rect, extruded, Y=-0.28)
  |     +-- AI paddle (red cylinder, r=0.8, h=0.36 + knob)
  |     +-- Puck (dark cylinder r=0.6, h=0.18 + rim + highlight)
  |     +-- 3x Contact shadows (radial gradient planes, Y=0.035)
  |     +-- playerContainer -> DNA paddle mesh
  |     +-- Particle pool (40 spheres, r=0.06, initially hidden)
  |     +-- Trail dots (12 spheres, r=0.12, yellow, initially hidden)
  |     +-- Ray trail dots (18 spheres, r=0.08, cyan, initially hidden)
  |     +-- Ghost pucks (4 cylinders, blue, initially hidden)
  |     +-- Field effect zones (dynamic, max 40)
  |     +-- Fission pucks (dynamic, max 4)
  |     +-- Ice blocks (dynamic, translucent blue boxes)
  |     +-- Ray beam group (sphere head + glow)
  +-- previewGroup (for DNA generator, initially hidden)
```

## Table Surface Texture
White background with red markings:
- Two goal rectangles at top/bottom (3 sides of rect, open at edge)
- Dashed center line
- Center circle (r=160px at 1024x2048 canvas)
- Center dot (r=28px)

## Materials
| Object | Color | Roughness | Metalness |
|--------|-------|-----------|-----------|
| Table surface | White + red texture | 0.25 | 0.0 |
| Table frame | #111111 | 0.7 | 0.1 |
| AI paddle | #ff3048 (red) | 0.45 | 0.1 |
| Puck body | #2b3037 (dark) | 0.42 | 0.04 |
| Puck rim | #0f1115 | 0.5 | 0.02 |
| Puck highlight | #6b7280, 50% opacity | 0.36 | 0.0 |
| Field: swamp | #3d2b1f, 35% opacity | - | - |
| Field: ice | #88ccff, 30% opacity | - | - |
| Field: vortex | #9944ff, 30% opacity | - | - |
| Field: trap | #ffaa00, 40% opacity | - | - |
| Field: ray | #44ddff, 90% opacity | - | - |
| Ice block | #88ccff, 45% opacity | 0.1 | 0.1 |
| Ghost puck | #8888ff, 50% opacity | - | - |
| Fission puck | #ff6644, 60% opacity | - | - |

## API

### M.createScene() -> table
Builds the complete 3D scene.  Returns a scene-state table with
references to all mesh/node objects.  All UrhoX construction is
TODO(MAKER).

### M.syncPositions(sceneState, physics, juice)
Updates all mesh positions from physics state each render frame:
1. AI paddle, player paddle, puck positions
2. Contact shadow positions
3. Puck rotation (spin based on velocity)
4. Camera shake + zoom (from juice state)
5. Puck scale mutation
6. Hit scale pulses
7. Puck speed trail
8. Ray beam visual
9. Ice block visuals
10. Ghost puck visuals
11. Particle system

### M.switchCamera(sceneState, isGenerator)
Switches between game view (top-down at Y=26) and generator preview
(angled at Y=10, Z=9).

### M.spawnHitParticles(sceneState, pos2d, normal2d, intensity)
Spawns hit effect particles from the pre-allocated pool:
- count = 6 + intensity * 8
- Spread angle = +/- 0.4 * PI from normal
- Speed = 4..16
- Life = 0.2..0.35 seconds
- Gravity: -18 units/s^2

### M.clearFieldEffects(sceneState)
Removes all active field effect zone meshes.

### M.clearFissionPucks(sceneState)
Removes all fission puck meshes.

### M.resetVisuals(sceneState)
Full visual reset for new round: clears trails, field effects, fission
pucks, ice blocks, ray beam, ghost pucks, particle pool.

## Contact Shadow Specification
Each shadow is a PlaneGeometry with a radial gradient texture:
- Center: rgba(0,0,0,opacity) where opacity = 0.16..0.20
- At 58% radius: opacity * 0.45
- At edge: fully transparent
- Sizes: puck shadow 1.29 x 0.99, paddle shadow 2.0 x 1.6

## Puck Trail Specification
- 12 dots, spheres r=0.12
- Color: #ffcc44 (yellow)
- Only shown when puck speed > 6
- Opacity decreases with trail index
- Scale decreases with trail index (1.0 -> 0.4)
- Y position: 0.1

## MAKER Implementation Notes
- Use Scene:CreateChild() for node hierarchy
- Use StaticModel component for mesh rendering
- Use Material:SetShaderParameter() for material properties
- Use CustomGeometry for DNA paddle shapes
- Use Billboard or custom particles for hit effects
- Contact shadows can use decals or transparent planes
- Field effect zones use CircleGeometry equivalent (flat discs)

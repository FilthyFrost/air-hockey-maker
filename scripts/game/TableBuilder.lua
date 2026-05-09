------------------------------------------------------------------------
-- TableBuilder.lua  --  3D scene construction and position sync
-- Documents the complete scene structure and provides the syncPositions
-- function.  Most UrhoX-specific code is TODO(MAKER).
--
-- Ported from index.html: scene setup, createTable(), createPuckMesh(),
-- createDefaultPaddleMesh(), renderScene() position sync, visual
-- effects rendering (particles, trails, ghosts, ice blocks, ray beam,
-- field effects).
------------------------------------------------------------------------
local M = {}

local Config = require("game.Config")

------------------------------------------------------------------------
-- SCENE STRUCTURE REFERENCE
------------------------------------------------------------------------
-- The original Three.js scene has this hierarchy.  The MAKER port
-- should replicate an equivalent structure in UrhoX.
--
-- Scene (background: #1a1a1a)
--   +-- Camera (PerspectiveCamera, FOV=50, aspect=9/16)
--   |     position: (0, 26, 0)   up: (0, 0, -1)   lookAt: (0, 0, 0)
--   +-- AmbientLight (white, intensity=1.0)
--   +-- DirectionalLight (white, intensity=1.5, pos=(10,20,10))
--   +-- tableGroup (Group)
--   |     +-- Table surface (ShapeGeometry, white with red lines texture)
--   |     |     rotation.x = -PI/2, position.y = 0.02
--   |     +-- Table frame (ExtrudeGeometry, black rounded rect with hole)
--   |     |     rotation.x = -PI/2, position.y = -0.28
--   |     +-- AI paddle mesh (default cylinder, red material)
--   |     |     base: CylinderGeo(r=0.8, h=0.36), position.y=0.18
--   |     |     knob: CylinderGeo(r=0.36/0.48, h=0.42), position.y=0.58
--   |     +-- Puck mesh (Group)
--   |     |     body: CylinderGeo(r=0.6, h=0.18), dark, position.y=0.11
--   |     |     rim: TorusGeo(r=0.492, tube=0.045), position.y=0.205
--   |     |     highlight: CylinderGeo(r=0.204, h=0.025), position.y=0.225
--   |     +-- Puck contact shadow (PlaneGeo, radial gradient texture)
--   |     +-- AI contact shadow
--   |     +-- Player contact shadow
--   |     +-- playerContainer (Group)
--   |     |     +-- DNA paddle mesh (ExtrudeGeometry + LatheGeometry)
--   |     |         TODO(MAKER): CustomGeometry from DNA generator
--   |     +-- debugGroup (Group, visible only in debug mode)
--   |     +-- Particle pool (40 small spheres, initially hidden)
--   |     +-- Trail dots (12 small spheres, initially hidden)
--   |     +-- Ray trail dots (18 small spheres, initially hidden)
--   |     +-- Ghost puck meshes (4 cylinders, initially hidden)
--   |     +-- Field effect zone meshes (spawned dynamically, max 40)
--   |     +-- Fission puck meshes (spawned dynamically, max 4)
--   |     +-- Ice block meshes (spawned on freeze, BoxGeo)
--   |     +-- Ray beam group (sphere head + glow sphere)
--   +-- previewGroup (Group, visible only in GENERATOR state)
--        +-- Preview DNA paddle mesh (scale=0.4)
--
-- CAMERA MODES:
--   Game view:  pos=(0, 26, 0), up=(0,0,-1), lookAt=(0,0,0)  -- top-down
--   Generator:  pos=(0, 10, 9), up=(0,1,0),  lookAt=(0,0.5,0) -- angled
------------------------------------------------------------------------

------------------------------------------------------------------------
-- createScene()
-- Builds the complete 3D scene.  Returns a scene-state table with
-- references to all meshes/nodes needed for position sync.
------------------------------------------------------------------------
---@return table sceneState  {camera, tableGroup, aiMesh, puckMesh, ...}
function M.createScene()
    -- TODO(MAKER): Build the complete UrhoX scene structure documented
    -- above.  Use Scene:CreateChild(), StaticModel, CustomGeometry,
    -- Light, Camera components.

    local sceneState = {
        -- UrhoX scene node
        scene       = nil,   -- TODO(MAKER): scene = Scene()

        -- Camera
        camera      = nil,   -- TODO(MAKER): camera node at Y=26 looking down
        cameraBaseY = 26,

        -- Table group (parent of all gameplay objects)
        tableGroup  = nil,   -- TODO(MAKER): scene:CreateChild("TableGroup")

        -- Object meshes
        aiMesh        = nil, -- TODO(MAKER): red cylinder paddle
        puckMesh      = nil, -- TODO(MAKER): dark puck with rim
        playerContainer = nil, -- TODO(MAKER): group for DNA paddle

        -- Contact shadows
        puckShadow    = nil, -- TODO(MAKER): radial gradient plane
        aiShadow      = nil,
        playerShadow  = nil,

        -- Visual effects (initially nil/empty, created on demand)
        particlePool    = {}, -- TODO(MAKER): pool of 40 small spheres
        trailDots       = {}, -- TODO(MAKER): 12 trail spheres
        rayTrailDots    = {}, -- TODO(MAKER): 18 ray trail spheres
        ghostPucks      = {}, -- TODO(MAKER): 4 ghost puck cylinders
        fieldEffects    = {}, -- dynamically spawned zone meshes
        fissionPucks    = {}, -- dynamically spawned fission puck meshes
        iceBlockAI      = nil,
        iceBlockPuck    = nil,
        rayBeamGroup    = nil,

        -- Preview group (for DNA generator screen)
        previewGroup    = nil, -- TODO(MAKER): separate group, initially hidden
        previewInstance = nil,

        -- Debug
        debugGroup      = nil, -- TODO(MAKER): wireframe overlay group

        -- Trail history (position records for puck trail rendering)
        trailHistory    = {},
        rayTrailHistory = {},
    }

    return sceneState
end

------------------------------------------------------------------------
-- syncPositions(sceneState, physics, juice)
-- Updates all mesh positions from physics state.  Call once per
-- render frame.
------------------------------------------------------------------------
---@param sceneState table  from createScene()
---@param physics    table  {puck, player, ai} physics state
---@param juice      table  juice-state from Juice.lua
function M.syncPositions(sceneState, physics, juice)
    local pk = physics.puck
    local p  = physics.player
    local a  = physics.ai

    -- TODO(MAKER): Replace all position updates below with UrhoX
    -- node:SetPosition(Vector3(...)) calls.

    -- AI paddle position
    -- aiMesh.position.set(a.pos.x, 0, a.pos.y)
    if sceneState.aiMesh then
        -- TODO(MAKER): sceneState.aiMesh:SetPosition(Vector3(a.pos.x, 0, a.pos.y))
    end

    -- Player paddle position
    -- playerContainer.position.set(p.pos.x, 0, p.pos.y)
    if sceneState.playerContainer then
        -- TODO(MAKER): sceneState.playerContainer:SetPosition(Vector3(p.pos.x, 0, p.pos.y))
    end

    -- Puck position
    -- puckMesh.position.set(pk.pos.x, 0, pk.pos.y)
    if sceneState.puckMesh then
        -- TODO(MAKER): sceneState.puckMesh:SetPosition(Vector3(pk.pos.x, 0, pk.pos.y))
    end

    -- Contact shadows
    if sceneState.puckShadow then
        -- TODO(MAKER): sceneState.puckShadow:SetPosition(Vector3(pk.pos.x, 0.035, pk.pos.y))
    end
    if sceneState.aiShadow then
        -- TODO(MAKER): sceneState.aiShadow:SetPosition(Vector3(a.pos.x, 0.035, a.pos.y))
    end
    if sceneState.playerShadow then
        -- TODO(MAKER): sceneState.playerShadow:SetPosition(Vector3(p.pos.x, 0.035, p.pos.y))
    end

    -- Puck rotation (spin based on velocity)
    -- puckMesh.rotation.y += pk.vel.length() * 0.08
    -- TODO(MAKER): puckMesh:Rotate(Quaternion(puckSpeed * 0.08 * RAD2DEG, Vector3.UP))

    -- Camera shake + zoom
    M._applyCameraJuice(sceneState, juice)

    -- Puck scale mutation
    M._applyPuckScale(sceneState, juice)

    -- Hit scale pulses
    M._applyHitScales(sceneState, juice)

    -- Puck trail
    M._updateTrail(sceneState, physics, juice)

    -- Ray beam visual
    M._updateRayBeam(sceneState)

    -- Ice block visuals
    M._updateIceBlocks(sceneState, physics)

    -- Ghost puck visuals
    M._updateGhostPucks(sceneState)

    -- Particle system
    M._updateParticles(sceneState)
end

------------------------------------------------------------------------
-- Internal: camera juice (shake + zoom)
------------------------------------------------------------------------
function M._applyCameraJuice(sceneState, juice)
    -- TODO(MAKER): Apply screen shake and camera zoom
    -- if juice.shakeIntensity > 0.005 then
    --     local sx = (math.random() - 0.5) * 2 * juice.shakeIntensity
    --     local sz = (math.random() - 0.5) * 2 * juice.shakeIntensity
    --     camera:SetPosition(Vector3(sx, cameraBaseY - juice.cameraZoomOffset, sz))
    -- else
    --     camera:SetPosition(Vector3(0, cameraBaseY - juice.cameraZoomOffset, 0))
    -- end
    _ = sceneState
    _ = juice
end

------------------------------------------------------------------------
-- Internal: puck scale mutation
------------------------------------------------------------------------
function M._applyPuckScale(sceneState, juice)
    -- TODO(MAKER): Apply puck visual scale
    -- local ms = juice.puckSizeMut
    -- puckMesh:SetScale(Vector3(ms, 1, ms))
    _ = sceneState
    _ = juice
end

------------------------------------------------------------------------
-- Internal: hit scale pulses
------------------------------------------------------------------------
function M._applyHitScales(sceneState, juice)
    -- TODO(MAKER): Apply hit scale pulse to puck and player paddle
    -- puckMesh scale: juice.hitScalePuck * juice.puckSizeMut
    -- playerContainer child scale: juice.hitScalePlayer * dnaScaleFactor
    _ = sceneState
    _ = juice
end

------------------------------------------------------------------------
-- Internal: puck speed trail
------------------------------------------------------------------------
function M._updateTrail(sceneState, physics, juice)
    -- TODO(MAKER): Update trail dot positions and opacity
    -- When puck speed > 6, unshift position to trailHistory
    -- Update each trail dot mesh position and fade
    _ = sceneState
    _ = physics
    _ = juice
end

------------------------------------------------------------------------
-- Internal: freeze ray beam visual
------------------------------------------------------------------------
function M._updateRayBeam(sceneState)
    -- TODO(MAKER): If skill.state.ray is active, update ray beam
    -- head position and trail dots
    _ = sceneState
end

------------------------------------------------------------------------
-- Internal: ice block freeze visuals
------------------------------------------------------------------------
function M._updateIceBlocks(sceneState, physics)
    -- TODO(MAKER): Show/hide/position ice block meshes based on
    -- skill.aiFrozenTimer and skill.puckFrozenTimer
    _ = sceneState
    _ = physics
end

------------------------------------------------------------------------
-- Internal: ghost puck visuals
------------------------------------------------------------------------
function M._updateGhostPucks(sceneState)
    -- TODO(MAKER): Update ghost puck positions, rotation, fade
    _ = sceneState
end

------------------------------------------------------------------------
-- Internal: particle system
------------------------------------------------------------------------
function M._updateParticles(sceneState)
    -- TODO(MAKER): Update particle pool positions, gravity, fade
    _ = sceneState
end

------------------------------------------------------------------------
-- switchCamera(sceneState, isGenerator)
-- Switches between game view and generator preview camera.
------------------------------------------------------------------------
---@param sceneState  table    from createScene()
---@param isGenerator boolean  true = generator/preview camera
function M.switchCamera(sceneState, isGenerator)
    if isGenerator then
        -- Camera: pos=(0, 10, 9), up=(0,1,0), lookAt=(0, 0.5, 0)
        -- TODO(MAKER): camera:SetPosition(Vector3(0, 10, 9))
        --              camera:LookAt(Vector3(0, 0.5, 0))
        -- tableGroup visible = false
        -- previewGroup visible = true
    else
        -- Camera: pos=(0, 26, 0), up=(0,0,-1), lookAt=(0, 0, 0)
        -- TODO(MAKER): camera:SetPosition(Vector3(0, 26, 0))
        --              camera:LookAt(Vector3(0, 0, 0))
        -- tableGroup visible = true
        -- previewGroup visible = false
    end
    _ = sceneState
    _ = isGenerator
end

------------------------------------------------------------------------
-- spawnHitParticles(sceneState, pos2d, normal2d, intensity)
-- Spawns hit effect particles from the particle pool.
------------------------------------------------------------------------
---@param sceneState table
---@param pos2d      table  {x, y} collision position
---@param normal2d   table  {x, y} collision normal
---@param intensity  number 0..1
function M.spawnHitParticles(sceneState, pos2d, normal2d, intensity)
    -- TODO(MAKER): Find unused particles in pool, set position/velocity
    -- count = floor(6 + intensity * 8)
    -- angle = atan2(normal.y, normal.x) + random spread
    -- speed = 4 + random * 12 * intensity
    -- vel = (cos(angle)*speed, 2+random*4, sin(angle)*speed)
    -- life = 0.2 + random * 0.15
    _ = sceneState
    _ = pos2d
    _ = normal2d
    _ = intensity
end

------------------------------------------------------------------------
-- clearFieldEffects(sceneState)
-- Removes all active field effect zone meshes.
------------------------------------------------------------------------
function M.clearFieldEffects(sceneState)
    -- TODO(MAKER): Remove all field effect meshes from tableGroup
    if sceneState.fieldEffects then
        for i = #sceneState.fieldEffects, 1, -1 do
            -- Remove mesh from scene
            sceneState.fieldEffects[i] = nil
        end
        sceneState.fieldEffects = {}
    end
end

------------------------------------------------------------------------
-- clearFissionPucks(sceneState)
-- Removes all fission puck meshes.
------------------------------------------------------------------------
function M.clearFissionPucks(sceneState)
    -- TODO(MAKER): Remove all fission puck meshes from tableGroup
    if sceneState.fissionPucks then
        sceneState.fissionPucks = {}
    end
end

------------------------------------------------------------------------
-- resetVisuals(sceneState)
-- Resets all visual state for a new round.
------------------------------------------------------------------------
function M.resetVisuals(sceneState)
    sceneState.trailHistory = {}
    sceneState.rayTrailHistory = {}
    M.clearFieldEffects(sceneState)
    M.clearFissionPucks(sceneState)
    -- TODO(MAKER): hide ice blocks, ray beam, ghost pucks, reset
    -- particle pool, trail dots
end

return M

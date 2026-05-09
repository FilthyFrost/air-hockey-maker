------------------------------------------------------------------------
-- Config.lua  --  Game constants for Air Hockey (UrhoX / TapTap Maker)
-- Ported from index.html lines 490-600 (config, physicsConfig, juice,
-- SKILL_DEFS, skill defaults).
------------------------------------------------------------------------
local M = {}

------------------------------------------------------------------------
-- Game states
------------------------------------------------------------------------
M.GAME_STATE = {
    MENU       = 0,
    GENERATOR  = 1,
    PLAYING    = 2,
    SCORED     = 3,
    GAME_OVER  = 4,
}

M.STATE_LABELS = { [0]="MENU", "GENERATOR", "PLAYING", "SCORED", "GAME_OVER" }

------------------------------------------------------------------------
-- Table / visual dimensions
------------------------------------------------------------------------
M.tableW              = 10
M.tableL              = 20
M.innerRadius         = 2.0
M.railWidth           = 1.0
M.goalWidth           = 3.6
M.defaultPaddleRadius = 0.8

------------------------------------------------------------------------
-- Physics parameters  (from physicsConfig, lines 508-524)
------------------------------------------------------------------------
M.physics = {
    physicsHz            = 120,
    dt                   = 1 / 120,
    puckRadius           = 0.6,
    puckMass             = 1.0,
    linearDrag           = 0.012,
    surfaceMicroFriction = 0.0,
    wallRestitution      = 0.93,
    paddleRestitutionBase= 0.96,
    tangentFriction      = 0.018,
    paddleVelocityTransfer = 0.85,
    maxPuckSpeed         = 38.0,
    maxStrikeSpeed       = 48.0,
    strikeVelocityScale  = 1.65,
    sleepSpeed           = 0.008,
    collisionSkin        = 0.02,
    strikeMemoryDecay    = 8.5,
}

-- Legacy aliases kept for convenience (mirror JS `config.*`)
M.puckRadius   = M.physics.puckRadius
M.puckMass     = M.physics.puckMass
M.puckMaxSpeed = M.physics.maxPuckSpeed
M.friction     = 0.996          -- visual-layer legacy value
M.wallRestitution = M.physics.wallRestitution

------------------------------------------------------------------------
-- DNA scale factors
------------------------------------------------------------------------
M.dnaScaleFactor = 0.1454

------------------------------------------------------------------------
-- Juice state defaults  (lines 530-551)
------------------------------------------------------------------------
M.juiceDefaults = {
    shakeIntensity    = 0,
    shakeDecay        = 0.88,
    hitFreezeFrames   = 0,
    hitFlashPlayer    = 0,
    hitFlashPuck      = 0,
    hitScalePlayer    = 1.0,
    hitScalePuck      = 1.0,
    goalFlash         = 0,
    cameraBaseY       = 26,
    cameraZoomOffset  = 0,
    -- Curve shot
    puckCurve         = 0,
    puckCurveDir      = 0,
    puckCurveDecay    = 0.97,
    -- Puck size mutation
    puckSizeMut       = 1.0,
    puckSizeMutTarget = 1.0,
    -- Screen tilt
    screenTilt        = 0,
}

------------------------------------------------------------------------
-- Skill definitions  (lines 554-563)
-- Keys match original JS: 0, 3, 4, 5, 6, 8, 10, 12
------------------------------------------------------------------------
M.SKILL_DEFS = {
    [0]  = { name = "旋涡场",     icon = "\u{1F300}",         baseCd = 6 },
    [3]  = { name = "急冻射线",   icon = "\u{2744}\u{FE0F}",  baseCd = 5 },
    [4]  = { name = "沼泽",       icon = "\u{1F7E4}",         baseCd = 6 },
    [5]  = { name = "裂变",       icon = "\u{1F4A5}",         baseCd = 7 },
    [6]  = { name = "蜂巢陷阱",   icon = "\u{2B21}",          baseCd = 6 },
    [8]  = { name = "时停",       icon = "\u{23F8}\u{FE0F}",  baseCd = 8 },
    [10] = { name = "冰道",       icon = "\u{1F9CA}",         baseCd = 5 },
    [12] = { name = "镜像突袭",   icon = "\u{1FA9E}",         baseCd = 7 },
}

------------------------------------------------------------------------
-- Skill runtime defaults  (lines 565-576)
------------------------------------------------------------------------
M.skillDefaults = {
    type           = nil,
    def            = nil,
    cooldown       = 0,
    maxCooldown    = 5,
    active         = false,
    activeTimer    = 0,
    stunTimer      = 0,
    chaosT         = 0,
    state          = {},
    aiFrozenTimer  = 0,
    puckFrozenTimer= 0,
}

------------------------------------------------------------------------
-- Network parameters (for future multiplayer sync)
------------------------------------------------------------------------
M.broadcastHz   = 20
M.pauseDuration = 1
M.maxLives      = 5

return M

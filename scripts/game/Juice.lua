------------------------------------------------------------------------
-- Juice.lua  --  Visual feedback state (pure data, no rendering)
-- Ported from index.html juice state, collision juice triggers,
-- goal juice, and per-frame decay logic.
-- Actual rendering of these effects is TODO(MAKER) in TableBuilder.lua.
------------------------------------------------------------------------
local M = {}

local Config = require("game.Config")

------------------------------------------------------------------------
-- Helper: clamp
------------------------------------------------------------------------
local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

------------------------------------------------------------------------
-- createJuiceState()  ->  fresh juice-state table
------------------------------------------------------------------------
---@return table juice  mutable juice-state record
function M.createJuiceState()
    return {
        -- Screen shake
        shakeIntensity    = 0,
        shakeDecay        = 0.88,

        -- Hitstop (freeze frames)
        hitFreezeFrames   = 0,

        -- Hit flash (emissive pulse)
        hitFlashPlayer    = 0,
        hitFlashPuck      = 0,

        -- Hit scale pulse
        hitScalePlayer    = 1.0,
        hitScalePuck      = 1.0,

        -- Goal flash overlay
        goalFlash         = 0,

        -- Camera zoom offset
        cameraZoomOffset  = 0,

        -- Curve shot (banana ball)
        puckCurve         = 0,
        puckCurveDir      = 0,
        puckCurveDecay    = 0.97,

        -- Puck size mutation
        puckSizeMut       = 1.0,
        puckSizeMutTarget = 1.0,

        -- Screen tilt
        screenTilt        = 0,

        -- Sound events queued this frame (consumed by SoundEngine)
        _soundQueue       = {},
    }
end

------------------------------------------------------------------------
-- triggerCollisionJuice(juice, impulse, intensity, sides, symTier,
--                       label, isSlowMo, skillState)
-- Called when puck collides with a paddle.
-- Sets shake, flash, scale, curve, size mutation, screen tilt based on
-- the collision parameters.
------------------------------------------------------------------------
---@param juice      table   juice-state
---@param impulse    number  collision impulse magnitude
---@param intensity  number  0..1 normalised collision strength
---@param sides      number  paddle polygon sides (0=circle, 3=tri, etc.)
---@param symTier    number  symmetry tier 1..12
---@param label      string  "player" | "ai"
---@param isSlowMo   boolean true if slow-mo skill is active
---@param skillState table   skill runtime state (for stored hits, etc.)
---@param selfRisk   number  activeStats.selfRisk 0..100 (optional)
function M.triggerCollisionJuice(juice, impulse, intensity, sides, symTier, label, isSlowMo, skillState, selfRisk)
    if impulse <= 0.5 then return end

    -- Screen shake
    juice.shakeIntensity = math.max(juice.shakeIntensity, 0.06 + intensity * 0.22)

    -- Flash
    juice.hitFlashPuck = 1.0
    if label == "player" then
        juice.hitFlashPlayer = 1.0
    end

    -- Scale pulse
    juice.hitScalePlayer = 1.0 + intensity * 0.18
    juice.hitScalePuck   = 1.0 + intensity * 0.15

    -- Hitstop on strong hits (skip during slow-mo)
    if impulse > 14 and not isSlowMo then
        juice.hitFreezeFrames = math.max(
            juice.hitFreezeFrames,
            math.floor(2 + intensity * 2 + 0.5)
        )
    end

    -- Curve shot (banana ball) -- high symmetryTier = more curve
    if label == "player" and symTier > 3 then
        local curveStrength = (symTier - 3) / 9   -- 0..1
        local lateralDir = (math.random() > 0.5) and 1 or -1
        juice.puckCurve    = curveStrength * intensity * 14
        juice.puckCurveDir = lateralDir
    end

    -- Screen tilt (high selfRisk)
    if label == "player" and selfRisk and selfRisk > 50 then
        local riskFactor = (selfRisk - 50) / 50
        juice.screenTilt = (math.random() - 0.5) * riskFactor * intensity * 6
    end

    -- Slow-mo momentum accumulation visual feedback
    if label == "player" and isSlowMo and skillState and skillState.storedHits then
        juice.hitFlashPuck = math.min(1, skillState.storedHits * 0.3)
    end

    -- Ghost pucks (triangle)
    if label == "player" and sides == 3 and intensity > 0.2 then
        table.insert(juice._soundQueue, {type = "ghost_pucks", intensity = intensity})
    end

    -- Queue sound event
    juice._soundQueue[#juice._soundQueue + 1] = {
        type      = "paddleHit",
        intensity = intensity,
        sides     = sides,
        symTier   = symTier,
    }
end

------------------------------------------------------------------------
-- triggerPuckSizeMutation(juice, sizeTier)
-- Called after player-puck collision to set puck size mutation target.
------------------------------------------------------------------------
---@param juice    table  juice-state
---@param sizeTier number DNA size tier 1..5
function M.triggerPuckSizeMutation(juice, sizeTier)
    if sizeTier >= 4 then
        juice.puckSizeMutTarget = 1.3 + (sizeTier - 3) * 0.35
    elseif sizeTier <= 2 then
        juice.puckSizeMutTarget = 0.75 - (3 - sizeTier) * 0.15
    else
        juice.puckSizeMutTarget = 1.0
    end
end

------------------------------------------------------------------------
-- triggerGoalJuice(juice, isPlayerGoal)
-- Sets strong shake, goal flash, camera zoom.
------------------------------------------------------------------------
---@param juice         table   juice-state
---@param isPlayerGoal  boolean true if the player scored
function M.triggerGoalJuice(juice, isPlayerGoal)
    juice.shakeIntensity   = 0.5
    juice.goalFlash        = 1.0
    juice.cameraZoomOffset = 2.5
    juice.puckCurve        = 0
    juice.puckSizeMutTarget = 1.0

    juice._soundQueue[#juice._soundQueue + 1] = {
        type         = "goal",
        isPlayerGoal = isPlayerGoal,
    }
end

------------------------------------------------------------------------
-- triggerWallJuice(juice, wallSpeed)
-- Called on wall bounce.
------------------------------------------------------------------------
---@param juice     table  juice-state
---@param wallSpeed number absolute speed of impact
function M.triggerWallJuice(juice, wallSpeed)
    local intensity = clamp(wallSpeed / 20, 0, 1)
    juice._soundQueue[#juice._soundQueue + 1] = {
        type      = "wallHit",
        intensity = intensity,
    }
end

------------------------------------------------------------------------
-- updateJuice(juice, dt)
-- Decays all juice values per frame.  Call once per render frame.
------------------------------------------------------------------------
---@param juice table  juice-state
---@param dt    number frame delta time (seconds)
function M.updateJuice(juice, dt)
    -- Shake decay
    if juice.shakeIntensity > 0.005 then
        juice.shakeIntensity = juice.shakeIntensity * juice.shakeDecay
    else
        juice.shakeIntensity = 0
    end

    -- Camera zoom decay
    if juice.cameraZoomOffset > 0.05 then
        juice.cameraZoomOffset = juice.cameraZoomOffset * 0.88
    else
        juice.cameraZoomOffset = 0
    end

    -- Goal flash decay
    if juice.goalFlash > 0.01 then
        juice.goalFlash = juice.goalFlash * 0.88
    else
        juice.goalFlash = 0
    end

    -- Hit flash (puck) decay
    if juice.hitFlashPuck > 0.01 then
        juice.hitFlashPuck = juice.hitFlashPuck * 0.82
    else
        juice.hitFlashPuck = 0
    end

    -- Hit flash (player) decay
    if juice.hitFlashPlayer > 0.01 then
        juice.hitFlashPlayer = juice.hitFlashPlayer * 0.82
    else
        juice.hitFlashPlayer = 0
    end

    -- Hit scale (puck) decay
    if juice.hitScalePuck > 1.001 then
        juice.hitScalePuck = juice.hitScalePuck + (1.0 - juice.hitScalePuck) * 0.18
    else
        juice.hitScalePuck = 1.0
    end

    -- Hit scale (player) decay
    if juice.hitScalePlayer > 1.001 then
        juice.hitScalePlayer = juice.hitScalePlayer + (1.0 - juice.hitScalePlayer) * 0.18
    else
        juice.hitScalePlayer = 1.0
    end

    -- Curve shot decay
    if math.abs(juice.puckCurve) > 0.1 then
        juice.puckCurve = juice.puckCurve * juice.puckCurveDecay
    else
        juice.puckCurve = 0
    end

    -- Puck size mutation interpolation
    if math.abs(juice.puckSizeMut - juice.puckSizeMutTarget) > 0.01 then
        juice.puckSizeMut = juice.puckSizeMut + (juice.puckSizeMutTarget - juice.puckSizeMut) * 0.06
    else
        juice.puckSizeMut = juice.puckSizeMutTarget
    end
    -- Slowly decay size mutation target back to normal
    if juice.puckSizeMutTarget ~= 1.0 then
        juice.puckSizeMutTarget = juice.puckSizeMutTarget + (1.0 - juice.puckSizeMutTarget) * 0.008
    end

    -- Screen tilt decay
    if math.abs(juice.screenTilt) > 0.05 then
        juice.screenTilt = juice.screenTilt * 0.9
    else
        juice.screenTilt = 0
    end
end

------------------------------------------------------------------------
-- getSoundTriggers(juice)  ->  list of sound events
-- Returns the queued sound events and clears the queue.
------------------------------------------------------------------------
---@param juice table  juice-state
---@return table events  list of {type, ...} sound event tables
function M.getSoundTriggers(juice)
    local events = juice._soundQueue
    juice._soundQueue = {}
    return events
end

------------------------------------------------------------------------
-- resetJuice(juice)
-- Resets all juice values to defaults (e.g., on round reset).
------------------------------------------------------------------------
---@param juice table  juice-state
function M.resetJuice(juice)
    juice.shakeIntensity    = 0
    juice.hitFreezeFrames   = 0
    juice.hitFlashPlayer    = 0
    juice.hitFlashPuck      = 0
    juice.hitScalePlayer    = 1.0
    juice.hitScalePuck      = 1.0
    juice.goalFlash         = 0
    juice.cameraZoomOffset  = 0
    juice.puckCurve         = 0
    juice.puckCurveDir      = 0
    juice.puckSizeMut       = 1.0
    juice.puckSizeMutTarget = 1.0
    juice.screenTilt        = 0
    juice._soundQueue       = {}
end

return M

------------------------------------------------------------------------
-- Physics.lua  --  Pure-math puck / paddle physics for Air Hockey
-- Ported from index.html:
--   limitVelocity        (line 1940)
--   clampPuckSpeed       (line 1945)
--   movePaddleToTarget   (lines 1949-1958)
--   puck integration     (lines 2359-2381, inside updatePhysicsStep)
--   containPuckOrScore   (lines 2227-2284)
--
-- NO dependency on UrhoX / THREE -- pure Lua math only.
-- All vectors are plain tables: {x=0, y=0}
-- Paddle:  {pos, vel, prevPos, targetPos, radius, response, maxSpeed,
--           inputVel, strikeVel}
-- Puck:    {pos, vel, prevPos, radius, restitution}
------------------------------------------------------------------------
local M = {}

local sqrt = math.sqrt
local abs  = math.abs
local exp  = math.exp
local max  = math.max
local min  = math.min

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

--- Vector length squared
local function lenSq(x, y)
    return x * x + y * y
end

--- Vector length
local function len(x, y)
    return sqrt(x * x + y * y)
end

------------------------------------------------------------------------
-- M.limitVelocity(vx, vy, maxSpeed) -> vx, vy
-- Clamp a velocity vector to maxSpeed while preserving direction.
-- JS ref: limitVelocity (line 1940)
------------------------------------------------------------------------
function M.limitVelocity(vx, vy, maxSpeed)
    local l = len(vx, vy)
    if l > maxSpeed then
        local s = maxSpeed / l
        return vx * s, vy * s
    end
    return vx, vy
end

------------------------------------------------------------------------
-- M.clampPuckSpeed(puck, maxSpeed)
-- Cap puck velocity in-place.
-- JS ref: clampPuckSpeed (line 1945)
------------------------------------------------------------------------
function M.clampPuckSpeed(puck, maxSpeed)
    local vx, vy = M.limitVelocity(puck.vel.x, puck.vel.y, maxSpeed)
    puck.vel.x = vx
    puck.vel.y = vy
end

------------------------------------------------------------------------
-- M.movePaddleToTarget(paddle, dt)
-- Exponential spring tracking: paddle smoothly chases its targetPos.
-- Mutates paddle.pos, paddle.vel, paddle.prevPos in-place.
-- JS ref: movePaddleToTarget (lines 1949-1958)
------------------------------------------------------------------------
function M.movePaddleToTarget(paddle, dt)
    -- Save previous position
    paddle.prevPos.x = paddle.pos.x
    paddle.prevPos.y = paddle.pos.y

    -- Desired displacement
    local dx = paddle.targetPos.x - paddle.pos.x
    local dy = paddle.targetPos.y - paddle.pos.y

    -- Exponential response factor
    local response = 1 - exp(-paddle.response * dt)
    local stepX = dx * response
    local stepY = dy * response

    -- Clamp step to maxSpeed * dt
    local maxStep = paddle.maxSpeed * dt
    stepX, stepY = M.limitVelocity(stepX, stepY, maxStep)

    -- Apply step
    paddle.pos.x = paddle.pos.x + stepX
    paddle.pos.y = paddle.pos.y + stepY

    -- Derive velocity from step
    local invDt = 1 / dt
    paddle.vel.x = stepX * invDt
    paddle.vel.y = stepY * invDt
end

------------------------------------------------------------------------
-- M.updatePuck(puck, dt, config)
-- Position integration + linear drag + sleep.
-- `config` is the physics sub-table (Config.physics).
-- Does NOT handle collisions or wall bouncing -- that is separate.
-- JS ref: lines 2362-2367 inside updatePhysicsStep
--
-- Optional `slowFactor` (default 1) scales puck dt for slow-mo skill.
------------------------------------------------------------------------
function M.updatePuck(puck, dt, config, slowFactor)
    slowFactor = slowFactor or 1

    -- Save previous position
    puck.prevPos.x = puck.pos.x
    puck.prevPos.y = puck.pos.y

    -- Integration (slow-mo affects position step only, drag uses real dt)
    local puckDt = dt * slowFactor
    puck.pos.x = puck.pos.x + puck.vel.x * puckDt
    puck.pos.y = puck.pos.y + puck.vel.y * puckDt

    -- Drag (exponential decay)
    local drag = exp(-(config.linearDrag + config.surfaceMicroFriction) * dt)
    puck.vel.x = puck.vel.x * drag
    puck.vel.y = puck.vel.y * drag

    -- Sleep threshold
    if len(puck.vel.x, puck.vel.y) < config.sleepSpeed then
        puck.vel.x = 0
        puck.vel.y = 0
    end
end

------------------------------------------------------------------------
-- M.syncPuckRadius(puck, baseRadius, sizeMut)
-- Applies dynamic puck size mutation to the puck radius.
------------------------------------------------------------------------
function M.syncPuckRadius(puck, baseRadius, sizeMut)
    puck.radius = baseRadius * sizeMut
end

------------------------------------------------------------------------
-- M.applyBananaCurve(puck, juice, dt)
-- Applies curved trajectory ("banana ball") to the puck based on
-- juice.puckCurve state.  Call each physics tick.
------------------------------------------------------------------------
function M.applyBananaCurve(puck, juice, dt)
    if math.abs(juice.puckCurve) > 0.1 and len(puck.vel.x, puck.vel.y) > 2 then
        local perpX = -puck.vel.y
        local perpY = puck.vel.x
        local perpLen = math.sqrt(perpX * perpX + perpY * perpY)
        if perpLen < 0.001 then perpLen = 1 end
        puck.vel.x = puck.vel.x + (perpX / perpLen) * juice.puckCurveDir * juice.puckCurve * dt
        puck.vel.y = puck.vel.y + (perpY / perpLen) * juice.puckCurveDir * juice.puckCurve * dt
        juice.puckCurve = juice.puckCurve * juice.puckCurveDecay
    else
        juice.puckCurve = 0
    end
end

------------------------------------------------------------------------
-- M.containPuckOrScore(puck, config, physCfg)
-- Wall bounce + goal detection.
-- `config`  = top-level Config table  (tableW, tableL, goalWidth)
-- `physCfg` = Config.physics          (wallRestitution)
--
-- Returns:
--   goalResult:       nil, "player", "ai", or "nan_reset"
--   wallHitIntensity: number 0..1 intensity of wall bounce (0 if no wall hit)
--
-- Mutates puck.pos and puck.vel in-place for wall bounces.
-- JS ref: containPuckOrScore (lines 2227-2284)
------------------------------------------------------------------------
function M.containPuckOrScore(puck, config, physCfg)
    local px, py = puck.pos.x, puck.pos.y
    local vx, vy = puck.vel.x, puck.vel.y
    local wallHitIntensity = 0

    -- NaN / inf guard
    if not (px == px and py == py and vx == vx and vy == vy) then
        return "nan_reset", 0
    end

    local xLimit = config.tableW / 2 - puck.radius
    local yLimit = config.tableL / 2 - puck.radius
    local wr     = physCfg.wallRestitution

    -- ── Side walls (X axis) ──
    if abs(px) > xLimit then
        local side = px > 0 and 1 or -1
        puck.pos.x = side * xLimit
        local wallSpeed = abs(vx)
        wallHitIntensity = min(1, wallSpeed / 20)
        if vx * side > 0 then
            puck.vel.x = -side * abs(vx) * wr
        else
            puck.vel.x = vx * wr
        end
    end

    -- ── End walls / Goals (Y axis) ──
    if abs(puck.pos.y) <= yLimit then
        return nil, wallHitIntensity   -- puck is within table bounds
    end

    -- Past the end line -- check for goal
    if abs(puck.pos.x) < config.goalWidth / 2 then
        -- Goal scored!
        if puck.pos.y < 0 then
            return "ai", wallHitIntensity      -- puck in AI goal -> AI loses a life
        else
            return "player", wallHitIntensity  -- puck in player goal -> player loses a life
        end
    end

    -- Not a goal -- bounce off end wall
    local side = puck.pos.y > 0 and 1 or -1
    puck.pos.y = side * yLimit
    local wallSpeed = abs(vy)
    wallHitIntensity = max(wallHitIntensity, min(1, wallSpeed / 20))
    if vy * side > 0 then
        puck.vel.y = -side * abs(vy) * wr
    else
        puck.vel.y = vy * wr
    end

    return nil, wallHitIntensity
end

return M

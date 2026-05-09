------------------------------------------------------------------------
-- AI.lua  --  AI opponent behavior
-- Ported from index.html lines 2286-2357 (updatePhysicsStep AI block)
------------------------------------------------------------------------
local M = {}

------------------------------------------------------------------------
-- AI state factory
------------------------------------------------------------------------
function M.createAIState()
    return {
        cornerStuckFrames = 0,
    }
end

------------------------------------------------------------------------
-- updateAI  (index.html lines 2317-2356)
--
-- Determines the AI paddle's target position based on puck state.
-- The caller is responsible for actually moving the paddle toward
-- targetPos (via movePaddleToTarget or UrhoX physics).
--
-- Parameters:
--   aiState    table from createAIState (mutated: cornerStuckFrames)
--   aiPaddle   {pos={x,y}, targetPos={x,y}, radius, maxSpeed}
--   puck       {pos={x,y}, vel={x,y}, radius}
--   config     {tableW, tableL, goalWidth, puckRadius}
--
-- Returns: nothing (mutates aiPaddle.targetPos, possibly puck.vel)
------------------------------------------------------------------------
function M.updateAI(aiState, aiPaddle, puck, config)
    local a  = aiPaddle
    local pk = puck

    local tableW  = (config and config.tableW) or 10
    local tableL  = (config and config.tableL) or 20
    local pkRadius = pk.radius or ((config and config.puckRadius) or 0.6)

    local puckSpeed = math.sqrt(pk.vel.x * pk.vel.x + pk.vel.y * pk.vel.y)
    local puckInAIHalf = pk.pos.y < 0

    -- Corner-stuck detection thresholds
    local xLimit = tableW / 2 - pkRadius
    local yLimit = tableL / 2 - pkRadius
    local nearCorner = puckInAIHalf
        and math.abs(pk.pos.x) > (xLimit - 1.5)
        and pk.pos.y < -(yLimit - 2.5)
    local isStuck = nearCorner and puckSpeed < 3.0

    ----------------------------------------------------------------
    -- Corner-stuck frame counter
    ----------------------------------------------------------------
    if isStuck then
        aiState.cornerStuckFrames = aiState.cornerStuckFrames + 1
    else
        aiState.cornerStuckFrames = math.max(0, aiState.cornerStuckFrames - 3)
    end

    ----------------------------------------------------------------
    -- Behaviour selection
    ----------------------------------------------------------------
    if aiState.cornerStuckFrames > 60 then
        --------------------------------------------------------
        -- Stuck too long: retreat to center  (line 2334)
        --------------------------------------------------------
        a.targetPos.x = 0
        a.targetPos.y = -4.5

        -- If truly stuck (120+ frames, speed < 1.5) nudge puck
        if aiState.cornerStuckFrames > 120 and puckSpeed < 1.5 then
            pk.vel.x = pk.vel.x + (-1 * (pk.pos.x > 0 and 1 or -1)) * 3.0
            pk.vel.y = pk.vel.y + 2.0
            aiState.cornerStuckFrames = 0
        end

    elseif puckInAIHalf then
        --------------------------------------------------------
        -- Normal tracking: follow puck  (line 2343)
        -- trackX = puck.x * 0.86
        -- trackY = puck.y - 1.1  (stay behind puck)
        --------------------------------------------------------
        local trackX = pk.pos.x * 0.86
        -- If puck near side wall, steer slightly toward center
        local cornerAvoid = nearCorner
            and (-(pk.pos.x > 0 and 1 or -1) * 1.2)
            or 0
        a.targetPos.x = trackX + cornerAvoid
        a.targetPos.y = pk.pos.y - 1.1

    else
        --------------------------------------------------------
        -- Puck in player half: return to home  (line 2351)
        --------------------------------------------------------
        a.targetPos.x = 0
        a.targetPos.y = -5.8
    end

    ----------------------------------------------------------------
    -- Clamp to AI bounds  (line 2354)
    -- X: [-4.2, 4.2]   Y: [-8.65, -1.15]
    ----------------------------------------------------------------
    a.targetPos.x = math.max(-4.2, math.min(4.2, a.targetPos.x))
    a.targetPos.y = math.max(-8.65, math.min(-1.15, a.targetPos.y))
end

return M

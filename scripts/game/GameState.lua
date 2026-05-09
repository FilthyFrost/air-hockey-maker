------------------------------------------------------------------------
-- GameState.lua  --  Game state management for Air Hockey
-- Ported from index.html (state object, startGame, resetRound,
-- containPuckOrScore, renderGameToText, etc.)
------------------------------------------------------------------------
local M = {}

local Config = require("game.Config")

------------------------------------------------------------------------
-- Enums (re-exported from Config for convenience)
------------------------------------------------------------------------
M.GAME_STATE = Config.GAME_STATE
M.STATE_LABELS = Config.STATE_LABELS

--- Play mode
M.MODE = {
    AI  = "ai",
    PVP = "pvp",
}

------------------------------------------------------------------------
-- createGameState()  ->  fresh game-state table
------------------------------------------------------------------------
---@return table gs  mutable game-state record
function M.createGameState()
    return {
        current      = M.GAME_STATE.MENU,
        mode         = M.MODE.AI,
        playerLives  = Config.maxLives,
        aiLives      = Config.maxLives,
        maxLives     = Config.maxLives,
        -- input bookkeeping
        mouseLocked       = false,
        activePointerId   = nil,
        lastPointer       = nil,
        -- cosmetic / debug
        lastGoalText      = "",
        lastCollision     = nil,
        physicsWarnings   = {},
        -- anti-stuck helpers
        stuckContactKey    = "",
        stuckContactFrames = 0,
        cornerStuckFrames  = 0,
    }
end

------------------------------------------------------------------------
-- resetRound(gs, physics, servesToPlayer)
-- Resets puck, paddles, clears effects.  `physics` is the shared
-- physics state table produced by Physics.lua (puck, player, ai).
------------------------------------------------------------------------
---@param gs              table   game-state from createGameState()
---@param physics         table   {puck, player, ai} physics state
---@param servesToPlayer  boolean true = puck served toward player
---@param juice           table   juice-state (optional) -- reset visual effects
---@param skills          table   skill runtime state (optional) -- reset skill effects
---@param fieldEffects    table   field effects list (optional) -- cleared
---@param fissionPucks    table   fission pucks list (optional) -- cleared
function M.resetRound(gs, physics, servesToPlayer, juice, skills, fieldEffects, fissionPucks)
    gs.lastCollision      = nil
    gs.stuckContactKey    = ""
    gs.stuckContactFrames = 0
    gs.cornerStuckFrames  = 0

    -- Puck
    local pk = physics.puck
    pk.pos.x    = 0;  pk.pos.y    = 0
    pk.prevPos.x = 0; pk.prevPos.y = 0
    local vx = (math.random() - 0.5) * 1.4
    local vy = servesToPlayer and 8.2 or -8.2
    pk.vel.x = vx;  pk.vel.y = vy

    -- Player paddle
    local p = physics.player
    p.pos.x = 0;  p.pos.y = 6
    p.prevPos.x = 0; p.prevPos.y = 6
    p.targetPos.x = 0; p.targetPos.y = 6
    p.vel.x = 0;  p.vel.y = 0
    p.inputVel.x = 0;  p.inputVel.y = 0
    p.strikeVel.x = 0; p.strikeVel.y = 0

    -- AI paddle
    local a = physics.ai
    a.pos.x = 0;  a.pos.y = -6
    a.prevPos.x = 0; a.prevPos.y = -6
    a.targetPos.x = 0; a.targetPos.y = -6
    a.vel.x = 0;  a.vel.y = 0
    a.inputVel.x = 0;  a.inputVel.y = 0
    a.strikeVel.x = 0; a.strikeVel.y = 0

    -- Reset juice state (visual effects)
    if juice then
        juice.puckCurve         = 0
        juice.puckSizeMut       = 1.0
        juice.puckSizeMutTarget = 1.0
        juice.screenTilt        = 0
        juice.shakeIntensity    = 0
        juice.hitFlashPlayer    = 0
        juice.hitFlashPuck      = 0
        juice.hitScalePlayer    = 1.0
        juice.hitScalePuck      = 1.0
        juice.goalFlash         = 0
        juice.cameraZoomOffset  = 0
        juice.hitFreezeFrames   = 0
        juice.puckCurveDir      = 0
        juice._soundQueue       = {}
    end

    -- Reset skill state
    if skills then
        skills.active         = false
        skills.activeTimer    = 0
        skills.stunTimer      = 0
        skills.aiFrozenTimer  = 0
        skills.puckFrozenTimer = 0
        skills.state          = {}
    end

    -- Clear field effects list
    if fieldEffects then
        for k in pairs(fieldEffects) do fieldEffects[k] = nil end
    end

    -- Clear fission pucks list
    if fissionPucks then
        for k in pairs(fissionPucks) do fissionPucks[k] = nil end
    end
end

------------------------------------------------------------------------
-- startGame(gs)  ->  sets state to PLAYING, resets lives
------------------------------------------------------------------------
---@param gs table game-state
function M.startGame(gs)
    gs.playerLives    = gs.maxLives
    gs.aiLives        = gs.maxLives
    gs.lastGoalText   = ""
    gs.physicsWarnings = {}
    gs.current        = M.GAME_STATE.PLAYING
end

------------------------------------------------------------------------
-- checkGoal(gs, scorer)  ->  "continue" | "game_over"
-- scorer = "player" (player scored, AI loses a life) or
--          "ai"     (AI scored, player loses a life)
------------------------------------------------------------------------
---@param gs     table   game-state
---@param scorer string  "player" | "ai"
---@return string result  "continue" or "game_over"
function M.checkGoal(gs, scorer)
    if scorer == "player" then
        gs.aiLives = gs.aiLives - 1
        gs.lastGoalText = "GOAL!"
    else
        gs.playerLives = gs.playerLives - 1
        gs.lastGoalText = "LOST!"
    end

    if gs.playerLives <= 0 or gs.aiLives <= 0 then
        gs.current = M.GAME_STATE.GAME_OVER
        if gs.playerLives > 0 then
            gs.lastGoalText = "YOU WIN"
        else
            gs.lastGoalText = "GAME OVER"
        end
        return "game_over"
    end
    return "continue"
end

------------------------------------------------------------------------
-- applyServerState(gs, state_table, mySlot)
-- PvP mode: applies authoritative server state.  When mySlot == 2 the
-- coordinates are mirrored so the local player always appears on the
-- "bottom" (positive-Y) half of the table.
------------------------------------------------------------------------
---@param gs           table   local game-state
---@param state_table  table   decoded server broadcast (see serializeState)
---@param mySlot       number  1 or 2
function M.applyServerState(gs, state_table, mySlot)
    local s = state_table
    if mySlot == 2 then
        -- Mirror: negate all Z (which is our Y in 2-D coords), swap p1/p2
        -- Puck
        gs._serverPuck = {
            x  = s.bx,   y  = -s.bz,
            vx = s.bvx,  vy = -s.bvz,
        }
        -- "My" paddle is p2 on server, shown as player locally
        gs._serverPlayer = { x = s.p2x, y = -s.p2z }
        -- Opponent is p1 on server, shown as AI locally
        gs._serverAI     = { x = s.p1x, y = -s.p1z }
        gs.playerLives = s.l2
        gs.aiLives     = s.l1
    else
        gs._serverPuck = {
            x  = s.bx,   y  = s.bz,
            vx = s.bvx,  vy = s.bvz,
        }
        gs._serverPlayer = { x = s.p1x, y = s.p1z }
        gs._serverAI     = { x = s.p2x, y = s.p2z }
        gs.playerLives = s.l1
        gs.aiLives     = s.l2
    end

    -- State code
    if s.sc then
        gs.current = s.sc
    end
    -- Winner flag
    if s.w and s.w ~= 0 then
        gs.current = M.GAME_STATE.GAME_OVER
    end
end

------------------------------------------------------------------------
-- getLocalInput(playerPaddle, useSkillFlag)
-- Snapshot of local input to send to server or consume locally.
------------------------------------------------------------------------
---@param playerPaddle table   physics.player
---@param useSkillFlag boolean true if skill activation requested this frame
---@return table input  {paddleX, paddleZ, useSkill}
function M.getLocalInput(playerPaddle, useSkillFlag)
    return {
        paddleX  = playerPaddle.targetPos.x,
        paddleZ  = playerPaddle.targetPos.y,   -- Y in our 2-D = Z in 3-D
        useSkill = useSkillFlag and true or false,
    }
end

------------------------------------------------------------------------
-- serializeState(gs, physics, skills)
-- Produces a compact JSON-compatible table matching the network state
-- format:
--   bx, bz, bvx, bvz        -- puck position & velocity
--   p1x, p1z, p1r, p1fr      -- player 1 pos, radius, frozen timer
--   p2x, p2z, p2r, p2fr      -- player 2 pos, radius, frozen timer
--   l1, l2                    -- lives
--   sc                        -- state code (GAME_STATE enum)
--   w                         -- winner: 0=none, 1=p1 wins, 2=p2 wins
------------------------------------------------------------------------
---@param gs      table  game-state
---@param physics table  {puck, player, ai}
---@param skills  table  skill runtime state (optional)
---@return string json   JSON string for server broadcast
function M.serializeState(gs, physics, skills)
    local pk = physics.puck
    local p1 = physics.player
    local p2 = physics.ai
    local sk = skills or {}

    local winner = 0
    if gs.current == M.GAME_STATE.GAME_OVER then
        winner = gs.playerLives > 0 and 1 or 2
    end

    local t = {
        bx   = tonumber(string.format("%.2f", pk.pos.x)),
        bz   = tonumber(string.format("%.2f", pk.pos.y)),
        bvx  = tonumber(string.format("%.3f", pk.vel.x)),
        bvz  = tonumber(string.format("%.3f", pk.vel.y)),
        p1x  = tonumber(string.format("%.2f", p1.pos.x)),
        p1z  = tonumber(string.format("%.2f", p1.pos.y)),
        p1r  = tonumber(string.format("%.2f", p1.radius)),
        -- TODO: In PvP, each player's skill effects should track their own frozen timers
        p1fr = 0,  -- player 1 frozen timer - managed by server skill system
        p2x  = tonumber(string.format("%.2f", p2.pos.x)),
        p2z  = tonumber(string.format("%.2f", p2.pos.y)),
        p2r  = tonumber(string.format("%.2f", p2.radius)),
        p2fr = 0,  -- player 2 frozen timer - managed by server skill system
        l1   = gs.playerLives,
        l2   = gs.aiLives,
        sc   = gs.current,
        w    = winner,
    }

    -- Minimal JSON encoder (no dependency on external libs)
    local parts = {}
    for k, v in pairs(t) do
        if type(v) == "number" then
            parts[#parts + 1] = string.format('"%s":%s', k, v)
        elseif type(v) == "string" then
            parts[#parts + 1] = string.format('"%s":"%s"', k, v)
        end
    end
    return "{" .. table.concat(parts, ",") .. "}"
end

------------------------------------------------------------------------
-- pushPhysicsWarning(gs, message)
------------------------------------------------------------------------
function M.pushPhysicsWarning(gs, message)
    local w = gs.physicsWarnings
    w[#w + 1] = message
    if #w > 8 then table.remove(w, 1) end
end

return M

------------------------------------------------------------------------
-- InputHandler.lua  --  Input processing for Air Hockey
-- Ported from index.html: screenToTablePoint(), screenToPlayerTarget(),
-- pointer event handlers, clampPaddleTarget().
-- UrhoX input API calls are marked TODO(MAKER).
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
-- Helper: limitVelocity
------------------------------------------------------------------------
local function limitVelocity(vx, vy, maxSpeed)
    local len = math.sqrt(vx * vx + vy * vy)
    if len > maxSpeed then
        local s = maxSpeed / len
        return vx * s, vy * s
    end
    return vx, vy
end

------------------------------------------------------------------------
-- createInputState()  ->  fresh input-state table
------------------------------------------------------------------------
---@return table inputState  mutable input-state record
function M.createInputState()
    return {
        lastPointer     = nil,   -- {x, y, time, tablePoint={x,y}} or nil
        activePointerId = nil,   -- for multi-touch tracking
        useSkillFlag    = false, -- set true for one frame when skill activated
    }
end

------------------------------------------------------------------------
-- screenToTablePoint(screenX, screenY, camera, tablePlane)
-- Converts screen coordinates to a point on the table plane (Y=0).
-- Returns {x, z} in table coordinates, or nil if ray misses.
------------------------------------------------------------------------
---@param screenX    number  screen X pixel
---@param screenY    number  screen Y pixel
---@param camera     table   camera object (UrhoX camera node)
---@param tablePlane table   plane definition (default: Y=0)
---@return table|nil point  {x, z} on table, or nil
function M.screenToTablePoint(screenX, screenY, camera, tablePlane)
    -- TODO(MAKER): Use UrhoX raycast from camera through screen point
    -- onto the table plane.
    --
    -- In UrhoX / TapTap Maker, the pattern is:
    --   local graphics = GetSubsystem("Graphics")
    --   local viewport = GetSubsystem("Renderer"):GetViewport(0)
    --   local cameraNode = viewport:GetCamera():GetNode()
    --   local cameraComp = cameraNode:GetComponent("Camera")
    --
    --   -- Normalise screen coords to 0..1
    --   local nx = screenX / graphics.width
    --   local ny = screenY / graphics.height
    --
    --   -- Cast ray
    --   local ray = cameraComp:GetScreenRay(nx, ny)
    --   local hitDist = ray:HitDistance(Plane(Vector3.UP, 0))
    --   if hitDist < 1e6 then
    --       local hitPoint = ray.origin + ray.direction * hitDist
    --       return {x = hitPoint.x, z = hitPoint.z}
    --   end
    --   return nil

    -- Stub implementation for non-MAKER testing:
    -- Assume top-down camera at Y=26 with orthographic-like mapping.
    -- Map screen coords to table coords using simple linear transform.
    _ = camera
    _ = tablePlane

    -- Placeholder: cannot compute without actual camera/viewport
    return nil
end

------------------------------------------------------------------------
-- clampPaddleTarget(player)
-- Clamps the player paddle target position to the valid play area.
------------------------------------------------------------------------
---@param player table  physics.player
local function clampPaddleTarget(player)
    player.targetPos.x = clamp(player.targetPos.x, -4.2, 4.2)
    player.targetPos.y = clamp(
        player.targetPos.y,
        1.0 + player.radius,
        9.0 - player.radius
    )
end

------------------------------------------------------------------------
-- processPointerMove(inputState, screenX, screenY, eventTime,
--                    player, config)
-- Updates player.targetPos and strikeVel based on pointer movement.
-- Called on mousemove / touchmove events.
------------------------------------------------------------------------
---@param inputState table   from createInputState()
---@param screenX    number  screen X pixel
---@param screenY    number  screen Y pixel
---@param eventTime  number  event timestamp (seconds or ms)
---@param player     table   physics.player state
---@param cfg        table   physics config (from Config.physics)
function M.processPointerMove(inputState, screenX, screenY, eventTime, player, cfg)
    -- TODO(MAKER): Replace with actual screenToTablePoint using UrhoX camera
    -- For now, use the screenToTablePoint stub
    local tablePoint = M.screenToTablePoint(screenX, screenY, nil, nil)
    if not tablePoint then return end

    local nextTargetX = clamp(tablePoint.x, -4.2, 4.2)
    local nextTargetY = clamp(tablePoint.z, 1.0 + player.radius, 9.0 - player.radius)

    -- Calculate strike velocity from pointer delta
    if inputState.lastPointer and inputState.lastPointer.tablePoint then
        local lastTP = inputState.lastPointer.tablePoint
        local dt = clamp((eventTime - inputState.lastPointer.time) / 1000, 1/120, 0.08)
        local dx = (nextTargetX - lastTP.x) * cfg.strikeVelocityScale / dt
        local dy = (nextTargetY - lastTP.y) * cfg.strikeVelocityScale / dt
        dx, dy = limitVelocity(dx, dy, cfg.maxStrikeSpeed)
        player.inputVel.x = dx
        player.inputVel.y = dy
        player.strikeVel.x = dx
        player.strikeVel.y = dy
    else
        player.inputVel.x = 0
        player.inputVel.y = 0
    end

    -- Update target position
    player.targetPos.x = nextTargetX
    player.targetPos.y = nextTargetY
    clampPaddleTarget(player)

    -- Store pointer state
    inputState.lastPointer = {
        x = screenX,
        y = screenY,
        time = eventTime,
        tablePoint = {
            x = player.targetPos.x,
            y = player.targetPos.y,
        },
    }
end

------------------------------------------------------------------------
-- processSkillActivation(skillState, player, puck, config)
-- Checks if skill can be activated and calls the skill activation.
-- Returns true if skill was activated.
------------------------------------------------------------------------
---@param skillState table  skill runtime state
---@param player     table  physics.player
---@param puck       table  physics.puck
---@param cfg        table  Config
---@return boolean activated
function M.processSkillActivation(skillState, player, puck, cfg)
    -- Delegate to Skills module
    local ok, Skills = pcall(require, "game.Skills")
    if ok and Skills and Skills.activateSkill then
        return Skills.activateSkill(skillState, player, puck, cfg)
    end
    -- Fallback: basic activation check
    if skillState.cooldown > 0 or skillState.active or skillState.stunTimer > 0 then
        return false
    end
    -- Mark skill for activation (actual logic in Skills module)
    return false
end

------------------------------------------------------------------------
-- clearPointer(inputState)
-- Clears pointer tracking (called on touchend / pointerup).
------------------------------------------------------------------------
---@param inputState table  from createInputState()
function M.clearPointer(inputState)
    inputState.lastPointer = nil
end

------------------------------------------------------------------------
-- setupInputHandlers(inputState, gameState, player, config)
-- Registers UrhoX input event handlers.
------------------------------------------------------------------------
---@param inputState table  from createInputState()
---@param gameState  table  from GameState.createGameState()
---@param player     table  physics.player
---@param cfg        table  Config
function M.setupInputHandlers(inputState, gameState, player, cfg)
    -- TODO(MAKER): Register UrhoX input event handlers
    --
    -- Example for touch input:
    -- SubscribeToEvent("TouchMove", function(eventData)
    --     if gameState.current ~= Config.GAME_STATE.PLAYING then return end
    --     local touchX = eventData:GetInt("X")
    --     local touchY = eventData:GetInt("Y")
    --     local timestamp = eventData:GetFloat("TimeStamp") or os.clock()
    --     M.processPointerMove(inputState, touchX, touchY, timestamp, player, cfg)
    -- end)
    --
    -- SubscribeToEvent("TouchEnd", function()
    --     M.clearPointer(inputState)
    -- end)
    --
    -- Example for mouse input:
    -- SubscribeToEvent("MouseMove", function(eventData)
    --     if gameState.current ~= Config.GAME_STATE.PLAYING then return end
    --     local mouseX = eventData:GetInt("X")
    --     local mouseY = eventData:GetInt("Y")
    --     M.processPointerMove(inputState, mouseX, mouseY, os.clock(), player, cfg)
    -- end)
    --
    -- Mouse click / tap = skill activation:
    -- SubscribeToEvent("MouseButtonDown", function()
    --     inputState.useSkillFlag = true
    -- end)

    _ = inputState
    _ = gameState
    _ = player
    _ = cfg
end

return M

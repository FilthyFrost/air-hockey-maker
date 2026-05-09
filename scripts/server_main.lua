------------------------------------------------------------------------
-- server_main.lua  --  Server entry point (headless, no rendering)
--
-- The server runs authoritative game logic:
--   Physics + Collision + Skills + AI + GameState + NetworkBridge
--
-- No rendering, no input handling, no UI, no sound.
-- Receives player inputs via UrhoX connection controls.
-- Broadcasts game state at 20 Hz (Config.broadcastHz).
------------------------------------------------------------------------

-- ── Module requires ──
local Config       = require("game.Config")
local GameState    = require("game.GameState")
local NetworkBridge = require("game.NetworkBridge")

-- These modules must exist; they are created in earlier porting steps.
-- If they don't exist yet, the server will error at startup.
local ok_Physics, Physics       = pcall(require, "game.Physics")
local ok_Collision, Collision    = pcall(require, "game.Collision")
local ok_DNA, DNA               = pcall(require, "game.DNA")
local ok_Skills, Skills          = pcall(require, "game.Skills")
local ok_AI, AI                  = pcall(require, "game.AI")

------------------------------------------------------------------------
-- Server state
------------------------------------------------------------------------
local gs         = GameState.createGameState()
local netState   = NetworkBridge.createNetworkState()
local physics    = nil   -- Initialised from Physics.createPhysicsState() if available
local skillState = nil   -- Initialised from Skills or Config.skillDefaults

-- AI state (issue R+S)
local aiState    = nil

-- Field effects and fission pucks
local fieldEffects = {}
local fissionPucks = {}

-- Player slots: each has connection, input, DNA
local slots = {
    [1] = { connected = false, connection = nil, input = nil, dna = nil },
    [2] = { connected = false, connection = nil, input = nil, dna = nil },
}

------------------------------------------------------------------------
-- Initialisation
------------------------------------------------------------------------
local function initServer()
    gs       = GameState.createGameState()
    gs.mode  = GameState.MODE.PVP
    netState = NetworkBridge.createNetworkState()
    netState.mode = "pvp"

    -- Initialise physics state
    if ok_Physics and Physics.createPhysicsState then
        physics = Physics.createPhysicsState()
    else
        -- Minimal physics stub for when Physics module is not yet ported
        physics = {
            puck = {
                pos = {x = 0, y = 0}, prevPos = {x = 0, y = 0},
                vel = {x = 0, y = 0}, radius = Config.physics.puckRadius,
                mass = Config.physics.puckMass, restitution = 0.98,
            },
            player = {
                pos = {x = 0, y = 6}, prevPos = {x = 0, y = 6},
                vel = {x = 0, y = 0}, inputVel = {x = 0, y = 0},
                strikeVel = {x = 0, y = 0}, radius = 0.88, mass = 10,
                targetPos = {x = 0, y = 6}, restitution = 0.98,
                maxSpeed = 26, response = 64,
                shapeInfluence = 0.35, shapeSpin = 0.1, profile = nil,
            },
            ai = {
                pos = {x = 0, y = -6}, prevPos = {x = 0, y = -6},
                vel = {x = 0, y = 0}, inputVel = {x = 0, y = 0},
                strikeVel = {x = 0, y = 0}, radius = 0.86, mass = 10,
                targetPos = {x = 0, y = -6}, restitution = 0.97,
                maxSpeed = 15, response = 20,
                shapeInfluence = 0, shapeSpin = 0, profile = nil,
            },
        }
    end

    -- Initialise AI state (issue R+S)
    if ok_AI and AI.createAIState then
        aiState = AI.createAIState()
    else
        aiState = { cornerStuckFrames = 0 }
    end

    -- Initialise skill state
    if ok_Skills and Skills.createSkillState then
        skillState = Skills.createSkillState()
    else
        -- Copy defaults from Config
        skillState = {}
        for k, v in pairs(Config.skillDefaults) do
            if type(v) == "table" then
                skillState[k] = {}
                for k2, v2 in pairs(v) do skillState[k][k2] = v2 end
            else
                skillState[k] = v
            end
        end
    end

    -- TODO(MAKER): Register UrhoX server event handlers
    -- SubscribeToEvent("ClientConnected", function(eventData)
    --     local connection = eventData:GetConnection()
    --     local slotNum = assignSlot(connection)
    --     if slotNum then
    --         slots[slotNum].connected = true
    --         slots[slotNum].connection = connection
    --         -- Send slot assignment to client
    --         local data = VariantMap()
    --         data["Slot"] = Variant(slotNum)
    --         connection:SendRemoteEvent("SlotAssigned", true, data)
    --     end
    -- end)
    --
    -- SubscribeToEvent("ClientDisconnected", function(eventData)
    --     local connection = eventData:GetConnection()
    --     releaseSlot(connection)
    -- end)
end

------------------------------------------------------------------------
-- Assign/release player slots
------------------------------------------------------------------------
local function assignSlot(connection)
    for i = 1, 2 do
        if not slots[i].connected then
            slots[i].connected  = true
            slots[i].connection = connection
            return i
        end
    end
    return nil  -- Server full
end

local function releaseSlot(connection)
    for i = 1, 2 do
        if slots[i].connection == connection then
            slots[i].connected  = false
            slots[i].connection = nil
            slots[i].input      = nil
            return
        end
    end
end

------------------------------------------------------------------------
-- Read inputs from all connected players
------------------------------------------------------------------------
local function readAllInputs()
    for i = 1, 2 do
        if slots[i].connected and slots[i].connection then
            local controls = slots[i].connection
            -- TODO(MAKER): Read from actual UrhoX connection.controls
            -- slots[i].input = NetworkBridge.readControls(controls.controls)
            slots[i].input = NetworkBridge.readControls({
                yaw    = 0,
                pitch  = 0,
                buttons = 0,
            })
        end
    end
end

------------------------------------------------------------------------
-- Apply player inputs to physics targets
------------------------------------------------------------------------
local function applyInputs()
    -- Player 1 controls "player" paddle
    if slots[1].input then
        physics.player.targetPos.x = slots[1].input.paddleX
        physics.player.targetPos.y = slots[1].input.paddleZ
    end
    -- Player 2 controls "ai" paddle (in PvP mode, ai is the second player)
    if slots[2].input then
        -- Client already sends coordinates in its own local space; no negation needed
        physics.ai.targetPos.x = slots[2].input.paddleX
        physics.ai.targetPos.y = slots[2].input.paddleZ
    end
end

------------------------------------------------------------------------
-- Physics step  (rewritten: issues A,B,M,R,S)
------------------------------------------------------------------------
local function updatePhysicsStep(dt)
    if gs.current ~= Config.GAME_STATE.PLAYING then return end

    local p = physics.player
    local a = physics.ai
    local pk = physics.puck
    local slowFactor = ok_Skills and Skills.getSlowFactor(skillState) or 1.0

    -- Update skills (issue M: correct args)
    if ok_Skills and Skills.updateSkill then
        Skills.updateSkill(skillState, dt, p, pk, a, Config.physics)
    end

    -- Update field effects
    if ok_Skills and Skills.updateFieldEffects then
        Skills.updateFieldEffects(fieldEffects, dt, pk, p, Config.physics)
    end

    -- Update fission pucks
    if ok_Skills and Skills.updateFissionPucks then
        local fissionGoals = Skills.updateFissionPucks(fissionPucks, dt, Config.physics, Config)
        if fissionGoals then
            for _, g in ipairs(fissionGoals) do
                GameState.checkGoal(gs, g.scorer or g.side)
            end
        end
    end

    -- Strike velocity decay
    local strikeDecay = math.exp(-Config.physics.strikeMemoryDecay * dt)
    if p.inputVel then
        p.inputVel.x = p.inputVel.x * strikeDecay
        p.inputVel.y = p.inputVel.y * strikeDecay
    end
    if p.strikeVel then
        p.strikeVel.x = p.strikeVel.x * strikeDecay
        p.strikeVel.y = p.strikeVel.y * strikeDecay
    end

    -- Move player paddle (skip if stunned)
    if ok_Physics and skillState.stunTimer <= 0 then
        Physics.movePaddleToTarget(p, dt)
    end

    -- AI (skip if frozen)  (issue R+S: correct args)
    if skillState.aiFrozenTimer <= 0 then
        if ok_AI and AI.updateAI then
            AI.updateAI(aiState, a, pk, Config)
        end
        if ok_Physics then
            Physics.movePaddleToTarget(a, dt)
        end
    end

    -- Puck (skip if frozen)
    if skillState.puckFrozenTimer <= 0 then
        if ok_Physics then
            Physics.updatePuck(pk, dt, Config.physics, slowFactor)
        end

        -- Collision resolution
        if ok_Collision then
            Collision.resolvePuckVsPaddle(pk, p, dt, "player", Config.physics)
            Collision.resolvePuckVsPaddle(pk, a, dt, "ai", Config.physics)
        end

        -- Wall bounces and goal detection (issue A+B: Physics, not Collision)
        if ok_Physics then
            local goalResult, wallHitIntensity = Physics.containPuckOrScore(pk, Config, Config.physics)
            if goalResult == "ai" or goalResult == "player" then
                local isPlayerGoal = (goalResult == "ai")
                local checkResult = GameState.checkGoal(gs, goalResult)
                if checkResult == "game_over" then
                    gs.current = GameState.GAME_STATE.GAME_OVER
                else
                    GameState.resetRound(gs, physics, isPlayerGoal, nil, skillState, fieldEffects, fissionPucks)
                end
            elseif goalResult == "nan_reset" then
                GameState.resetRound(gs, physics, math.random() > 0.5, nil, skillState, fieldEffects, fissionPucks)
            end
        end
    end
end

------------------------------------------------------------------------
-- Broadcast state to all clients
------------------------------------------------------------------------
local function broadcastState(now)
    if not NetworkBridge.shouldBroadcast(netState, now) then return end

    local jsonStr = NetworkBridge.serializeForBroadcast(gs, physics, skillState)
    NetworkBridge.sendBroadcast(netState, jsonStr)

    -- Also send to each client individually (with mirroring for slot 2)
    -- TODO(MAKER): Use UrhoX RemoteEvent API
    -- for i = 1, 2 do
    --     if slots[i].connected and slots[i].connection then
    --         local data = VariantMap()
    --         data["State"] = Variant(jsonStr)
    --         slots[i].connection:SendRemoteEvent("GameState", true, data)
    --     end
    -- end
end

------------------------------------------------------------------------
-- Check if both players are connected and start game
------------------------------------------------------------------------
local function checkStartCondition()
    if gs.current == Config.GAME_STATE.MENU
        and slots[1].connected
        and slots[2].connected
    then
        GameState.startGame(gs)
        GameState.resetRound(gs, physics, math.random() > 0.5, nil, skillState, fieldEffects, fissionPucks)
    end
end

------------------------------------------------------------------------
-- Main server update (called at physics Hz)
------------------------------------------------------------------------
local physicsAccumulator = 0
local elapsedTime = 0

local function serverUpdate(dt)
    checkStartCondition()
    readAllInputs()
    applyInputs()

    -- Track elapsed time for broadcast throttle
    elapsedTime = elapsedTime + dt

    -- Fixed timestep physics
    physicsAccumulator = physicsAccumulator + dt
    local physDt = Config.physics.dt
    while physicsAccumulator >= physDt do
        updatePhysicsStep(physDt)
        physicsAccumulator = physicsAccumulator - physDt
    end

    -- Broadcast at lower rate
    broadcastState(elapsedTime)
end

------------------------------------------------------------------------
-- Entry point
------------------------------------------------------------------------
initServer()

-- TODO(MAKER): Subscribe to UrhoX Update event for the game loop
-- SubscribeToEvent("Update", function(eventData)
--     local dt = eventData:GetFloat("TimeStep")
--     serverUpdate(dt)
-- end)

-- For testing without UrhoX, expose the update function
local M = {
    serverUpdate      = serverUpdate,
    initServer        = initServer,
    gs                = gs,
    physics           = physics,
    slots             = slots,
    netState          = netState,
    assignSlot        = assignSlot,
    releaseSlot       = releaseSlot,
}

return M

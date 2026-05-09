------------------------------------------------------------------------
-- client_main.lua  --  Client entry point
--
-- The client runs in two modes:
--
-- MODE_AI:  Full local game (physics + AI + rendering)
--           Everything runs locally. No network needed.
--
-- MODE_PVP: Input + rendering only (physics from server)
--           Sends local input to server, receives authoritative state,
--           renders the scene.
------------------------------------------------------------------------

-- ── Module requires ──
local Config        = require("game.Config")
local GameState     = require("game.GameState")
local Juice         = require("game.Juice")
local NetworkBridge = require("game.NetworkBridge")
local InputHandler  = require("game.InputHandler")
local TableBuilder  = require("game.TableBuilder")
local HUD           = require("game.HUD")
local SoundEngine   = require("game.SoundEngine")

-- Optional modules (may not be ported yet)
local ok_Physics, Physics       = pcall(require, "game.Physics")
local ok_Collision, Collision    = pcall(require, "game.Collision")
local ok_DNA, DNA               = pcall(require, "game.DNA")
local ok_Skills, Skills          = pcall(require, "game.Skills")
local ok_AI, AI                  = pcall(require, "game.AI")

------------------------------------------------------------------------
-- Client state
------------------------------------------------------------------------
local gs           = GameState.createGameState()
local juice        = Juice.createJuiceState()
local netState     = NetworkBridge.createNetworkState()
local inputState   = InputHandler.createInputState()
local hudState     = HUD.createHUDState()
local sceneState   = nil  -- Initialised in init()
local physics      = nil  -- Initialised in init()
local skillState   = nil  -- Initialised in init()

-- DNA state
local playerDNA = {
    seed = 888, sides = 0, sizeTier = 3,
    symmetryTier = 1, patternTier = 1, hue = 180,
}
local activeStats = nil

-- Field effects and fission pucks (issue D/E/T)
local fieldEffects = {}
local fissionPucks = {}

-- AI state (issue R)
local aiState = nil

-- Physics accumulator for fixed-timestep updates
local physicsAccumulator = 0

------------------------------------------------------------------------
-- Initialisation
------------------------------------------------------------------------
local function init()
    -- Sound engine
    SoundEngine.init()

    -- Scene
    sceneState = TableBuilder.createScene()

    -- Physics state
    if ok_Physics and Physics.createPhysicsState then
        physics = Physics.createPhysicsState()
    else
        -- Minimal physics stub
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

    -- Skill state
    if ok_Skills and Skills.createSkillState then
        skillState = Skills.createSkillState()
    else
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

    -- AI state (issue R)
    if ok_AI and AI.createAIState then
        aiState = AI.createAIState()
    else
        aiState = { cornerStuckFrames = 0 }
    end

    -- Apply default DNA
    applyDNA(playerDNA)

    -- Setup UI
    HUD.setupUI(hudState)
    HUD.showScreen(hudState, "menu")

    -- Setup camera
    TableBuilder.switchCamera(sceneState, false)

    -- Setup input handlers
    InputHandler.setupInputHandlers(inputState, gs, physics.player, Config.physics)

    -- TODO(MAKER): Register UrhoX event handlers
    -- SubscribeToEvent("Update", function(eventData)
    --     local dt = eventData:GetFloat("TimeStep")
    --     clientUpdate(dt)
    -- end)

    -- TODO(MAKER): Register network receive handler for PvP mode
    -- NetworkBridge.onReceiveBroadcast(netState, function(stateTable)
    --     onServerState(stateTable)
    -- end)
end

------------------------------------------------------------------------
-- DNA application
------------------------------------------------------------------------
function applyDNA(dna)
    playerDNA = dna
    if ok_DNA and DNA.generate then
        local result = DNA.generate(dna)
        activeStats = result.stats
        physics.player.profile = result.collisionProfile
        physics.player.radius = math.max(0.88, result.collisionProfile.boundsRadius or 1.0)
        physics.player.maxSpeed = 28 + activeStats.moveSpeed / 100 * 10
        physics.player.response = 72 + activeStats.control / 100 * 26
        physics.player.restitution = result.collisionProfile.material.restitution
        physics.player.mass = 5 + (100 - activeStats.selfRisk) / 10

        -- Shape influence and spin (issue Q)
        local stats = activeStats
        physics.player.shapeInfluence = math.max(0.22, math.min(0.76,
            0.18 + (stats.angleThreat or 0) / 100 * 0.38 + (stats.selfRisk or 0) / 100 * 0.22))
        physics.player.shapeSpin = math.max(0.04, math.min(0.42,
            (stats.angleThreat or 0) / 100 * 0.28 + (stats.selfRisk or 0) / 100 * 0.22))

        -- TODO(MAKER): Update player mesh in sceneState
        -- TODO(MAKER): Update player shadow size
    end

    -- Init skill from DNA
    if ok_Skills and Skills.initSkill then
        Skills.initSkill(skillState, dna.sides, dna.symmetryTier, dna.sizeTier)
    end

    -- Update HUD stats
    if activeStats then
        HUD.updateStats(hudState, activeStats)
    end
end

------------------------------------------------------------------------
-- Game flow
------------------------------------------------------------------------
local function startGame()
    GameState.startGame(gs)
    GameState.resetRound(gs, physics, math.random() > 0.5, juice, skillState, fieldEffects, fissionPucks)
    Juice.resetJuice(juice)
    TableBuilder.resetVisuals(sceneState)
    TableBuilder.switchCamera(sceneState, false)
    HUD.showScreen(hudState, "playing")
    HUD.updateScoreDisplay(hudState, gs.playerLives, gs.aiLives)
    if skillState then skillState.cooldown = 0 end
end

local function finishGame()
    gs.current = Config.GAME_STATE.GAME_OVER
    local winText = gs.playerLives > 0 and "YOU WIN" or "GAME OVER"
    HUD.showMessage(hudState, winText, 1.8)
    -- After delay, return to menu
    -- TODO(MAKER): Use DelayedCall or timer
    -- DelayedCall(2.0, function()
    --     if gs.current == Config.GAME_STATE.GAME_OVER then
    --         HUD.showScreen(hudState, "menu")
    --         TableBuilder.switchCamera(sceneState, false)
    --         TableBuilder.resetVisuals(sceneState)
    --     end
    -- end)
end

------------------------------------------------------------------------
-- MODE_AI: Local physics step  (rewritten: issues F,G,H,I,J,K,L,M,N,O,T)
------------------------------------------------------------------------
local function updatePhysicsStepLocal(dt)
    if gs.current ~= Config.GAME_STATE.PLAYING then return end

    -- Skill activation check
    if inputState.useSkillFlag then
        inputState.useSkillFlag = false
        if ok_Skills and Skills.activateSkill then
            local spawns = Skills.activateSkill(skillState, physics.player, physics.puck, Config)
            if spawns then
                for _, sp in ipairs(spawns) do
                    fieldEffects[#fieldEffects + 1] = Skills.createFieldEffect(
                        sp.type, sp.pos, sp.radius, sp.life, sp.data)
                end
            end
        end
    end

    local p = physics.player
    local a = physics.ai
    local pk = physics.puck
    local isSlowMo = ok_Skills and Skills.isSlowMo(skillState) or false
    local slowFactor = ok_Skills and Skills.getSlowFactor(skillState) or 1.0

    -- Sync puck collision radius with visual size
    if ok_Physics then
        Physics.syncPuckRadius(pk, Config.physics.puckRadius, juice.puckSizeMut)
    end

    -- Update skills (issue M: correct args)
    if ok_Skills and Skills.updateSkill then
        local spawns = Skills.updateSkill(skillState, dt, p, pk, a, Config.physics)
        if spawns then
            for _, sp in ipairs(spawns) do
                fieldEffects[#fieldEffects + 1] = Skills.createFieldEffect(
                    sp.type, sp.pos, sp.radius, sp.life, sp.data)
            end
        end
    end

    -- Update field effects
    if ok_Skills and Skills.updateFieldEffects then
        Skills.updateFieldEffects(fieldEffects, dt, pk, p, Config.physics)
    end

    -- Update fission pucks (issue T)
    if ok_Skills and Skills.updateFissionPucks then
        local fissionGoals = Skills.updateFissionPucks(fissionPucks, dt, Config.physics, Config)
        if fissionGoals then
            for _, g in ipairs(fissionGoals) do
                local result = GameState.checkGoal(gs, g.scorer or g.side)
                Juice.triggerGoalJuice(juice, (g.scorer or g.side) == "ai")
                HUD.updateScoreDisplay(hudState, gs.playerLives, gs.aiLives)
                if result == "game_over" then
                    gs.current = GameState.GAME_STATE.GAME_OVER
                end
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

    -- AI (skip if frozen, slow if slow-mo)  (issue R: correct args)
    if skillState.aiFrozenTimer <= 0 then
        local savedMaxSpeed = a.maxSpeed
        if isSlowMo then a.maxSpeed = 2 end
        if ok_AI and AI.updateAI then
            AI.updateAI(aiState, a, pk, Config)
        end
        if ok_Physics then
            Physics.movePaddleToTarget(a, dt)
        end
        a.maxSpeed = savedMaxSpeed
    end

    -- Puck (skip if frozen)
    if skillState.puckFrozenTimer <= 0 then
        if ok_Physics then
            Physics.updatePuck(pk, dt, Config.physics, slowFactor)
            Physics.applyBananaCurve(pk, juice, dt)
        end

        -- Collision resolution
        local colPlayer = nil
        if ok_Collision then
            colPlayer = Collision.resolvePuckVsPaddle(pk, p, dt, "player", Config.physics)
        end
        if colPlayer then
            local intensity = math.min(1, colPlayer.impulse / Config.physics.maxPuckSpeed)
            Juice.triggerCollisionJuice(juice, colPlayer.impulse, intensity,
                playerDNA and playerDNA.sides or 0,
                playerDNA and playerDNA.symmetryTier or 1,
                "player", isSlowMo, skillState,
                activeStats and activeStats.selfRisk or 0)

            -- Puck size mutation
            if playerDNA then
                Juice.triggerPuckSizeMutation(juice, playerDNA.sizeTier or 3)
            end

            -- Fission trigger
            if skillState.state and skillState.state.fissionArmed then
                skillState.state.fissionArmed = false
                if ok_Skills then
                    Skills.spawnFissionPucks(fissionPucks, pk.vel,
                        skillState.state.fissionCount, skillState.state.spreadAngle,
                        pk.pos, pk.radius)
                end
                skillState.state = {}
            end

            -- Slow-mo momentum accumulation
            if isSlowMo and skillState.state and skillState.state.storedImpulse then
                if ok_Skills then
                    Skills.recordSlowMoHit(skillState, colPlayer.impulse,
                        colPlayer.normal.x, colPlayer.normal.y)
                end
            end
        end

        local colAI = nil
        if ok_Collision then
            colAI = Collision.resolvePuckVsPaddle(pk, a, dt, "ai", Config.physics)
        end
        if colAI then
            Juice.triggerCollisionJuice(juice, colAI.impulse,
                math.min(1, colAI.impulse / Config.physics.maxPuckSpeed),
                12, 1, "ai", false, nil, 0)
        end

        -- Wall bounces and goal detection (issue A+B: Physics, not Collision)
        if ok_Physics then
            local goalResult, wallHitIntensity = Physics.containPuckOrScore(pk, Config, Config.physics)
            if wallHitIntensity and wallHitIntensity > 0 then
                Juice.triggerWallJuice(juice, wallHitIntensity)
            end
            if goalResult == "ai" or goalResult == "player" then
                local isPlayerGoal = (goalResult == "ai")
                Juice.triggerGoalJuice(juice, isPlayerGoal)
                local checkResult = GameState.checkGoal(gs, goalResult)
                HUD.updateScoreDisplay(hudState, gs.playerLives, gs.aiLives)
                HUD.showMessage(hudState, gs.lastGoalText, 0.72)
                if checkResult == "game_over" then
                    gs.current = GameState.GAME_STATE.GAME_OVER
                    finishGame()
                else
                    GameState.resetRound(gs, physics, isPlayerGoal, juice, skillState, fieldEffects, fissionPucks)
                    TableBuilder.resetVisuals(sceneState)
                end
            elseif goalResult == "nan_reset" then
                GameState.resetRound(gs, physics, math.random() > 0.5, juice, skillState, fieldEffects, fissionPucks)
                TableBuilder.resetVisuals(sceneState)
            end
        end
    end
end

------------------------------------------------------------------------
-- MODE_PVP: Receive server state
------------------------------------------------------------------------
local function onServerState(stateTable)
    -- Apply mirrored server state
    GameState.applyServerState(gs, stateTable, netState.mySlot)

    -- Sync physics positions from server
    if gs._serverPuck then
        physics.puck.pos.x = gs._serverPuck.x
        physics.puck.pos.y = gs._serverPuck.y
        physics.puck.vel.x = gs._serverPuck.vx
        physics.puck.vel.y = gs._serverPuck.vy
    end
    if gs._serverPlayer then
        physics.player.pos.x = gs._serverPlayer.x
        physics.player.pos.y = gs._serverPlayer.y
    end
    if gs._serverAI then
        physics.ai.pos.x = gs._serverAI.x
        physics.ai.pos.y = gs._serverAI.y
    end

    -- Apply frozen states from server
    if stateTable.p1fr and stateTable.p1fr > 0 then
        skillState.puckFrozenTimer = stateTable.p1fr
    end
    if stateTable.p2fr and stateTable.p2fr > 0 then
        skillState.aiFrozenTimer = stateTable.p2fr
    end

    -- Update HUD
    HUD.updateScoreDisplay(hudState, gs.playerLives, gs.aiLives)

    -- Check game over
    if gs.current == Config.GAME_STATE.GAME_OVER then
        finishGame()
    end
end

------------------------------------------------------------------------
-- MODE_PVP: Send input to server
------------------------------------------------------------------------
local function sendInputToServer()
    if not netState.connected then return end
    local input = GameState.getLocalInput(physics.player, inputState.useSkillFlag)
    inputState.useSkillFlag = false
    -- TODO(MAKER): Get actual UrhoX connection
    -- local connection = GetSubsystem("Network"):GetServerConnection()
    -- NetworkBridge.writeControls(connection, input.paddleX, input.paddleZ, input.useSkill)
end

------------------------------------------------------------------------
-- Rendering (common to both modes)
------------------------------------------------------------------------
local function renderFrame(dt)
    -- Update juice decay
    Juice.updateJuice(juice, dt)

    -- Sync 3D positions
    TableBuilder.syncPositions(sceneState, physics, juice)

    -- Process sound events
    local soundEvents = Juice.getSoundTriggers(juice)
    SoundEngine.processSoundQueue(soundEvents)

    -- Update HUD
    HUD.updateMessageTimer(hudState, dt)
    HUD.updateGoalFlash(hudState, juice)
    if skillState then
        HUD.updateSkillHUD(hudState, skillState)
        HUD.updateSlowMoOverlay(hudState, skillState)
    end

    -- TODO(MAKER): renderer:Render() is automatic in UrhoX
end

------------------------------------------------------------------------
-- Main client update
------------------------------------------------------------------------
local function clientUpdate(dt)
    -- Cap frame time
    if dt > 0.05 then dt = 0.05 end

    if gs.mode == GameState.MODE.AI then
        -- ── MODE_AI: Full local game ──
        -- Hitstop: skip physics entirely this frame, only render (issue U)
        if juice.hitFreezeFrames > 0 then
            juice.hitFreezeFrames = juice.hitFreezeFrames - 1
        else
            physicsAccumulator = physicsAccumulator + dt
            local physDt = Config.physics.dt
            while physicsAccumulator >= physDt do
                updatePhysicsStepLocal(physDt)
                physicsAccumulator = physicsAccumulator - physDt
            end
        end
    elseif gs.mode == GameState.MODE.PVP then
        -- ── MODE_PVP: Input + rendering only ──
        sendInputToServer()
        -- Physics state comes from server via onServerState()
    end

    -- Render (both modes)
    renderFrame(dt)
end

------------------------------------------------------------------------
-- UI Button handlers
------------------------------------------------------------------------
local function onStartButtonPressed()
    startGame()
end

local function onGeneratorButtonPressed()
    gs.current = Config.GAME_STATE.GENERATOR
    TableBuilder.switchCamera(sceneState, true)
    HUD.showScreen(hudState, "generator")
    -- TODO(MAKER): refresh preview
end

local function onRandomMutatePressed()
    local sides = {0, 3, 4, 5, 6, 8, 10, 12}
    playerDNA = {
        seed         = math.floor(math.random() * 99999),
        sides        = sides[math.random(#sides)],
        sizeTier     = math.random(1, 5),
        symmetryTier = math.random(1, 12),
        patternTier  = math.random(1, 5),
        hue          = math.floor(math.random() * 360),
    }
    -- TODO(MAKER): refresh preview mesh
end

local function onConfirmDNAPressed()
    applyDNA(playerDNA)
    TableBuilder.switchCamera(sceneState, false)
    HUD.showScreen(hudState, "menu")
end

local function onSkillButtonPressed()
    inputState.useSkillFlag = true
end

------------------------------------------------------------------------
-- Entry point
------------------------------------------------------------------------
init()

-- TODO(MAKER): Register UrhoX Update event
-- SubscribeToEvent("Update", function(eventData)
--     local dt = eventData:GetFloat("TimeStep")
--     clientUpdate(dt)
-- end)

-- TODO(MAKER): Register UI button event handlers
-- SubscribeToEvent(startBtn, "Pressed", onStartButtonPressed)
-- SubscribeToEvent(generatorBtn, "Pressed", onGeneratorButtonPressed)
-- SubscribeToEvent(randomBtn, "Pressed", onRandomMutatePressed)
-- SubscribeToEvent(confirmBtn, "Pressed", onConfirmDNAPressed)
-- SubscribeToEvent(skillBtn, "Pressed", onSkillButtonPressed)

-- Export for testing
return {
    clientUpdate           = clientUpdate,
    startGame              = startGame,
    onStartButtonPressed   = onStartButtonPressed,
    onGeneratorButtonPressed = onGeneratorButtonPressed,
    onRandomMutatePressed  = onRandomMutatePressed,
    onConfirmDNAPressed    = onConfirmDNAPressed,
    onSkillButtonPressed   = onSkillButtonPressed,
    onServerState          = onServerState,
    gs                     = gs,
    physics                = physics,
    juice                  = juice,
    netState               = netState,
    inputState             = inputState,
    hudState               = hudState,
    sceneState             = sceneState,
    playerDNA              = playerDNA,
}

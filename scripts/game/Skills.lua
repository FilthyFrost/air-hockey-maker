------------------------------------------------------------------------
-- Skills.lua  --  Skill system: definitions, activation, update, fields
-- Ported from index.html lines 554-1035
-- (SKILL_DEFS, skill state, activateSkill, updateSkill,
--  field effects, fission pucks)
------------------------------------------------------------------------
local M = {}

------------------------------------------------------------------------
-- Skill definitions  (index.html lines 554-563)
-- Indexed by polygon side count. 0 = circle (vortex).
------------------------------------------------------------------------
M.SKILL_DEFS = {
    [0]  = { name = "旋涡场",     icon = "cyclone",     baseCd = 6 },
    [3]  = { name = "急冻射线",   icon = "snowflake",   baseCd = 5 },
    [4]  = { name = "沼泽",       icon = "swamp",       baseCd = 6 },
    [5]  = { name = "裂变",       icon = "fission",     baseCd = 7 },
    [6]  = { name = "蜂巢陷阱",   icon = "honeycomb",   baseCd = 6 },
    [8]  = { name = "时停",       icon = "slowmo",      baseCd = 8 },
    [10] = { name = "冰道",       icon = "ice",         baseCd = 5 },
    [12] = { name = "镜像突袭",   icon = "mirror",      baseCd = 7 },
}

------------------------------------------------------------------------
-- Chaos helpers  (index.html lines 579-580)
-- chaosT lives inside skillState and is set by initSkill.
------------------------------------------------------------------------

--- chaosB(base, range, t) = base + range * t^1.5
function M.chaosB(base, range, t)
    return base + range * math.pow(t, 1.5)
end

--- chaosR(base, range, t) = base + range * t^1.3
function M.chaosR(base, range, t)
    return base + range * math.pow(t, 1.3)
end

------------------------------------------------------------------------
-- Skill state factory  (index.html lines 565-576)
------------------------------------------------------------------------
function M.createSkillState()
    return {
        type            = nil,
        def             = nil,
        cooldown        = 0,
        maxCooldown     = 5,
        active          = false,
        activeTimer     = 0,
        stunTimer       = 0,
        chaosT          = 0,
        state           = {},
        aiFrozenTimer   = 0,
        puckFrozenTimer = 0,
    }
end

------------------------------------------------------------------------
-- initSkill  (index.html line 582)
-- Sets up skill type, chaos parameter, and cooldown based on DNA.
-- Cooldown formula: baseCd * (0.7 + sizeTier * 0.12)
------------------------------------------------------------------------
function M.initSkill(skillState, sides, symmetryTier, sizeTier)
    local s = sides  -- 0 stays 0
    skillState.def         = M.SKILL_DEFS[s] or M.SKILL_DEFS[0]
    skillState.type        = s
    skillState.chaosT      = (symmetryTier - 1) / 11
    skillState.maxCooldown = skillState.def.baseCd * (0.7 + sizeTier * 0.12)
    skillState.cooldown    = 0
    skillState.active      = false
    skillState.activeTimer = 0
    skillState.stunTimer   = 0
    skillState.aiFrozenTimer   = 0
    skillState.puckFrozenTimer = 0
    skillState.state       = {}
end

------------------------------------------------------------------------
-- activateSkill  (index.html line 602)
--
-- Parameters:
--   skillState   table from createSkillState / initSkill
--   player       {pos={x,y}, targetPos={x,y}, prevPos={x,y}, radius}
--   puck         {pos={x,y}, vel={x,y}, radius}
--   config       {tableW, tableL, gameState, PLAYING}
--
-- Returns: list of field-effect spawn requests (may be empty)
------------------------------------------------------------------------
function M.activateSkill(skillState, player, puck, config)
    if skillState.cooldown > 0 or skillState.active or skillState.stunTimer > 0 then
        return {}
    end
    -- Optional game-state guard
    if config and config.gameState and config.PLAYING and config.gameState ~= config.PLAYING then
        return {}
    end

    skillState.cooldown = skillState.maxCooldown
    local t  = skillState.chaosT
    local pk = puck
    local p  = player
    local fieldSpawns = {}   -- caller will convert to actual field effects

    local stype = skillState.type

    if stype == 8 then
        -----------------------------------------------------------
        -- Slow Motion (Za Warudo)  (line 611)
        -----------------------------------------------------------
        skillState.active      = true
        skillState.activeTimer = M.chaosB(1.2, 2.0, t)
        skillState.state = {
            slowFactor    = 0.08,
            storedHits    = 0,
            storedImpulse = { x = 0, y = 0 },
            storedEnergy  = 0,
            maxEnergy     = M.chaosB(25, 35, t),
        }

    elseif stype == 3 then
        -----------------------------------------------------------
        -- Freeze Ray  (line 625)
        -----------------------------------------------------------
        skillState.state.ray = {
            pos        = { x = p.pos.x, y = p.pos.y },
            vel        = { x = 0, y = -(14 + 16 * math.pow(t, 1.2)) },
            bounces    = 0,
            maxBounces = math.floor(1 + 4 * math.pow(t, 1.3)),
            freezeDur  = M.chaosB(0.8, 1.8, t),
            life       = 3.5,
            canHitSelf = math.pow(t, 1.8) > math.random(),
            trail      = {},
        }
        -- Visual spawn request
        fieldSpawns[#fieldSpawns + 1] = {
            type   = "ray",
            pos    = { x = p.pos.x, y = p.pos.y },
            radius = 0.15,
            life   = 3.5,
            data   = {},
        }

    elseif stype == 4 then
        -----------------------------------------------------------
        -- Swamp  (line 638)
        -----------------------------------------------------------
        skillState.active      = true
        skillState.activeTimer = 2.0
        skillState.state = {
            paintCounter = 0,
            slowFactor   = 0.5 - 0.35 * math.pow(t, 1.5),
            zoneDur      = M.chaosR(3, 3, t),
            zoneRadius   = 0.6 + 1.0 * math.pow(t, 1.2),
            selfSlow     = t > 0.4,
        }

    elseif stype == 5 then
        -----------------------------------------------------------
        -- Fission  (line 643)
        -----------------------------------------------------------
        skillState.state.fissionArmed = true
        skillState.state.fissionCount = math.floor(2 + 2 * math.pow(t, 1.5))
        skillState.state.spreadAngle  = (15 + 35 * math.pow(t, 1.3)) * math.pi / 180

    elseif stype == 6 then
        -----------------------------------------------------------
        -- Honeycomb Trap  (line 648)
        -----------------------------------------------------------
        fieldSpawns[#fieldSpawns + 1] = {
            type   = "trap",
            pos    = { x = p.pos.x, y = p.pos.y },
            radius = 1.0 + 0.5 * t,
            life   = 8.0,
            data   = {
                trapBounces   = math.floor(2 + 4 * math.pow(t, 1.3)),
                launchSpeedMul = 1.5 + 1.5 * math.pow(t, 1.5),
                angleDev      = (10 + 50 * math.pow(t, 1.4)) * math.pi / 180,
                captured      = false,
                captureTimer  = 0,
            },
        }

    elseif stype == 0 then
        -----------------------------------------------------------
        -- Vortex  (line 656)
        -----------------------------------------------------------
        skillState.active      = true
        skillState.activeTimer = 2.0
        skillState.state = {
            paintCounter = 0,
            force        = 3 + 12 * math.pow(t, 1.5),
            zoneDur      = 3.0,
            zoneRadius   = 0.8 + 1.2 * math.pow(t, 1.3),
        }

    elseif stype == 10 then
        -----------------------------------------------------------
        -- Ice Trail  (line 661)
        -----------------------------------------------------------
        skillState.active      = true
        skillState.activeTimer = 2.0
        skillState.state = {
            paintCounter = 0,
            speedMul     = 1.3 + 1.2 * math.pow(t, 1.5),
            zoneDur      = M.chaosR(3, 4, t),
            zoneRadius   = 0.5 + 1.0 * math.pow(t, 1.3),
        }

    elseif stype == 12 then
        -----------------------------------------------------------
        -- Mirror Rush  (line 666)
        -----------------------------------------------------------
        skillState.active      = true
        skillState.activeTimer = M.chaosB(0.8, 1.2, t)
        local offsetX = (math.random() - 0.5) * 2 * 2.5 * math.pow(t, 1.5)
        skillState.state = {
            origPos    = { x = p.pos.x, y = p.pos.y },
            origTarget = { x = p.targetPos.x, y = p.targetPos.y },
            stunDur    = 0.3,
        }
        -- Teleport player to mirror Y
        p.pos.x      = p.pos.x + offsetX
        p.pos.y      = -p.pos.y
        p.targetPos.x = p.pos.x
        p.targetPos.y = p.pos.y
        p.prevPos.x   = p.pos.x
        p.prevPos.y   = p.pos.y
    end

    return fieldSpawns
end

------------------------------------------------------------------------
-- updateSkill  (index.html line 683)
--
-- Per-frame skill update. Handles cooldown, stun, active timer,
-- per-skill painting, freeze ray movement & hits, skill expiration.
--
-- Parameters:
--   skillState   table
--   dt           delta time (seconds)
--   player       paddle table
--   puck         puck table
--   ai           ai paddle table
--   config       {tableW, tableL}
--
-- Returns: list of field-effect spawn requests (may be empty)
------------------------------------------------------------------------
function M.updateSkill(skillState, dt, player, puck, ai, config)
    local p  = player
    local pk = puck
    local a  = ai
    local fieldSpawns = {}

    -- Cooldown tick
    if skillState.cooldown > 0 then
        skillState.cooldown = math.max(0, skillState.cooldown - dt)
    end

    -- Stun tick
    if skillState.stunTimer > 0 then
        skillState.stunTimer = skillState.stunTimer - dt
        return fieldSpawns   -- player cannot act during stun
    end

    -- AI frozen timer
    if skillState.aiFrozenTimer > 0 then
        skillState.aiFrozenTimer = skillState.aiFrozenTimer - dt
    end
    -- Puck frozen timer
    if skillState.puckFrozenTimer > 0 then
        skillState.puckFrozenTimer = skillState.puckFrozenTimer - dt
    end

    -- Early out if nothing active
    if not skillState.active
        and not skillState.state.ray
        and not skillState.state.fissionArmed then
        return fieldSpawns
    end

    -- Active timer expiration
    if skillState.active then
        skillState.activeTimer = skillState.activeTimer - dt
        if skillState.activeTimer <= 0 then
            skillState.active = false
            local stype = skillState.type

            if stype == 8 then
                ---------------------------------------------------
                -- Slow-Mo ended: release stored energy  (line 711)
                ---------------------------------------------------
                local st = skillState.state
                if st.storedEnergy and st.storedEnergy > 2 then
                    local imp = st.storedImpulse or { x = 0, y = 0 }
                    local impLen = math.sqrt(imp.x * imp.x + imp.y * imp.y)
                    local dirX, dirY
                    if impLen > 0.1 then
                        dirX = imp.x / impLen
                        dirY = imp.y / impLen
                    else
                        dirX = 0
                        dirY = -1
                    end
                    local releaseSpeed = math.min(st.storedEnergy, st.maxEnergy or 60)
                    pk.vel.x = pk.vel.x + dirX * releaseSpeed
                    pk.vel.y = pk.vel.y + dirY * releaseSpeed
                    -- TODO(MAKER): clampPuckSpeed, shake, SFX
                end
                skillState.state = {}

            elseif stype == 12 then
                ---------------------------------------------------
                -- Mirror Rush ended: return player  (line 727)
                ---------------------------------------------------
                local st = skillState.state
                if st.origPos then
                    p.pos.x      = st.origPos.x
                    p.pos.y      = st.origPos.y
                    p.targetPos.x = st.origTarget.x
                    p.targetPos.y = st.origTarget.y
                    p.prevPos.x   = p.pos.x
                    p.prevPos.y   = p.pos.y
                end
                skillState.stunTimer = (skillState.state.stunDur or 0.3)
                skillState.state = {}

            else
                skillState.state = {}
            end

            return fieldSpawns
        end
    end

    -- Per-skill per-frame update  (index.html line 743)
    local stype = skillState.type

    if stype == 4 and skillState.active then
        -----------------------------------------------------------
        -- Swamp painting: drop zone every 4 frames  (line 747)
        -----------------------------------------------------------
        skillState.state.paintCounter = (skillState.state.paintCounter or 0) + 1
        if skillState.state.paintCounter % 4 == 0 then
            fieldSpawns[#fieldSpawns + 1] = {
                type   = "swamp",
                pos    = { x = p.pos.x, y = p.pos.y },
                radius = skillState.state.zoneRadius,
                life   = skillState.state.zoneDur,
                data   = {
                    slowFactor = skillState.state.slowFactor,
                    selfSlow   = skillState.state.selfSlow,
                },
            }
        end

    elseif stype == 0 and skillState.active then
        -----------------------------------------------------------
        -- Vortex painting  (line 754)
        -----------------------------------------------------------
        skillState.state.paintCounter = (skillState.state.paintCounter or 0) + 1
        if skillState.state.paintCounter % 4 == 0 then
            fieldSpawns[#fieldSpawns + 1] = {
                type   = "vortex",
                pos    = { x = p.pos.x, y = p.pos.y },
                radius = skillState.state.zoneRadius,
                life   = skillState.state.zoneDur,
                data   = { force = skillState.state.force },
            }
        end

    elseif stype == 10 and skillState.active then
        -----------------------------------------------------------
        -- Ice Trail: follows puck  (line 762)
        -----------------------------------------------------------
        skillState.state.paintCounter = (skillState.state.paintCounter or 0) + 1
        if skillState.state.paintCounter % 4 == 0 then
            fieldSpawns[#fieldSpawns + 1] = {
                type   = "ice",
                pos    = { x = pk.pos.x, y = pk.pos.y },
                radius = skillState.state.zoneRadius,
                life   = skillState.state.zoneDur,
                data   = { speedMul = skillState.state.speedMul },
            }
        end

    elseif stype == 12 and skillState.active then
        -----------------------------------------------------------
        -- Mirror Rush: expand Y bounds  (line 771)
        -----------------------------------------------------------
        local minY = -8.65
        local maxY = 9.0 - (p.radius or 0.8)
        p.targetPos.y = math.max(minY, math.min(maxY, p.targetPos.y))
    end

    -- Freeze ray update  (index.html line 776)
    if skillState.state.ray then
        local ray = skillState.state.ray
        ray.life = ray.life - dt
        ray.pos.x = ray.pos.x + ray.vel.x * dt
        ray.pos.y = ray.pos.y + ray.vel.y * dt

        -- Wall bounces
        local halfW = (config.tableW or 10) / 2 - 0.1
        local halfL = (config.tableL or 20) / 2 - 0.1

        if math.abs(ray.pos.x) > halfW then
            ray.vel.x = -ray.vel.x
            ray.pos.x = (ray.pos.x > 0 and 1 or -1) * halfW
            ray.bounces = ray.bounces + 1
        end
        if math.abs(ray.pos.y) > halfL then
            ray.vel.y = -ray.vel.y
            ray.pos.y = (ray.pos.y > 0 and 1 or -1) * halfL
            ray.bounces = ray.bounces + 1
        end

        -- Hit AI paddle
        if a then
            local dx = a.pos.x - ray.pos.x
            local dy = a.pos.y - ray.pos.y
            local dist = math.sqrt(dx * dx + dy * dy)
            if dist < (a.radius or 0.8) + 0.3 then
                skillState.aiFrozenTimer = ray.freezeDur
                ray.life = 0
                -- TODO(MAKER): shake, SFX, particles
            end
        end

        -- Hit puck
        do
            local dx = pk.pos.x - ray.pos.x
            local dy = pk.pos.y - ray.pos.y
            local dist = math.sqrt(dx * dx + dy * dy)
            if dist < (pk.radius or 0.6) + 0.2 then
                skillState.puckFrozenTimer = ray.freezeDur * 0.8
                pk.vel.x = 0
                pk.vel.y = 0
                ray.life = 0
                -- TODO(MAKER): shake, SFX, particles
            end
        end

        -- Hit self (high chaos)
        if ray.canHitSelf and ray.bounces > 0 then
            local dx = p.pos.x - ray.pos.x
            local dy = p.pos.y - ray.pos.y
            local dist = math.sqrt(dx * dx + dy * dy)
            if dist < (p.radius or 0.8) + 0.3 then
                skillState.stunTimer = ray.freezeDur * 0.6
                ray.life = 0
                -- TODO(MAKER): shake, SFX
            end
        end

        -- Expire ray
        if ray.life <= 0 or ray.bounces > ray.maxBounces then
            skillState.state.ray = nil
        end
    end

    return fieldSpawns
end

------------------------------------------------------------------------
-- Field Effects  (index.html lines 823-960)
------------------------------------------------------------------------
local FIELD_EFFECT_MAX = 40

--- Create a field effect table.
-- In UrhoX the visual mesh is handled by the rendering layer;
-- this module only tracks the logical state.
function M.createFieldEffect(ftype, pos, radius, life, data)
    return {
        type    = ftype,
        pos     = { x = pos.x, y = pos.y },
        radius  = radius,
        life    = life,
        maxLife = life,
        data    = data or {},
    }
end

--- Update all field effects and apply zone logic to puck / player.
--
-- Parameters:
--   effects  array of field effect tables (mutated in place; expired removed)
--   dt       delta time
--   puck     puck table  {pos, vel, radius}
--   player   player paddle table {pos, vel}
--   config   {tableW, tableL, maxPuckSpeed}
--
-- Returns: nothing (mutates effects, puck, player in place)
function M.updateFieldEffects(effects, dt, puck, player, config)
    local pk = puck
    local p  = player

    -- Per-frame single-application flags (prevent cumulative zone stacking)
    local applied = { swamp = false, ice = false, vortex = false }
    local appliedData = {}

    -- Iterate backwards for safe removal
    local i = #effects
    while i >= 1 do
        local fx = effects[i]
        fx.life = fx.life - dt

        -- Ray visual sync is handled externally

        -- Puck interaction: mark zones (apply ONCE after full loop)
        if puck then
            local dx = pk.pos.x - fx.pos.x
            local dy = pk.pos.y - fx.pos.y
            local distPuck = math.sqrt(dx * dx + dy * dy)

            if distPuck < fx.radius then
                if fx.type == "swamp" and not applied.swamp then
                    applied.swamp = true
                    appliedData.swampFactor   = fx.data.slowFactor
                    appliedData.swampSelfSlow = fx.data.selfSlow

                elseif fx.type == "ice" and not applied.ice then
                    applied.ice = true
                    appliedData.iceMul = fx.data.speedMul

                elseif fx.type == "vortex" and not applied.vortex then
                    applied.vortex = true
                    appliedData.vortexForce  = fx.data.force
                    appliedData.vortexCenter = { x = fx.pos.x, y = fx.pos.y }

                elseif fx.type == "trap" and not fx.data.captured then
                    fx.data.captured     = true
                    fx.data.captureTimer = 0.3 + 0.2 * (fx.data.trapBounces or 2)
                    fx.data.capturedVel  = { x = pk.vel.x, y = pk.vel.y }
                    pk.vel.x = 0
                    pk.vel.y = 0
                    pk.pos.x = fx.pos.x
                    pk.pos.y = fx.pos.y
                end
            end
        end

        -- Trap capture countdown
        if fx.type == "trap" and fx.data.captured then
            fx.data.captureTimer = fx.data.captureTimer - dt
            -- Vibrate puck in trap
            pk.pos.x = fx.pos.x + (math.random() - 0.5) * 0.3
            pk.pos.y = fx.pos.y + (math.random() - 0.5) * 0.3
            pk.vel.x = 0
            pk.vel.y = 0
            if fx.data.captureTimer <= 0 then
                -- Launch!
                local cv = fx.data.capturedVel or { x = 0, y = -5 }
                local baseAngle = math.atan2(cv.y, cv.x)
                local angleDev  = fx.data.angleDev or 0.2
                local launchAngle = baseAngle + (math.random() - 0.5) * 2 * angleDev
                local speed = math.sqrt(cv.x * cv.x + cv.y * cv.y) * (fx.data.launchSpeedMul or 2)
                pk.vel.x = math.cos(launchAngle) * speed
                pk.vel.y = math.sin(launchAngle) * speed
                -- TODO(MAKER): clampPuckSpeed, shake, SFX
                fx.life = 0
            end
        end

        -- Expire
        if fx.life <= 0 then
            table.remove(effects, i)
        end

        i = i - 1
    end

    -- Apply zone effects ONCE per frame  (index.html line 932)
    if applied.swamp and puck then
        local minSpeed = 1.2
        local currentSpeed = math.sqrt(pk.vel.x * pk.vel.x + pk.vel.y * pk.vel.y)
        if currentSpeed > minSpeed then
            local dragPerStep = 1 - (1 - (appliedData.swampFactor or 0.5)) * 0.08
            local factor = math.max(minSpeed / currentSpeed, dragPerStep)
            pk.vel.x = pk.vel.x * factor
            pk.vel.y = pk.vel.y * factor
        end
        if appliedData.swampSelfSlow and p then
            local dx = p.pos.x - pk.pos.x
            local dy = p.pos.y - pk.pos.y
            local distPlayer = math.sqrt(dx * dx + dy * dy)
            if distPlayer < 3 and p.vel then
                p.vel.x = (p.vel.x or 0) * 0.85
                p.vel.y = (p.vel.y or 0) * 0.85
            end
        end
    end

    if applied.ice and puck then
        local maxBoostPerFrame = 1 + ((appliedData.iceMul or 1.3) - 1) * dt * 2
        local mul = math.min(maxBoostPerFrame, appliedData.iceMul or 1.3)
        pk.vel.x = pk.vel.x * mul
        pk.vel.y = pk.vel.y * mul
        -- TODO(MAKER): clampPuckSpeed
    end

    if applied.vortex and puck then
        local cx = appliedData.vortexCenter.x
        local cy = appliedData.vortexCenter.y
        local toPuckX = pk.pos.x - cx
        local toPuckY = pk.pos.y - cy
        local lenSq = toPuckX * toPuckX + toPuckY * toPuckY
        if lenSq > 0.01 then
            local len = math.sqrt(lenSq)
            -- Perpendicular force (rotate 90 degrees)
            local perpX = -toPuckY / len
            local perpY =  toPuckX / len
            local force = (appliedData.vortexForce or 5) * dt
            pk.vel.x = pk.vel.x + perpX * force
            pk.vel.y = pk.vel.y + perpY * force
            -- TODO(MAKER): clampPuckSpeed
        end
    end

    -- Cap total effects
    while #effects > FIELD_EFFECT_MAX do
        table.remove(effects, 1)
    end
end

------------------------------------------------------------------------
-- Fission Pucks  (index.html lines 971-1035)
------------------------------------------------------------------------
local FISSION_MAX = 4

--- Spawn fission pucks from a main puck hit.
--
-- Parameters:
--   fissionList   array of existing fission puck tables (mutated)
--   mainVel       {x, y} velocity of main puck at hit
--   count         number of total pucks (2-4); count-1 new pucks created
--   spreadAngle   spread angle in radians
--   puckPos       {x, y} position of main puck
--   puckRadius    radius of main puck
--
-- Returns: nothing (mutates fissionList)
function M.spawnFissionPucks(fissionList, mainVel, count, spreadAngle, puckPos, puckRadius)
    local baseAngle = math.atan2(mainVel.y, mainVel.x)
    local speed = math.sqrt(mainVel.x * mainVel.x + mainVel.y * mainVel.y)

    for i = 1, count - 1 do
        if #fissionList >= FISSION_MAX then break end

        local offset = (i) * spreadAngle / count * (i % 2 == 0 and 1 or -1)
        local angle  = baseAngle + offset
        local spd    = speed * (0.7 + math.random() * 0.3)
        local radius = (puckRadius or 0.6) * 0.9

        fissionList[#fissionList + 1] = {
            pos    = { x = puckPos.x, y = puckPos.y },
            vel    = { x = math.cos(angle) * spd, y = math.sin(angle) * spd },
            life   = 4.0,
            radius = radius,
        }
    end
end

--- Update fission pucks: movement, wall bounce, goal check, expiry.
--
-- Parameters:
--   fissionList   array of fission puck tables (mutated)
--   dt            delta time
--   config        {tableW, tableL, goalWidth, linearDrag}
--
-- Returns: array of goal events {side="player"|"ai"} (may be empty)
function M.updateFissionPucks(fissionList, dt, config)
    local goalEvents = {}
    local linearDrag = (config and config.linearDrag) or 0.012
    local tableW     = (config and config.tableW) or 10
    local tableL     = (config and config.tableL) or 20
    local goalWidth  = (config and config.goalWidth) or 3.6

    local i = #fissionList
    while i >= 1 do
        local fp = fissionList[i]
        fp.life = fp.life - dt

        -- Move
        fp.pos.x = fp.pos.x + fp.vel.x * dt
        fp.pos.y = fp.pos.y + fp.vel.y * dt

        -- Drag
        local drag = math.exp(-linearDrag * dt)
        fp.vel.x = fp.vel.x * drag
        fp.vel.y = fp.vel.y * drag

        -- Wall bounce (X)
        local xLim = tableW / 2 - fp.radius
        if math.abs(fp.pos.x) > xLim then
            fp.vel.x = -fp.vel.x
            fp.pos.x = (fp.pos.x > 0 and 1 or -1) * xLim
        end

        -- Wall / goal check (Y)
        local yLim = tableL / 2 - fp.radius
        if math.abs(fp.pos.y) > yLim then
            if math.abs(fp.pos.x) < goalWidth / 2 then
                -- Scored!
                local isPlayerGoal = fp.pos.y < 0
                goalEvents[#goalEvents + 1] = {
                    side = isPlayerGoal and "ai" or "player",
                }
                fp.life = 0
            else
                fp.vel.y = -fp.vel.y
                fp.pos.y = (fp.pos.y > 0 and 1 or -1) * yLim
            end
        end

        -- Expire
        if fp.life <= 0 then
            table.remove(fissionList, i)
        end

        i = i - 1
    end

    return goalEvents
end

------------------------------------------------------------------------
-- Helper: check if slow-mo is active (for physics layer)
------------------------------------------------------------------------
function M.isSlowMo(skillState)
    return skillState.active and skillState.type == 8
end

function M.getSlowFactor(skillState)
    if M.isSlowMo(skillState) then
        return skillState.state.slowFactor or 0.08
    end
    return 1.0
end

------------------------------------------------------------------------
-- Helper: record a hit during slow-mo (called from collision resolver)
------------------------------------------------------------------------
function M.recordSlowMoHit(skillState, impulse, normalX, normalY)
    if not M.isSlowMo(skillState) then return end
    local st = skillState.state
    st.storedHits    = (st.storedHits or 0) + 1
    st.storedImpulse = st.storedImpulse or { x = 0, y = 0 }
    st.storedImpulse.x = st.storedImpulse.x + (normalX or 0) * (impulse or 0)
    st.storedImpulse.y = st.storedImpulse.y + (normalY or 0) * (impulse or 0)
    st.storedEnergy  = (st.storedEnergy or 0) + (impulse or 0) * 1.2
end

return M

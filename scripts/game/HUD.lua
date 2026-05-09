------------------------------------------------------------------------
-- HUD.lua  --  UI system for Air Hockey
-- Documents all UI screens and provides stub functions for UrhoX/
-- TapTap Maker Yoga Flexbox layout.  All rendering is TODO(MAKER).
--
-- Ported from index.html: main menu, DNA generator UI, game HUD,
-- skill cooldown indicator, stats modal, message overlay, goal flash.
------------------------------------------------------------------------
local M = {}

local Config = require("game.Config")

------------------------------------------------------------------------
-- UI SCREEN REFERENCE
------------------------------------------------------------------------
-- The original HTML/CSS UI has these screens/layers:
--
-- 1. MAIN MENU (#main-menu, z-index=50)
--    - Title: "AIR HOCKEY"
--    - Subtitle: "3D Mutant Edition"
--    - Button: Start Game (btn-primary, red)
--    - Button: DNA Generator (btn-secondary, pink)
--    Background: radial gradient with red accent
--
-- 2. DNA GENERATOR (#generator-ui)
--    - Header: mutation name + paint name
--    - Actions bar (bottom):
--      - Info button (btn-icon, shows stats modal)
--      - Random Mutate button (btn-rnd, blue)
--      - Confirm button (btn-conf, green)
--
-- 3. STATS MODAL (#stats-modal, z-index=60)
--    - Panel with 5 stat bars:
--      - Speed (blue #38bdf8)
--      - Defense (purple #a78bfa)
--      - Control (green #34d399)
--      - Threat (red/pink #fb7185)
--      - Risk (yellow #fbbf24)
--    - Close button
--
-- 4. GAME HUD (#hud)
--    - Top: AI score (left-aligned)
--    - Bottom: Player score (right-aligned)
--    - Score font: monospace, clamp(2.2rem, 11vw, 3.4rem)
--    - Color: rgba(255, 255, 255, 0.58)
--
-- 5. SKILL HUD (#skill-hud)
--    - Circular button (64x64px) with icon
--    - SVG cooldown ring (stroke-dashoffset animation)
--    - Skill name label below
--    - States: ready (blue glow pulse), on-cooldown (dim),
--              active-skill (red glow)
--
-- 6. MESSAGE OVERLAY (#message-overlay)
--    - Centered text: "GOAL!", "LOST!", "YOU WIN", "GAME OVER"
--    - Font: clamp(2rem, 12vw, 3.4rem), bold
--    - Fades in/out with opacity transition
--
-- 7. GOAL FLASH (#goal-flash)
--    - Full-screen white overlay, opacity controlled by juice.goalFlash
--
-- 8. TIME STOP OVERLAY (#time-stop-overlay)
--    - Full-screen blue tint during slow-mo skill
--    - Opacity controlled by stored hit count
------------------------------------------------------------------------

------------------------------------------------------------------------
-- createHUDState()  ->  fresh HUD state table
------------------------------------------------------------------------
---@return table hudState  mutable HUD state record
function M.createHUDState()
    return {
        currentScreen  = "menu",   -- "menu", "generator", "playing", "gameover"
        messageText    = "",
        messageTimer   = 0,
        skillIcon      = "",
        skillName      = "",
        -- Stat bar values (0..100)
        stats = {
            speed   = 50,
            defense = 50,
            control = 50,
            threat  = 50,
            risk    = 50,
        },
    }
end

------------------------------------------------------------------------
-- updateScoreDisplay(hudState, playerLives, aiLives)
-- Updates the score display.
------------------------------------------------------------------------
---@param hudState    table   from createHUDState()
---@param playerLives number  player remaining lives
---@param aiLives     number  AI remaining lives
function M.updateScoreDisplay(hudState, playerLives, aiLives)
    -- TODO(MAKER): Update UrhoX UI elements using Yoga Flexbox layout
    -- Example:
    --   local aiScoreText = ui:GetChild("ai-score", true)
    --   if aiScoreText then
    --       aiScoreText.text = tostring(aiLives)
    --   end
    --   local playerScoreText = ui:GetChild("player-score", true)
    --   if playerScoreText then
    --       playerScoreText.text = tostring(playerLives)
    --   end
    _ = hudState
    _ = playerLives
    _ = aiLives
end

------------------------------------------------------------------------
-- updateSkillHUD(hudState, skillState)
-- Updates the skill button appearance and cooldown ring.
------------------------------------------------------------------------
---@param hudState   table  from createHUDState()
---@param skillState table  skill runtime state
function M.updateSkillHUD(hudState, skillState)
    -- TODO(MAKER): Update UrhoX UI elements
    -- Cooldown ring: stroke-dashoffset = 207.3 * (1 - cdRatio)
    -- Button state class:
    --   active -> "active-skill" (red glow)
    --   cooldown > 0 -> "on-cooldown" (dim)
    --   else -> "ready" (blue glow pulse)
    --
    -- Example:
    --   local cdRatio = skillState.maxCooldown > 0
    --       and skillState.cooldown / skillState.maxCooldown or 0
    --   local btn = ui:GetChild("skill-btn", true)
    --   if skillState.active then
    --       btn:SetStyle("active-skill")
    --   elseif skillState.cooldown > 0 then
    --       btn:SetStyle("on-cooldown")
    --   else
    --       btn:SetStyle("ready")
    --   end
    _ = hudState
    _ = skillState
end

------------------------------------------------------------------------
-- showMessage(hudState, text, duration)
-- Shows a centered message overlay that auto-hides.
------------------------------------------------------------------------
---@param hudState table   from createHUDState()
---@param text     string  message text
---@param duration number  display duration in seconds (default 0.72)
function M.showMessage(hudState, text, duration)
    hudState.messageText  = text
    hudState.messageTimer = duration or 0.72
    -- TODO(MAKER): Set message overlay text and make visible
    -- Example:
    --   local overlay = ui:GetChild("message-overlay", true)
    --   if overlay then
    --       overlay.text = text
    --       overlay.visible = true
    --       overlay:SetOpacity(1.0)
    --   end
end

------------------------------------------------------------------------
-- hideMessage(hudState)
-- Hides the message overlay.
------------------------------------------------------------------------
---@param hudState table  from createHUDState()
function M.hideMessage(hudState)
    hudState.messageText  = ""
    hudState.messageTimer = 0
    -- TODO(MAKER): Hide message overlay
    -- overlay:SetOpacity(0)
end

------------------------------------------------------------------------
-- updateMessageTimer(hudState, dt)
-- Counts down the message timer and hides when expired.
------------------------------------------------------------------------
---@param hudState table  from createHUDState()
---@param dt       number frame delta time
function M.updateMessageTimer(hudState, dt)
    if hudState.messageTimer > 0 then
        hudState.messageTimer = hudState.messageTimer - dt
        if hudState.messageTimer <= 0 then
            M.hideMessage(hudState)
        end
    end
end

------------------------------------------------------------------------
-- showScreen(hudState, screen)
-- Transitions to a UI screen.
------------------------------------------------------------------------
---@param hudState table   from createHUDState()
---@param screen   string  "menu", "generator", "playing", "gameover"
function M.showScreen(hudState, screen)
    hudState.currentScreen = screen
    -- TODO(MAKER): Show/hide appropriate UrhoX UI panels
    -- if screen == "menu" then
    --     ui:GetChild("main-menu"):SetVisible(true)
    --     ui:GetChild("generator-ui"):SetVisible(false)
    --     ui:GetChild("hud"):SetVisible(false)
    --     ui:GetChild("skill-hud"):SetVisible(false)
    -- elseif screen == "generator" then
    --     ui:GetChild("main-menu"):SetVisible(false)
    --     ui:GetChild("generator-ui"):SetVisible(true)
    -- elseif screen == "playing" then
    --     ui:GetChild("main-menu"):SetVisible(false)
    --     ui:GetChild("generator-ui"):SetVisible(false)
    --     ui:GetChild("hud"):SetVisible(true)
    --     ui:GetChild("skill-hud"):SetVisible(true)
    -- elseif screen == "gameover" then
    --     -- Show game over message, then transition to menu
    -- end
end

------------------------------------------------------------------------
-- updateStats(hudState, stats)
-- Updates the DNA stats display (for generator screen).
------------------------------------------------------------------------
---@param hudState table  from createHUDState()
---@param stats    table  {moveSpeed, defenseCoverage, control, angleThreat, selfRisk}
function M.updateStats(hudState, stats)
    hudState.stats.speed   = math.max(0, math.min(100, stats.moveSpeed or 50))
    hudState.stats.defense = math.max(0, math.min(100, stats.defenseCoverage or 50))
    hudState.stats.control = math.max(0, math.min(100, stats.control or 50))
    hudState.stats.threat  = math.max(0, math.min(100, stats.angleThreat or 50))
    hudState.stats.risk    = math.max(0, math.min(100, stats.selfRisk or 50))
    -- TODO(MAKER): Update stat bar widths and numeric displays
    -- for key, value in pairs(hudState.stats) do
    --     local bar = ui:GetChild("bar-" .. key, true)
    --     bar:SetWidth(value .. "%")
    --     local num = ui:GetChild("num-" .. key, true)
    --     num.text = tostring(value)
    -- end
end

------------------------------------------------------------------------
-- updateGoalFlash(hudState, juice)
-- Updates the goal flash overlay opacity from juice state.
------------------------------------------------------------------------
---@param hudState table  from createHUDState()
---@param juice    table  juice-state
function M.updateGoalFlash(hudState, juice)
    -- TODO(MAKER): Set goal flash overlay opacity
    -- local flash = ui:GetChild("goal-flash", true)
    -- if juice.goalFlash > 0.01 then
    --     flash:SetOpacity(juice.goalFlash * 0.6)
    -- else
    --     flash:SetOpacity(0)
    -- end
    _ = hudState
    _ = juice
end

------------------------------------------------------------------------
-- updateSlowMoOverlay(hudState, skillState)
-- Updates the slow-mo visual overlay during time-stop skill.
------------------------------------------------------------------------
---@param hudState   table  from createHUDState()
---@param skillState table  skill runtime state
function M.updateSlowMoOverlay(hudState, skillState)
    -- TODO(MAKER): Show/hide blue tint overlay
    -- local isSlowMo = skillState.active and skillState.type == 8
    -- if isSlowMo then
    --     local hits = skillState.state.storedHits or 0
    --     local glow = math.min(0.4, 0.1 + hits * 0.06)
    --     overlay:SetOpacity(glow)
    -- else
    --     overlay:SetOpacity(0)
    -- end
    _ = hudState
    _ = skillState
end

------------------------------------------------------------------------
-- setupUI(hudState)
-- Creates the complete UI hierarchy using Yoga Flexbox layout.
------------------------------------------------------------------------
---@param hudState table  from createHUDState()
function M.setupUI(hudState)
    -- TODO(MAKER): Build complete UrhoX UI using Yoga Flexbox
    -- This should create all screens documented in the UI SCREEN
    -- REFERENCE section above.
    --
    -- Key elements to create:
    -- 1. Main menu with title, subtitle, two buttons
    -- 2. Generator UI with header, action bar (3 buttons)
    -- 3. Stats modal with 5 stat bars
    -- 4. Game HUD with score displays
    -- 5. Skill button with cooldown ring
    -- 6. Message overlay
    -- 7. Goal flash overlay
    -- 8. Slow-mo overlay
    --
    -- Use Yoga Flexbox layout properties:
    --   flexDirection, justifyContent, alignItems, padding, margin, etc.
    _ = hudState
end

return M

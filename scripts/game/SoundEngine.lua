------------------------------------------------------------------------
-- SoundEngine.lua  --  Sound effects for Air Hockey
-- Documents all sound types with descriptions and provides stub
-- functions for UrhoX/TapTap Maker audio.  All playback is TODO(MAKER).
--
-- The original JS used Web Audio API oscillators and noise buffers to
-- synthesise sounds in real-time.  The MAKER port should use UrhoX
-- audio playback with pre-generated sound files or UrhoX audio API.
------------------------------------------------------------------------
local M = {}

------------------------------------------------------------------------
-- SOUND TYPE REFERENCE
------------------------------------------------------------------------
-- All sounds from the original JS SFX module:
--
-- 1. PADDLE HIT (shape-specific)
--    Triggered on puck-paddle collision with impulse > 0.5.
--    Sound varies by paddle shape (sides) and symmetry tier:
--
--    a) Circle/polygon (sides=0 or sides>4, symTier<=7):
--       - Noise burst (bandpass 1800-4200Hz) + triangle oscillator
--       - Base freq: 220 + intensity*280 Hz
--       - Duration: 0.06-0.09s (noise), 0.1s (tone)
--       - Optional sub-bass (80Hz sine) on strong hits
--
--    b) Triangle (sides=3, symTier<=7):
--       - Metallic ding: two sine oscillators (1200-1800Hz, 2400-2800Hz)
--       - Short noise burst (5000Hz bandpass)
--       - Optional sub-bass on strong hits
--
--    c) Square (sides=4, symTier<=7):
--       - Heavy thud: sine 100-160Hz dropping to 40Hz
--       - Triangle sub-bass 60Hz dropping to 30Hz
--       - Noise burst (800Hz bandpass)
--
--    d) High asymmetry (symTier>7, any shape):
--       Random selection from 4 silly sounds:
--       - Rubber duck quack: square wave 800->300Hz + 600->200Hz
--       - Spring boing: sine 200->1200Hz + 150->900Hz
--       - Glass shatter: high noise (6000-8000Hz) + sine 2000->800Hz
--       - Cartoon bonk: triangle 600->100Hz + square 1200->400Hz + noise
--
-- 2. WALL HIT
--    Triggered on puck-wall bounce.
--    - Single sine oscillator 600-1000Hz dropping to 200Hz
--    - Volume: 0.08-0.3 based on impact speed
--    - Duration: 0.05s
--
-- 3. GOAL
--    Triggered when puck enters a goal.
--    - Player goal (scored): ascending arpeggio 440-554-659-880Hz
--      Volume 0.3, gap 0.08s between notes, sine waves
--    - AI goal (lost): descending arpeggio 440-370-311-220Hz
--      Volume 0.25, gap 0.1s between notes, sine waves
--    - Each note: 0.25s with fast attack (0.02s) and exponential decay
------------------------------------------------------------------------

------------------------------------------------------------------------
-- playPaddleHit(intensity, sides, symmetryTier)
-- Plays a shape-specific paddle hit sound.
------------------------------------------------------------------------
---@param intensity    number  0..1 normalised collision strength
---@param sides        number  paddle polygon sides (0=circle, 3, 4, 5, etc.)
---@param symmetryTier number  symmetry tier 1..12
function M.playPaddleHit(intensity, sides, symmetryTier)
    -- TODO(MAKER): Play paddle hit sound using UrhoX audio
    --
    -- Option A: Pre-generated sound files
    --   Select a sound file based on sides and symmetryTier:
    --   - "Sounds/hit_circle.wav" for sides=0 or sides>4
    --   - "Sounds/hit_triangle.wav" for sides=3
    --   - "Sounds/hit_square.wav" for sides=4
    --   - "Sounds/hit_silly_N.wav" for symmetryTier>7
    --   Set volume based on intensity (0.15 + intensity * 0.6)
    --   Set pitch variation based on intensity
    --
    -- Option B: UrhoX Audio API with oscillators
    --   Use SoundSource3D component with programmatic waveforms
    --
    -- Example (pre-generated):
    --   local sound = cache:GetResource("Sound", soundFile)
    --   local source = node:GetOrCreateComponent("SoundSource")
    --   source:SetGain(clamp(0.15 + intensity * 0.6, 0.15, 0.75))
    --   source:Play(sound)

    _ = intensity
    _ = sides
    _ = symmetryTier
end

------------------------------------------------------------------------
-- playWallHit(intensity)
-- Plays a wall bounce sound.
------------------------------------------------------------------------
---@param intensity number  0..1 normalised impact speed
function M.playWallHit(intensity)
    -- TODO(MAKER): Play wall hit sound
    -- Volume: 0.08 + intensity * 0.25, clamped to 0.08..0.3
    -- Pitch varies with intensity
    --
    -- Example:
    --   local sound = cache:GetResource("Sound", "Sounds/wall_hit.wav")
    --   local source = node:GetOrCreateComponent("SoundSource")
    --   source:SetGain(clamp(0.08 + intensity * 0.25, 0.08, 0.3))
    --   source:Play(sound)

    _ = intensity
end

------------------------------------------------------------------------
-- playGoal(isPlayerGoal)
-- Plays a goal scored sound.
------------------------------------------------------------------------
---@param isPlayerGoal boolean  true if the player scored
function M.playGoal(isPlayerGoal)
    -- TODO(MAKER): Play goal sound
    --
    -- Player goal: ascending arpeggio (celebratory)
    --   Notes: 440, 554, 659, 880 Hz
    --   Gap: 0.08s, Volume: 0.3
    --
    -- AI goal: descending arpeggio (sad)
    --   Notes: 440, 370, 311, 220 Hz
    --   Gap: 0.1s, Volume: 0.25
    --
    -- Example:
    --   local soundFile = isPlayerGoal
    --       and "Sounds/goal_player.wav"
    --       or  "Sounds/goal_ai.wav"
    --   local sound = cache:GetResource("Sound", soundFile)
    --   local source = node:GetOrCreateComponent("SoundSource")
    --   source:SetGain(isPlayerGoal and 0.3 or 0.25)
    --   source:Play(sound)

    _ = isPlayerGoal
end

------------------------------------------------------------------------
-- processSoundQueue(soundEvents)
-- Processes a list of sound events from Juice.getSoundTriggers().
------------------------------------------------------------------------
---@param soundEvents table  list of {type, ...} sound event tables
function M.processSoundQueue(soundEvents)
    for _, event in ipairs(soundEvents) do
        if event.type == "paddleHit" then
            M.playPaddleHit(event.intensity, event.sides, event.symTier)
        elseif event.type == "wallHit" then
            M.playWallHit(event.intensity)
        elseif event.type == "goal" then
            M.playGoal(event.isPlayerGoal)
        end
    end
end

------------------------------------------------------------------------
-- init()
-- Initialises the sound engine.
------------------------------------------------------------------------
function M.init()
    -- TODO(MAKER): Initialise UrhoX audio system
    -- Ensure audio context is created and ready.
    --
    -- Example:
    --   local audio = GetSubsystem("Audio")
    --   audio:SetMasterGain(SOUND_EFFECT, 1.0)
end

return M

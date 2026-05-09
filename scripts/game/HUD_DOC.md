# HUD.lua -- Documentation

## Purpose
UI system for Air Hockey.  Documents all UI screens needed and provides
stub functions for the UrhoX/TapTap Maker Yoga Flexbox layout system.
All rendering is TODO(MAKER).

## Dependencies
- `game.Config` -- GAME_STATE enum

## UI Screens

### 1. Main Menu
- Background: dark gradient with red accent
- Title: "AIR HOCKEY" (white, bold, 2.2-3.4rem)
- Subtitle: "3D Mutant Edition"
- Start Game button (red, rounded)
- DNA Generator button (pink, rounded)

### 2. DNA Generator
- Header: mutation name + paint pattern name
- Bottom action bar with 3 buttons:
  - Info (shows stats modal)
  - Random Mutate (blue)
  - Confirm (green)

### 3. Stats Modal (overlay)
- 5 stat bars with labels and numeric values:
  - Speed (blue #38bdf8)
  - Defense (purple #a78bfa)
  - Control (green #34d399)
  - Threat (pink #fb7185)
  - Risk (yellow #fbbf24)
- Close button

### 4. Game HUD
- AI score: top-left, monospace, semi-transparent white
- Player score: bottom-right, monospace, semi-transparent white
- Font: clamp(2.2rem, 11vw, 3.4rem)

### 5. Skill HUD
- 64x64px circular button with skill icon
- SVG cooldown ring (circular progress indicator)
- Skill name label below
- States: ready (blue glow), on-cooldown (dim), active (red glow)

### 6. Message Overlay
- Centered text for "GOAL!", "LOST!", "YOU WIN", "GAME OVER"
- Large bold font, white with text shadow
- Fades in/out

### 7. Goal Flash
- Full-screen white overlay
- Opacity driven by `juice.goalFlash`

### 8. Slow-Mo Overlay
- Full-screen blue tint
- Opacity proportional to stored hit count

## API

### M.createHUDState() -> table
Returns `{currentScreen, messageText, messageTimer, skillIcon, skillName, stats}`.

### M.updateScoreDisplay(hudState, playerLives, aiLives)
TODO(MAKER): Updates score text elements.

### M.updateSkillHUD(hudState, skillState)
TODO(MAKER): Updates skill button appearance and cooldown ring.
- `cdRatio = cooldown / maxCooldown`
- Ring offset = `207.3 * (1 - cdRatio)`

### M.showMessage(hudState, text, duration)
TODO(MAKER): Shows centered message text.  Default duration 0.72s.

### M.hideMessage(hudState)
TODO(MAKER): Hides message overlay.

### M.updateMessageTimer(hudState, dt)
Counts down message timer and auto-hides when expired.

### M.showScreen(hudState, screen)
Transitions between screens: "menu", "generator", "playing", "gameover".
TODO(MAKER): Shows/hides appropriate UI panels.

### M.updateStats(hudState, stats)
Updates DNA stats display.  Clamps all values to 0..100.
TODO(MAKER): Updates stat bar widths and numeric labels.

### M.updateGoalFlash(hudState, juice)
TODO(MAKER): Updates goal flash overlay opacity.

### M.updateSlowMoOverlay(hudState, skillState)
TODO(MAKER): Updates slow-mo blue tint overlay.

### M.setupUI(hudState)
TODO(MAKER): Creates the complete UI hierarchy using Yoga Flexbox.

## Yoga Flexbox Layout Notes
The UrhoX/TapTap Maker UI system uses Yoga Flexbox for layout. Key
properties to set:
- `flexDirection`: row/column
- `justifyContent`: center/space-between/flex-end
- `alignItems`: center/stretch
- `padding`, `margin`: spacing
- `position`: absolute for overlays
- `width`, `height`: sizing

## Color Reference
| Element | Color |
|---------|-------|
| Background | #050505 / #111 |
| Title text | white, text-shadow: red |
| Start button | #e60012 |
| Generator button | #f472b6 |
| Random button | #38bdf8 |
| Confirm button | #10b981 |
| Score text | rgba(255,255,255,0.58) |
| Stat: Speed | #38bdf8 |
| Stat: Defense | #a78bfa |
| Stat: Control | #34d399 |
| Stat: Threat | #fb7185 |
| Stat: Risk | #fbbf24 |
| Skill ready glow | rgba(100,220,255,0.9) |
| Skill active glow | #ff4466 |
| Slow-mo overlay | rgba(80,120,255,var) |

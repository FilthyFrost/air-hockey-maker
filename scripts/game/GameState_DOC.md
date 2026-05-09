# GameState.lua -- Documentation

## Purpose
Manages the central game state for Air Hockey: current screen, lives,
round transitions, scoring, and network state synchronisation.

Ported from `index.html` -- the `state` object, `startGame()`,
`resetRound()`, `containPuckOrScore()`, and `renderGameToText()`.

## Dependencies
- `game.Config` -- constants (GAME_STATE enum, maxLives, etc.)

## API

### Enums

```lua
M.GAME_STATE = {MENU=0, GENERATOR=1, PLAYING=2, SCORED=3, GAME_OVER=4}
M.MODE = {AI="ai", PVP="pvp"}
```

### M.createGameState() -> table
Returns a fresh mutable game-state record:
```lua
{
  current, mode, playerLives, aiLives, maxLives,
  mouseLocked, activePointerId, lastPointer,
  lastGoalText, lastCollision, physicsWarnings,
  stuckContactKey, stuckContactFrames, cornerStuckFrames
}
```

### M.resetRound(gs, physics, servesToPlayer)
Resets puck and paddle positions for a new round.
- `gs` -- game-state table
- `physics` -- shared physics state `{puck, player, ai}`
- `servesToPlayer` -- boolean, puck direction

Callers should also reset Juice, Skills, field effects, trails, etc.

### M.startGame(gs)
Transitions to PLAYING state and resets lives to `maxLives`.

### M.checkGoal(gs, scorer) -> "continue" | "game_over"
Decrements the appropriate life counter.
- `scorer` -- `"player"` (player scored) or `"ai"` (AI scored)

Returns `"game_over"` if either side reaches 0 lives.

### M.applyServerState(gs, state_table, mySlot)
PvP mode: applies authoritative server state. If `mySlot == 2`, all Z
coordinates are negated and player/AI slots are swapped so the local
player always appears on the bottom half of the table.

Stores server-provided positions in `gs._serverPuck`, `gs._serverPlayer`,
`gs._serverAI` for the rendering layer to consume.

### M.getLocalInput(playerPaddle, useSkillFlag) -> table
Returns `{paddleX, paddleZ, useSkill}` snapshot of current local input.

### M.serializeState(gs, physics, skills) -> string
Produces a compact JSON string for server broadcast:
```
bx, bz, bvx, bvz, p1x, p1z, p1r, p1fr, p2x, p2z, p2r, p2fr,
l1, l2, sc, w
```

### M.pushPhysicsWarning(gs, message)
Appends a debug warning (ring buffer, max 8 entries).

## Network State Format
| Field | Description |
|-------|-------------|
| bx, bz | Puck position |
| bvx, bvz | Puck velocity |
| p1x, p1z | Player 1 position |
| p1r | Player 1 paddle radius |
| p1fr | Player 1 frozen timer |
| p2x, p2z | Player 2 position |
| p2r | Player 2 paddle radius |
| p2fr | Player 2 frozen timer |
| l1, l2 | Lives remaining |
| sc | State code (GAME_STATE enum) |
| w | Winner: 0=none, 1=p1, 2=p2 |

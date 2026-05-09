# NetworkBridge.lua -- Documentation

## Purpose
Multiplayer network layer for Air Hockey PvP mode.  Handles:
- Network state management (mode, slot, connection)
- Writing/reading player input to UrhoX connection controls
- State mirroring for player 2 (Z-axis negation, player swap)
- State serialisation and deserialisation
- Broadcast timing and delivery

All actual UrhoX RemoteEvent calls are marked TODO(MAKER).

## Dependencies
- `game.Config` -- broadcastHz
- `game.GameState` -- serializeState (lazy-required in serializeForBroadcast)

## API

### M.createNetworkState() -> table
Returns a fresh network-state record:
```lua
{mode="ai", mySlot=1, connected=false, lastBroadcastTime=0}
```

### M.onServerReady(netState)
Called when PvP server connection is established.  Sets mode to "pvp"
and connected to true.

TODO(MAKER): Register for UrhoX RemoteEvent callbacks.

### M.writeControls(connection, paddleX, paddleZ, useSkill)
Writes local player input to UrhoX connection controls:
- `controls.yaw` = paddleX
- `controls.pitch` = paddleZ
- `controls.buttons` = useSkill (1 or 0)

TODO(MAKER): Replace with actual UrhoX controls API.

### M.readControls(controls) -> table
Reads input from UrhoX connection controls (server-side).
Returns `{paddleX, paddleZ, useSkill}`.

### M.mirrorState(state, slot) -> table
If slot == 2:
- Negates all Z coordinates (bz, bvz, p1z, p2z)
- Swaps p1/p2 data (positions, radii, frozen timers, lives)
- Returns a new table (original is not modified)

If slot == 1: returns a shallow copy.

### M.serializeForBroadcast(gs, physics, skills) -> string
Convenience wrapper that delegates to `GameState.serializeState()`.

### M.deserializeState(jsonStr) -> table
Minimal JSON parser for the flat numeric key-value format:
```json
{"bx":1.23,"bz":-4.56,"bvx":0.1,...}
```
Returns a Lua table with string keys and number values.

### M.shouldBroadcast(netState, now) -> boolean
Returns true if enough time has elapsed since the last broadcast
(interval = 1/broadcastHz = 50ms at 20Hz).

### M.sendBroadcast(netState, jsonStr)
TODO(MAKER): Sends serialised state to all connected clients via
UrhoX RemoteEvent API.

### M.onReceiveBroadcast(netState, handler)
TODO(MAKER): Registers a callback for incoming state broadcasts.
The handler receives a mirrored state table.

## Network Protocol

### Control Channel (per-frame, client -> server)
Uses UrhoX connection controls:
| Channel | Data |
|---------|------|
| yaw | paddleX (target paddle X position) |
| pitch | paddleZ (target paddle Z position) |
| buttons | useSkill (bit 0) |

### State Broadcast (20 Hz, server -> all clients)
JSON string with fields:
| Field | Type | Description |
|-------|------|-------------|
| bx, bz | float | Puck position |
| bvx, bvz | float | Puck velocity |
| p1x, p1z | float | Player 1 position |
| p1r | float | Player 1 paddle radius |
| p1fr | float | Player 1 frozen timer |
| p2x, p2z | float | Player 2 position |
| p2r | float | Player 2 paddle radius |
| p2fr | float | Player 2 frozen timer |
| l1, l2 | int | Lives remaining |
| sc | int | State code (GAME_STATE enum) |
| w | int | Winner: 0=none, 1=p1, 2=p2 |

### Mirroring Logic
Player 2 sees the world mirrored:
- All Z coordinates negated
- Player 1/2 data swapped
- Lives swapped

This ensures both players always see themselves on the bottom half of
the table.

------------------------------------------------------------------------
-- NetworkBridge.lua  --  Multiplayer network layer
-- Handles network state, control serialisation, state mirroring for
-- PvP mode.  All actual UrhoX RemoteEvent calls are TODO(MAKER).
------------------------------------------------------------------------
local M = {}

local Config = require("game.Config")

------------------------------------------------------------------------
-- createNetworkState()  ->  fresh network-state table
------------------------------------------------------------------------
---@return table netState  mutable network-state record
function M.createNetworkState()
    return {
        mode      = "ai",      -- "ai" or "pvp"
        mySlot    = 1,         -- 1 or 2 (assigned by server)
        connected = false,     -- true when PvP session is active
        lastBroadcastTime = 0, -- timestamp of last state broadcast
    }
end

------------------------------------------------------------------------
-- onServerReady(netState)
-- Called when a PvP server connection is established.
-- Switches mode to PvP candidate.
------------------------------------------------------------------------
---@param netState table  network-state
function M.onServerReady(netState)
    netState.mode      = "pvp"
    netState.connected = true
    -- TODO(MAKER): Register for UrhoX RemoteEvent callbacks:
    --   SubscribeToEvent("ServerReady", ...)
    --   SubscribeToEvent("PlayerSlotAssigned", ...)
end

------------------------------------------------------------------------
-- writeControls(connection, paddleX, paddleZ, useSkill)
-- Writes local player input to the UrhoX connection controls.
-- In UrhoX/TapTap Maker, controls.yaw/pitch/buttons are the standard
-- channels for sending per-frame input to the server.
------------------------------------------------------------------------
---@param connection table  UrhoX connection object (or mock)
---@param paddleX    number  target paddle X position
---@param paddleZ    number  target paddle Z position
---@param useSkill   boolean true if skill button pressed this frame
function M.writeControls(connection, paddleX, paddleZ, useSkill)
    -- TODO(MAKER): Replace with actual UrhoX controls API
    -- connection.controls.yaw   = paddleX
    -- connection.controls.pitch = paddleZ
    -- connection.controls.buttons = useSkill and 1 or 0
    if connection and connection.controls then
        connection.controls.yaw    = paddleX
        connection.controls.pitch  = paddleZ
        connection.controls.buttons = useSkill and 1 or 0
    end
end

------------------------------------------------------------------------
-- readControls(controls)  ->  {paddleX, paddleZ, useSkill}
-- Reads input from UrhoX connection controls (server-side).
------------------------------------------------------------------------
---@param controls table  UrhoX controls object {yaw, pitch, buttons}
---@return table input  {paddleX, paddleZ, useSkill}
function M.readControls(controls)
    return {
        paddleX  = controls.yaw   or 0,
        paddleZ  = controls.pitch or 0,
        useSkill = (controls.buttons or 0) ~= 0,
    }
end

------------------------------------------------------------------------
-- mirrorState(state, slot)
-- If slot == 2, negates all Z coordinates and swaps p1/p2 data
-- so the remote player sees themselves on the "bottom" half.
------------------------------------------------------------------------
---@param state table  decoded broadcast state table
---@param slot  number  1 or 2
---@return table mirrored  new state table (original is not modified)
function M.mirrorState(state, slot)
    if slot ~= 2 then
        -- Slot 1 sees the world as-is
        local copy = {}
        for k, v in pairs(state) do copy[k] = v end
        return copy
    end

    -- Slot 2: negate Z coords, swap player 1 <-> player 2
    return {
        bx   =  state.bx,
        bz   = -state.bz,
        bvx  =  state.bvx,
        bvz  = -state.bvz,
        -- Swap: server's p2 becomes local "player", p1 becomes "ai"
        p1x  =  state.p2x,
        p1z  = -state.p2z,
        p1r  =  state.p2r,
        p1fr =  state.p2fr,
        p2x  =  state.p1x,
        p2z  = -state.p1z,
        p2r  =  state.p1r,
        p2fr =  state.p1fr,
        -- Swap lives
        l1   = state.l2,
        l2   = state.l1,
        -- State code and winner
        sc   = state.sc,
        w    = state.w,
    }
end

------------------------------------------------------------------------
-- serializeForBroadcast(gameState)
-- Compact JSON string matching the network spec.
-- Delegates to GameState.serializeState internally; kept here as a
-- convenience wrapper for the network layer.
------------------------------------------------------------------------
---@param gs      table  game-state
---@param physics table  {puck, player, ai}
---@param skills  table  skill runtime state (optional)
---@return string json
function M.serializeForBroadcast(gs, physics, skills)
    local GameState = require("game.GameState")
    return GameState.serializeState(gs, physics, skills)
end

------------------------------------------------------------------------
-- deserializeState(jsonStr)  ->  table
-- Parses a broadcast JSON string into a Lua table.
-- Minimal JSON parser for the flat key-value format used by
-- serializeState.
------------------------------------------------------------------------
---@param jsonStr string  JSON string from server broadcast
---@return table state  parsed state table
function M.deserializeState(jsonStr)
    local t = {}
    -- Match "key":value pairs where value is a number
    for k, v in jsonStr:gmatch('"([^"]+)":([%d%.%-]+)') do
        t[k] = tonumber(v)
    end
    return t
end

------------------------------------------------------------------------
-- shouldBroadcast(netState, now)
-- Returns true if enough time has passed since the last broadcast
-- (based on Config.broadcastHz = 20 Hz = 50 ms interval).
------------------------------------------------------------------------
---@param netState table  network-state
---@param now      number  current time in seconds
---@return boolean
function M.shouldBroadcast(netState, now)
    local interval = 1.0 / Config.broadcastHz
    if now - netState.lastBroadcastTime >= interval then
        netState.lastBroadcastTime = now
        return true
    end
    return false
end

------------------------------------------------------------------------
-- sendBroadcast(netState, jsonStr)
-- Sends the serialised state to all connected clients.
------------------------------------------------------------------------
---@param netState table   network-state
---@param jsonStr  string  serialised state JSON
function M.sendBroadcast(netState, jsonStr)
    -- TODO(MAKER): Use UrhoX RemoteEvent API to broadcast state
    -- Example:
    --   local eventData = VariantMap()
    --   eventData["State"] = Variant(jsonStr)
    --   network:BroadcastRemoteEvent("GameState", true, eventData)
    _ = netState  -- suppress unused warning
    _ = jsonStr
end

------------------------------------------------------------------------
-- onReceiveBroadcast(netState, handler)
-- Registers a callback for incoming state broadcasts (client-side).
------------------------------------------------------------------------
---@param netState table    network-state
---@param handler  function callback(stateTable)
function M.onReceiveBroadcast(netState, handler)
    -- TODO(MAKER): Subscribe to UrhoX RemoteEvent
    -- SubscribeToEvent("GameState", function(eventData)
    --     local jsonStr = eventData["State"]:GetString()
    --     local state = M.deserializeState(jsonStr)
    --     local mirrored = M.mirrorState(state, netState.mySlot)
    --     handler(mirrored)
    -- end)
    _ = netState
    _ = handler
end

return M

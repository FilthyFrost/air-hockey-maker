------------------------------------------------------------------------
-- DNA.lua  --  Paddle DNA: PRNG, shape generation, collision profiles
-- Ported from index.html lines 1174-1448
-- (PRNG, PaddleGenerator, buildCollisionProfile, polygon helpers)
------------------------------------------------------------------------
local M = {}

------------------------------------------------------------------------
-- Bit helpers  (Lua 5.1/LuaJIT compatible)
------------------------------------------------------------------------
local bit = bit32 or bit or require("bit")

-- Unsigned right shift: Lua has no >>> so we mask to 32 bits first
local function urshift(v, n)
    v = v % 0x100000000          -- ensure unsigned 32-bit
    if v < 0 then v = v + 0x100000000 end
    return math.floor(v / (2 ^ n))
end

-- Signed right shift (arithmetic) — keeps sign bit
local function rshift(v, n)
    return bit.arshift(v, n)
end

-- 32-bit integer multiply (emulates Math.imul)
local function imul(a, b)
    -- Use bit library if available for speed; fallback to manual
    a = a % 0x100000000
    b = b % 0x100000000
    if a < 0 then a = a + 0x100000000 end
    if b < 0 then b = b + 0x100000000 end
    local ah = math.floor(a / 0x10000)
    local al = a % 0x10000
    local bh = math.floor(b / 0x10000)
    local bl = b % 0x10000
    -- (ah*2^16 + al)*(bh*2^16 + bl) mod 2^32
    local result = (al * bl + ((ah * bl + al * bh) % 0x10000) * 0x10000) % 0x100000000
    -- Convert to signed 32-bit for XOR compatibility
    if result >= 0x80000000 then result = result - 0x100000000 end
    return result
end

-- Force unsigned 32-bit
local function u32(v)
    v = v % 0x100000000
    if v < 0 then v = v + 0x100000000 end
    return v
end

-- XOR that handles negative ints
local function bxor(a, b)
    return bit.bxor(a, b)
end

local function bor(a, b)
    return bit.bor(a, b)
end

------------------------------------------------------------------------
-- PRNG  (index.html line 1174)
-- Deterministic hash-based PRNG identical to the JS version.
--   t = seed + 0x6D2B79F5
--   t = imul(t ^ (t >>> 15), t | 1)
--   t ^= t + imul(t ^ (t >>> 7), t | 61)
--   return ((t ^ (t >>> 14)) >>> 0) / 4294967296
------------------------------------------------------------------------
local PRNG = {}
PRNG.__index = PRNG

function PRNG.new(seed)
    local self = setmetatable({}, PRNG)
    self.seed = u32(seed or 0)
    return self
end

function PRNG:next()
    self.seed = u32(self.seed + 0x6D2B79F5)
    local t = self.seed
    -- t is unsigned 32-bit here
    -- Step 1: t = imul(t ^ (t >>> 15), t | 1)
    t = imul(bxor(t, urshift(t, 15)), bor(t, 1))
    -- Step 2: t ^= t + imul(t ^ (t >>> 7), t | 61)
    t = bxor(t, t + imul(bxor(t, urshift(u32(t), 7)), bor(u32(t), 61)))
    -- Step 3: return ((t ^ (t >>> 14)) >>> 0) / 4294967296
    t = u32(bxor(t, urshift(u32(t), 14)))
    return t / 4294967296
end

M.PRNG = PRNG

------------------------------------------------------------------------
-- Vector2 helper (lightweight; avoids THREE dependency)
------------------------------------------------------------------------
local Vec2 = {}
Vec2.__index = Vec2

function Vec2.new(x, y)
    return setmetatable({ x = x or 0, y = y or 0 }, Vec2)
end

function Vec2:clone()
    return Vec2.new(self.x, self.y)
end

function Vec2:length()
    return math.sqrt(self.x * self.x + self.y * self.y)
end

function Vec2:lengthSq()
    return self.x * self.x + self.y * self.y
end

function Vec2:distanceTo(other)
    local dx = self.x - other.x
    local dy = self.y - other.y
    return math.sqrt(dx * dx + dy * dy)
end

function Vec2:dot(other)
    return self.x * other.x + self.y * other.y
end

function Vec2:sub(other)
    return Vec2.new(self.x - other.x, self.y - other.y)
end

function Vec2:normalize()
    local len = self:length()
    if len > 0 then
        self.x = self.x / len
        self.y = self.y / len
    end
    return self
end

function Vec2:multiplyScalar(s)
    self.x = self.x * s
    self.y = self.y * s
    return self
end

M.Vec2 = Vec2

------------------------------------------------------------------------
-- Polygon helpers  (index.html lines 1343-1413)
------------------------------------------------------------------------

local function polygonSignedArea(points)
    local area = 0
    local n = #points
    for i = 1, n do
        local a = points[i]
        local b = points[(i % n) + 1]
        area = area + a.x * b.y - b.x * a.y
    end
    return area * 0.5
end

local function fallbackCirclePoints(radius, count)
    count = count or 16
    local pts = {}
    for i = 0, count - 1 do
        local a = (i / count) * math.pi * 2
        pts[#pts + 1] = Vec2.new(math.cos(a) * radius, math.sin(a) * radius)
    end
    return pts
end

local function orientation(a, b, c)
    local v = (b.y - a.y) * (c.x - b.x) - (b.x - a.x) * (c.y - b.y)
    if math.abs(v) < 1e-6 then return 0 end
    return v > 0 and 1 or 2
end

local function segmentsIntersect(a, b, c, d)
    local o1 = orientation(a, b, c)
    local o2 = orientation(a, b, d)
    local o3 = orientation(c, d, a)
    local o4 = orientation(c, d, b)
    return o1 ~= o2 and o3 ~= o4
end

local function hasSelfIntersection(points)
    local n = #points
    for i = 1, n do
        local a1 = points[i]
        local a2 = points[(i % n) + 1]
        for j = i + 1, n do
            if math.abs(i - j) <= 1 then goto continue end
            if i == 1 and j == n then goto continue end
            local b1 = points[j]
            local b2 = points[(j % n) + 1]
            if segmentsIntersect(a1, a2, b1, b2) then return true end
            ::continue::
        end
    end
    return false
end

local function sanitizeCollisionPoints(inputPoints, fallbackRadius)
    -- Clone points
    local points = {}
    for _, p in ipairs(inputPoints) do
        points[#points + 1] = p:clone()
    end

    -- Remove near-duplicate consecutive points
    local cleaned = {}
    for _, p in ipairs(points) do
        local prev = cleaned[#cleaned]
        if not prev or prev:distanceTo(p) >= 0.08 then
            cleaned[#cleaned + 1] = p
        end
    end
    if #cleaned > 2 and cleaned[1]:distanceTo(cleaned[#cleaned]) < 0.08 then
        table.remove(cleaned)
    end
    points = cleaned

    -- Cap at 64 vertices
    if #points > 64 then
        local reduced = {}
        for i = 0, 63 do
            local idx = math.floor(i / 64 * #points) + 1
            reduced[#reduced + 1] = points[idx]:clone()
        end
        points = reduced
    end

    -- Validate polygon
    if #points < 3
        or math.abs(polygonSignedArea(points)) < 0.05
        or hasSelfIntersection(points) then
        points = fallbackCirclePoints(fallbackRadius)
    end

    -- Ensure CCW winding
    if polygonSignedArea(points) < 0 then
        local rev = {}
        for i = #points, 1, -1 do rev[#rev + 1] = points[i] end
        points = rev
    end

    return points
end

------------------------------------------------------------------------
-- buildCollisionProfile  (index.html line 1415)
-- Input:  rawPoints  = array of Vec2
--         material   = {restitution, friction, velocityTransfer, chaos?}
--         fallbackRadius = number
-- Output: {localPoints, segments, boundsRadius, material}
------------------------------------------------------------------------
function M.buildCollisionProfile(rawPoints, material, fallbackRadius)
    local localPoints = sanitizeCollisionPoints(rawPoints, fallbackRadius)
    local boundsRadius = fallbackRadius
    for _, p in ipairs(localPoints) do
        local len = p:length()
        if len > boundsRadius then boundsRadius = len end
    end

    local segments = {}
    local n = #localPoints
    for i = 1, n do
        local a = localPoints[i]:clone()
        local b = localPoints[(i % n) + 1]:clone()
        local edgeX = b.x - a.x
        local edgeY = b.y - a.y
        local length = math.sqrt(edgeX * edgeX + edgeY * edgeY)
        if length >= 0.001 then
            local nx = edgeY / length
            local ny = -edgeX / length
            segments[#segments + 1] = {
                a        = a,
                b        = b,
                normal   = Vec2.new(nx, ny),
                length   = length,
                sharpness = 0,
                index    = i - 1,   -- 0-based to match JS
            }
        end
    end

    -- Compute sharpness from adjacent-edge normal divergence
    local chaos = material.chaos or 0
    local sn = #segments
    for i = 1, sn do
        local prev = segments[((i - 2) % sn) + 1]
        local next_ = segments[(i % sn) + 1]
        local dot = prev.normal:dot(next_.normal)
        local turn = 1 - math.min(dot, 1)
        segments[i].sharpness = math.max(0, math.min(turn * 0.65 + chaos * 0.35, 1))
    end

    return {
        localPoints  = localPoints,
        segments     = segments,
        boundsRadius = boundsRadius,
        material     = material,
    }
end

--- Convenience: circle collision profile
function M.createCircleCollisionProfile(radius, material)
    return M.buildCollisionProfile(fallbackCirclePoints(radius, 24), material, radius)
end

------------------------------------------------------------------------
-- Scale / size constants  (index.html line 1253)
------------------------------------------------------------------------
local BASE_RADIUS = 5.5
local SCALE_MAP   = { [1] = 0.8, [2] = 0.9, [3] = 1.0, [4] = 1.12, [5] = 1.25 }

------------------------------------------------------------------------
-- _getPoints  (index.html line 1297)
-- Generates raw polygon vertices from DNA.
------------------------------------------------------------------------
local function getPoints(dna, rng)
    local sides = dna.sides == 0 and 12 or dna.sides
    local t = (dna.symmetryTier - 1) / 11
    local scale = SCALE_MAP[dna.sizeTier] or 1.0
    local points = {}

    for i = 0, sides - 1 do
        local angle = (i / sides) * math.pi * 2 + (rng:next() - 0.5) * t * 0.5
        local r = BASE_RADIUS * (1 + (rng:next() - 0.5) * t * 1.5) * scale
        points[#points + 1] = Vec2.new(math.cos(angle) * r, math.sin(angle) * r)
    end

    if dna.sides == 0 then
        -- Smooth curve (spline approximation via Catmull-Rom subdivision)
        -- JS uses THREE.SplineCurve → we approximate with repeated subdivision
        local closed = {}
        for _, p in ipairs(points) do closed[#closed + 1] = p end
        closed[#closed + 1] = points[1]:clone()

        -- Simple Catmull-Rom sampling to 72 points
        local splinePoints = {}
        local totalPts = #closed
        for s = 0, 71 do
            local frac = s / 72 * (totalPts - 1)
            local idx = math.floor(frac)
            local localT = frac - idx
            -- Clamp indices for Catmull-Rom
            local p0 = closed[math.max(1, idx)]
            local p1 = closed[math.max(1, math.min(totalPts, idx + 1))]
            local p2 = closed[math.max(1, math.min(totalPts, idx + 2))]
            local p3 = closed[math.max(1, math.min(totalPts, idx + 3))]
            -- Catmull-Rom interpolation
            local t2 = localT * localT
            local t3 = t2 * localT
            local x = 0.5 * ((2 * p1.x) +
                (-p0.x + p2.x) * localT +
                (2 * p0.x - 5 * p1.x + 4 * p2.x - p3.x) * t2 +
                (-p0.x + 3 * p1.x - 3 * p2.x + p3.x) * t3)
            local y = 0.5 * ((2 * p1.y) +
                (-p0.y + p2.y) * localT +
                (2 * p0.y - 5 * p1.y + 4 * p2.y - p3.y) * t2 +
                (-p0.y + 3 * p1.y - 3 * p2.y + p3.y) * t3)
            splinePoints[#splinePoints + 1] = Vec2.new(x, y)
        end
        return splinePoints
    end

    return points
end

------------------------------------------------------------------------
-- _stats  (index.html line 1313)
------------------------------------------------------------------------
local function computeStats(dna)
    local s  = dna.sizeTier
    local t  = dna.symmetryTier
    local sd = dna.sides == 0 and 12 or dna.sides
    return {
        moveSpeed        = math.floor(100 - (s - 1) * 15 + 0.5),
        defenseCoverage  = math.floor(40 + (s - 1) * 15 + 0.5),
        control          = math.floor(20 + (sd - 3) / 9 * 40 + (12 - t) / 11 * 40 + 0.5),
        angleThreat      = math.floor(100 - (sd - 3) / 9 * 40 - (12 - t) / 11 * 40 + 0.5),
        selfRisk         = math.floor(100 - (12 - t) / 11 * 60 - (sd - 3) / 9 * 20 + 0.5),
    }
end

------------------------------------------------------------------------
-- generatePaddle  (index.html line 1266, PaddleGenerator.generate)
--
-- Input:  dna = { seed, sides, sizeTier, symmetryTier, patternTier, hue }
-- Output: { points, stats, collisionProfile }
--
-- NOTE: mesh/pattern generation are TODO(MAKER) — they need UrhoX
--       CustomGeometry + texture painting.
------------------------------------------------------------------------
function M.generatePaddle(dna)
    local rng    = PRNG.new(dna.seed)
    local points = getPoints(dna, rng)
    local stats  = computeStats(dna)

    -- Config values (mirrored from Config.lua)
    local dnaScaleFactor         = 0.1454
    local paddleRestitutionBase  = 0.96
    local tangentFriction        = 0.018
    local paddleVelocityTransfer = 0.85

    -- Build local collision points (scale + flip Y like JS)
    local localPoints = {}
    for _, p in ipairs(points) do
        localPoints[#localPoints + 1] = Vec2.new(
            p.x * dnaScaleFactor,
            -p.y * dnaScaleFactor
        )
    end

    -- Material (index.html lines 1331-1336)
    local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
    local material = {
        restitution      = clamp(paddleRestitutionBase + stats.angleThreat / 100 * 0.04, 0.94, 1.0),
        friction         = clamp(tangentFriction + (1 - stats.control / 100) * 0.018, 0.012, 0.045),
        velocityTransfer = clamp(paddleVelocityTransfer + stats.moveSpeed / 100 * 0.1, 0.58, 0.72),
        chaos            = 0,
    }

    local collisionProfile = M.buildCollisionProfile(
        localPoints,
        material,
        0.8 * (SCALE_MAP[dna.sizeTier] or 1.0)
    )

    -- TODO(MAKER): Build UrhoX CustomGeometry mesh from `points`
    -- TODO(MAKER): Create pattern texture via UrhoX Image/Texture2D
    -- TODO(MAKER): Create handle lathe geometry

    return {
        points           = points,
        stats            = stats,
        collisionProfile = collisionProfile,
    }
end

------------------------------------------------------------------------
-- Pattern names  (issue P)
------------------------------------------------------------------------
M.patternNames = {
    [1] = "元气波点",
    [2] = "清爽条纹",
    [3] = "野餐棋盘格",
    [4] = "软糖波浪",
    [5] = "动森同心圆",
}

------------------------------------------------------------------------
-- getSanityName  (issue P)
------------------------------------------------------------------------
function M.getSanityName(symmetryTier)
    if symmetryTier <= 2 then return "标准"
    elseif symmetryTier <= 5 then return "轻微突变"
    elseif symmetryTier <= 8 then return "明显突变"
    elseif symmetryTier <= 10 then return "严重突变"
    else return "基因突变"
    end
end

------------------------------------------------------------------------
-- Exports
------------------------------------------------------------------------
M.BASE_RADIUS = BASE_RADIUS
M.SCALE_MAP   = SCALE_MAP
M.polygonSignedArea        = polygonSignedArea
M.fallbackCirclePoints     = fallbackCirclePoints
M.sanitizeCollisionPoints  = sanitizeCollisionPoints

-- Alias so both DNA.generate and DNA.generatePaddle work  (issue V)
M.generate = M.generatePaddle

return M

------------------------------------------------------------------------
-- Collision.lua  --  Shape-based puck-vs-paddle collision for Air Hockey
-- Ported from index.html:
--   closestPointOnSegment   (lines 1960-1966)
--   pointInPolygon          (lines 1968-1979)
--   findNearestShapeSurface (lines 2011-2035)
--   resolvePuckVsPaddleShape(lines 2037-2225)
--
-- NO dependency on UrhoX / THREE -- pure Lua math only.
-- All vectors are plain tables: {x=0, y=0}
--
-- Collision profile structure (pre-built per paddle):
--   profile.localPoints = {{x,y}, ...}   -- CCW polygon vertices
--   profile.segments    = {
--       { a={x,y}, b={x,y}, normal={x,y}, index=i, sharpness=n }, ...
--   }
--   profile.boundsRadius = number
--   profile.material = {
--       restitution      = number,
--       friction         = number,
--       velocityTransfer = number,
--   }
------------------------------------------------------------------------
local M = {}

local sqrt  = math.sqrt
local abs   = math.abs
local max   = math.max
local min   = math.min
local sign  = function(x) if x > 0 then return 1 elseif x < 0 then return -1 else return 0 end end

------------------------------------------------------------------------
-- Helpers (local)
------------------------------------------------------------------------

local function vecLen(x, y)
    return sqrt(x * x + y * y)
end

local function vecLenSq(x, y)
    return x * x + y * y
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

--- Limit a velocity vector in-place style, returns clamped vx, vy.
local function limitVelocity(vx, vy, maxSpeed)
    local l = vecLen(vx, vy)
    if l > maxSpeed then
        local s = maxSpeed / l
        return vx * s, vy * s
    end
    return vx, vy
end

------------------------------------------------------------------------
-- M.closestPointOnSegment(px, py, ax, ay, bx, by) -> cx, cy
-- Returns the closest point on segment AB to point P.
-- JS ref: closestPointOnSegment (lines 1960-1966)
------------------------------------------------------------------------
function M.closestPointOnSegment(px, py, ax, ay, bx, by)
    local abx = bx - ax
    local aby = by - ay
    local lenSq = abx * abx + aby * aby
    if lenSq < 1e-8 then
        return ax, ay
    end
    local apx = px - ax
    local apy = py - ay
    local t = clamp((apx * abx + apy * aby) / lenSq, 0, 1)
    return ax + abx * t, ay + aby * t
end

------------------------------------------------------------------------
-- M.pointInPolygon(px, py, points) -> boolean
-- Ray-casting point-in-polygon test.
-- `points` is an array of {x=, y=} tables.
-- JS ref: pointInPolygon (lines 1968-1979)
------------------------------------------------------------------------
function M.pointInPolygon(px, py, points)
    local inside = false
    local n = #points
    local j = n
    for i = 1, n do
        local pi = points[i]
        local pj = points[j]
        if ((pi.y > py) ~= (pj.y > py)) then
            local dy = pj.y - pi.y
            local denom = dy
            if math.abs(denom) < 1e-8 then denom = 1e-8 end
            if px < (pj.x - pi.x) * (py - pi.y) / denom + pi.x then
                inside = not inside
            end
        end
        j = i
    end
    return inside
end

------------------------------------------------------------------------
-- M.findNearestShapeSurface(localCenterX, localCenterY, profile)
-- -> {point={x,y}, normal={x,y}, edgeIndex, sharpness, distance, inside}
-- or nil if profile has no segments.
--
-- Finds the closest edge of the shape polygon to the given local-space
-- point.  Normal is computed from the delta vector (center - closest
-- point); when the point is outside and the computed normal disagrees
-- strongly with the pre-computed edge normal the edge normal wins.
--
-- JS ref: findNearestShapeSurface (lines 2011-2035)
------------------------------------------------------------------------
function M.findNearestShapeSurface(localCenterX, localCenterY, profile)
    if not profile or not profile.segments or #profile.segments == 0 then
        return nil
    end

    local inside = M.pointInPolygon(localCenterX, localCenterY, profile.localPoints)
    local best = nil

    for _, seg in ipairs(profile.segments) do
        local cpx, cpy = M.closestPointOnSegment(
            localCenterX, localCenterY,
            seg.a.x, seg.a.y,
            seg.b.x, seg.b.y
        )

        local dx = localCenterX - cpx
        local dy = localCenterY - cpy
        local dist = vecLen(dx, dy)

        -- Derive normal from delta; fall back to segment normal if degenerate
        local nx, ny
        if dist > 1e-6 then
            nx = dx / dist
            ny = dy / dist
        else
            nx = seg.normal.x
            ny = seg.normal.y
        end

        -- If outside and computed normal opposes edge normal strongly,
        -- override with edge normal (prevents inward-pointing normals).
        if not inside then
            local dot = nx * seg.normal.x + ny * seg.normal.y
            if dot < -0.35 then
                nx = seg.normal.x
                ny = seg.normal.y
            end
        end

        if not best or dist < best.distance then
            best = {
                point     = { x = cpx, y = cpy },
                normal    = { x = nx,  y = ny  },
                edgeIndex = seg.index,
                sharpness = seg.sharpness,
                distance  = dist,
                inside    = inside,
            }
        end
    end

    return best
end

------------------------------------------------------------------------
-- M.resolvePuckVsPaddle(puck, paddle, dt, label, config)
-- Full puck-vs-paddle collision resolution.
--
-- `label`  = "player" or "ai"
-- `config` = Config.physics sub-table
--
-- For the PLAYER paddle (label == "player") with a shape profile:
--   * 100% shape normals -- no circle blending.
--   * Shape-based penetration fix (not circle-based).
--   * Guard check: puck must actually touch shape edge before impulse.
-- For AI or non-shape paddles:
--   * Circle-based collision only.
--
-- Returns a collision info table on hit, or nil on miss.
--   { body, normal, edgeIndex, impulse, sharpness, mode }
--
-- Mutates puck.pos and puck.vel in-place.
-- JS ref: resolvePuckVsPaddleShape (lines 2037-2225)
------------------------------------------------------------------------
function M.resolvePuckVsPaddle(puck, paddle, dt, label, config)
    local profile  = paddle.profile
    local material = (profile and profile.material)
                     or { restitution = config.paddleRestitutionBase,
                          friction    = config.tangentFriction,
                          velocityTransfer = config.paddleVelocityTransfer }

    -- ── Broad phase: circle-circle distance ──
    local cdx = puck.pos.x - paddle.pos.x
    local cdy = puck.pos.y - paddle.pos.y
    local minDist = puck.radius + paddle.radius
    local puckSpeed = vecLen(puck.vel.x, puck.vel.y)
    local maxDist = minDist + max(0.12, puckSpeed * dt)
    if vecLenSq(cdx, cdy) > maxDist * maxDist then
        return nil
    end

    local dist = vecLen(cdx, cdy)

    -- ── Circle normal (fallback / AI default) ──
    local cnx, cny
    if dist > 1e-6 then
        cnx = cdx / dist
        cny = cdy / dist
    elseif vecLenSq(paddle.vel.x, paddle.vel.y) > 1e-6 then
        local pvLen = vecLen(paddle.vel.x, paddle.vel.y)
        cnx = paddle.vel.x / pvLen
        cny = paddle.vel.y / pvLen
    else
        cnx = 0
        cny = (label == "player") and -1 or 1
    end

    local penetration = minDist - dist

    local hasShapeProfile = (label == "player")
                            and profile
                            and profile.segments
                            and #profile.segments > 0

    -- Circle-based penetration fix (AI / non-shape paddles only)
    if penetration > 0 and not hasShapeProfile then
        puck.pos.x = puck.pos.x + cnx * (penetration + config.collisionSkin)
        puck.pos.y = puck.pos.y + cny * (penetration + config.collisionSkin)
    end

    -- ── Resolve normal ──
    local nx, ny = cnx, cny
    local edgeIndex = -1
    local sharpness = 0
    local mode = "arcade-circle"

    if hasShapeProfile then
        local localX = puck.pos.x - paddle.pos.x
        local localY = puck.pos.y - paddle.pos.y
        local sc = M.findNearestShapeSurface(localX, localY, profile)

        if sc then
            local snx = sc.normal.x
            local sny = sc.normal.y
            -- Normalize
            local snLen = vecLen(snx, sny)
            if snLen > 1e-6 then
                snx = snx / snLen
                sny = sny / snLen
            end

            -- Ensure shape normal points outward (same hemisphere as circle normal)
            local dotCN = snx * cnx + sny * cny
            if dotCN < -0.15 then
                snx = -snx
                sny = -sny
                dotCN = -dotCN
            end

            if dotCN > 0.01 then
                -- 100% shape normal -- no circle blending
                nx = snx
                ny = sny
                local nLen = vecLen(nx, ny)
                if nLen > 1e-6 then
                    nx = nx / nLen
                    ny = ny / nLen
                end
                edgeIndex = sc.edgeIndex
                sharpness = sc.sharpness
                mode = "hybrid-shape"

                -- Shape-based penetration fix
                if sc.inside or sc.distance < puck.radius then
                    local shapePen = puck.radius - sc.distance
                    if shapePen > 0 then
                        puck.pos.x = puck.pos.x + nx * (shapePen + config.collisionSkin)
                        puck.pos.y = puck.pos.y + ny * (shapePen + config.collisionSkin)
                    end
                end
            else
                -- Shape normal unreliable -- fall back to circle normal
                nx = cnx
                ny = cny
            end
        end
    end

    -- ── Guard: for shape paddles, verify puck actually touches shape edge ──
    if mode == "hybrid-shape" then
        local localPkX = puck.pos.x - paddle.pos.x
        local localPkY = puck.pos.y - paddle.pos.y
        local sc2 = M.findNearestShapeSurface(localPkX, localPkY, profile)
        if sc2 and sc2.distance > puck.radius + config.collisionSkin * 2 and not sc2.inside then
            return nil   -- puck has not reached the shape edge yet
        end
    end

    -- ── Contact velocity ──
    local cvx = paddle.vel.x
    local cvy = paddle.vel.y
    if paddle.strikeVel then
        local sf = (label == "player") and 0.72 or 0.18
        cvx = cvx + paddle.strikeVel.x * sf
        cvy = cvy + paddle.strikeVel.y * sf
    end
    cvx, cvy = limitVelocity(cvx, cvy, config.maxStrikeSpeed)

    -- Effective paddle velocity scaled by material transfer
    local evx = cvx * material.velocityTransfer
    local evy = cvy * material.velocityTransfer

    -- Relative velocity
    local rvx = puck.vel.x - evx
    local rvy = puck.vel.y - evy

    local normalSpeed = rvx * nx + rvy * ny
    local paddlePush  = max(0, cvx * nx + cvy * ny)

    local impulse = 0

    if normalSpeed < 0 or paddlePush > 0.1 then
        local restitution = clamp(
            (material.restitution + (puck.restitution or config.paddleRestitutionBase)) * 0.5,
            0.9, 1.0
        )
        impulse = max(0, -(1 + restitution) * normalSpeed) + paddlePush * 0.75
        impulse = min(impulse, config.maxPuckSpeed * 1.05)

        -- Apply impulse along normal
        puck.vel.x = puck.vel.x + nx * impulse
        puck.vel.y = puck.vel.y + ny * impulse

        -- Tangent friction
        local tx = -ny
        local ty =  nx
        local tangentSpeed = (puck.vel.x - cvx) * tx + (puck.vel.y - cvy) * ty
        puck.vel.x = puck.vel.x - tx * tangentSpeed * material.friction
        puck.vel.y = puck.vel.y - ty * tangentSpeed * material.friction

        -- ── Shape spin / slice (hybrid-shape only) ──
        if mode == "hybrid-shape" then
            local cvTangent = cvx * tx + cvy * ty
            local shapeSpin = paddle.shapeSpin or 0
            local shapeInfluence = paddle.shapeInfluence or 0
            local signVal = sign(cvTangent) ~= 0 and sign(cvTangent)
                            or (nx ~= 0 and sign(nx) or 1)

            local slice = clamp(
                cvTangent * shapeSpin * 0.09
                + signVal * sharpness * shapeInfluence * 0.9,
                -3.6, 3.6
            )
            puck.vel.x = puck.vel.x + tx * slice
            puck.vel.y = puck.vel.y + ty * slice
        end

        -- Minimum exit speed guarantee
        local minExitSpeed = 9.0
        local exitSpeed = puck.vel.x * nx + puck.vel.y * ny
        local currentSpeed = vecLen(puck.vel.x, puck.vel.y)
        if exitSpeed > 0 and currentSpeed < minExitSpeed then
            puck.vel.x = puck.vel.x + nx * (minExitSpeed - currentSpeed)
            puck.vel.y = puck.vel.y + ny * (minExitSpeed - currentSpeed)
        end
    end

    -- Clamp puck speed
    local cvx2, cvy2 = limitVelocity(puck.vel.x, puck.vel.y, config.maxPuckSpeed)
    puck.vel.x = cvx2
    puck.vel.y = cvy2

    -- ── Build collision info ──
    local info = {
        body      = label,
        normal    = { x = nx, y = ny },
        edgeIndex = edgeIndex,
        impulse   = impulse,
        sharpness = sharpness,
        mode      = mode,
    }

    return info
end

return M

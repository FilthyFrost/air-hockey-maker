# Air Hockey 3D — Mutant Edition 完整游戏设计文档 (GDD)

> 本文档是 TapTap Maker（星火编辑器 / UrhoX 引擎）移植版的**完整技术参考**。
> 所有数学公式、算法、数值、逻辑关系均在此记录。
> 当代码有任何疑问时，以本文档为准。

---

## 1. 游戏概述

**名称**: Air Hockey 3D — Mutant Edition  
**类型**: 3D 空气曲棍球 + DNA 变异球拍 + 技能系统  
**平台**: TapTap Maker（浏览器 WASM / iOS / Android）  
**视角**: 3D 俯视（Y 轴正上方摄像机）  
**对局时长**: 1-3 分钟  
**模式**: 单人 vs AI / 多人 PvP（后台匹配无缝切换）

### 核心卖点

玩家不是在玩普通空气曲棍球——手里的球拍是 DNA 突变生成的奇形怪状武器。不同形状决定不同的主动技能，越畸形的球拍技能越强但越不可控。这是一个"高风险高回报"的赌博式设计，非常适合直播和分享。

---

## 2. 坐标系与场地

### 2.1 坐标系

```
     AI 半场 (y < 0)
  ┌──────────────────┐  y = -10 (tableL/2)
  │      ▥ 球门      │  
  │                  │  x = -5 ← → x = +5
  │     (0,0) 中心   │
  │                  │
  │      ▥ 球门      │
  └──────────────────┘  y = +10 (tableL/2)
     玩家半场 (y > 0)
```

- **X 轴**: 左负右正
- **Y 轴**: AI 端为负，玩家端为正（注：在 3D 场景中 Y 是高度轴，桌面上的"上下"映射到 Z 轴。这里的 "y" 指桌面平面上的纵向坐标，在 UrhoX 3D 中对应 Z 轴）
- **原点**: 桌面中心

### 2.2 场地参数

| 参数 | 值 | 说明 |
|------|-----|------|
| `tableW` | 10 | 桌面宽度（X 轴方向） |
| `tableL` | 20 | 桌面长度（Y 轴方向） |
| `goalWidth` | 3.6 | 球门宽度（居中） |
| `innerRadius` | 2.0 | 桌面圆角半径 |
| `railWidth` | 1.0 | 边框宽度 |

### 2.3 玩家活动范围

| 玩家 | X 范围 | Y 范围 |
|------|--------|--------|
| 人类玩家 | [-4.2, +4.2] | [1.0 + paddleRadius, 9.0 - paddleRadius] |
| AI | [-4.2, +4.2] | [-8.65, -1.15] |

---

## 3. 物理引擎

### 3.1 核心参数

```lua
physicsHz         = 120        -- 物理更新频率
dt                = 1/120      -- 每步时间（~8.33ms）
puckRadius        = 0.6        -- 球的碰撞半径（基础值）
puckMass          = 1.0        -- 球的质量
linearDrag        = 0.012      -- 空气阻力系数（极低 = 类似空气曲棍球的滑行感）
surfaceMicroFriction = 0.0     -- 表面微摩擦（当前为0）
wallRestitution   = 0.93       -- 墙壁弹性系数
paddleRestitutionBase = 0.96   -- 球拍基础弹性
tangentFriction   = 0.018      -- 切向摩擦
paddleVelocityTransfer = 0.85  -- 球拍速度传递率
maxPuckSpeed      = 38.0       -- 球速度上限
maxStrikeSpeed    = 48.0       -- 输入速度上限
strikeVelocityScale = 1.65     -- 击球速度放大倍数
sleepSpeed        = 0.008      -- 低于此速度球停止
collisionSkin     = 0.02       -- 碰撞皮肤缓冲距离
strikeMemoryDecay = 8.5        -- 击球记忆衰减率
```

### 3.2 球拍移动算法（指数弹簧）

球拍不是瞬移到手指位置，而是使用指数弹簧平滑跟踪：

```
// 每物理步
prevPos = pos                           // 保存前一帧位置
desired = targetPos - pos               // 目标偏移
response = 1 - exp(-paddle.response * dt)  // 响应系数（越大越灵敏）
step = desired * response               // 本帧步进
maxStep = paddle.maxSpeed * dt           // 速度限制
if |step| > maxStep: step = normalize(step) * maxStep
pos = pos + step                        // 更新位置
vel = step / dt                         // 推导速度
```

**球拍参数**（由 DNA 属性决定）：
```
maxSpeed = 28 + moveSpeed/100 * 10      // 范围 28-38
response = 72 + control/100 * 26         // 范围 72-98
radius   = max(0.88, boundsRadius)       // 使用 DNA 形状的包围半径
```

### 3.3 球的运动

每物理步：
```
prevPos = pos
pos = pos + vel * puckDt                // puckDt = dt * slowFactor（慢动作时）
drag = exp(-(linearDrag + surfaceMicroFriction) * dt)
vel = vel * drag                        // 空气阻力
if |vel| < sleepSpeed: vel = (0, 0)     // 低速停止
```

### 3.4 墙壁反弹

**X 方向墙壁**（左右边界）:
```
xLimit = tableW/2 - puckRadius
if |pos.x| > xLimit:
    side = sign(pos.x)
    pos.x = side * xLimit
    if vel.x * side > 0:
        vel.x = -side * |vel.x| * wallRestitution
    else:
        vel.x = vel.x * wallRestitution
    播放墙壁音效(intensity = min(1, |wallSpeed| / 20))
```

**Y 方向**（上下边界 + 球门检测）:
```
yLimit = tableL/2 - puckRadius
if |pos.y| > yLimit:
    if |pos.x| < goalWidth/2:
        → 进球（球进入球门区域）
        如果 pos.y < 0: AI 丢分（玩家得分）
        如果 pos.y > 0: 玩家丢分
    else:
        → 墙壁反弹（同 X 方向逻辑）
```

### 3.5 球大小动态碰撞同步

球的视觉大小会被技能改变（`puckSizeMut`），碰撞半径必须同步：
```
// 每物理步开头
puck.radius = baseRadius * juice.puckSizeMut
```

`puckSizeMut` 的值由球拍大小决定：
- sizeTier 4: puckSizeMutTarget = 1.3 + (4-3) * 0.35 = 1.65
- sizeTier 5: puckSizeMutTarget = 1.3 + (5-3) * 0.35 = 2.0
- sizeTier 2: puckSizeMutTarget = 0.75 - (3-2) * 0.15 = 0.6
- sizeTier 1: puckSizeMutTarget = 0.75 - (3-1) * 0.15 = 0.45
- sizeTier 3: puckSizeMutTarget = 1.0（不变）

视觉过渡公式（每帧渲染时）：
```
puckSizeMut += (puckSizeMutTarget - puckSizeMut) * 0.06  // 平滑趋近
puckSizeMutTarget += (1.0 - puckSizeMutTarget) * 0.008    // 缓慢回归 1.0
```

### 3.6 香蕉弧线球

高不对称度球拍击球后，球会在空中弯曲：
```
if |puckCurve| > 0.1 AND |vel| > 2:
    perp = (-vel.y, vel.x)              // 垂直于运动方向
    perp = normalize(perp)
    vel += perp * puckCurveDir * puckCurve * dt
    puckCurve = puckCurve * puckCurveDecay  // 0.97/帧衰减
else:
    puckCurve = 0
```

弧线设置（在碰撞时）：
```
if symmetryTier > 3:
    t = chaosT
    curveStrength = (symmetryTier - 3) / 9
    puckCurve = curveStrength * intensity * 14
    puckCurveDir = sign(contactVelocity.dot(tangent)) 或随机
```

### 3.7 击球速度衰减

玩家的击球速度不是瞬时值，而是有记忆的指数衰减：
```
strikeDecay = exp(-strikeMemoryDecay * dt)  // ≈ exp(-8.5 / 120) ≈ 0.932/步
inputVel *= strikeDecay
strikeVel *= strikeDecay
```

---

## 4. 碰撞检测算法

### 4.1 五阶段碰撞流水线

```
阶段1: 广相排除 → 距离检查（boundsRadius 圆）
阶段2: 法线选择 → 100% 形状法线（玩家）/ 圆法线（AI）
阶段3: 穿透修正 → 形状表面距离（玩家）/ 圆距离（AI）
阶段4: 精确守卫 → 确认球真的碰到形状边缘
阶段5: 冲量响应 → 速度更新、摩擦、切片效果
```

### 4.2 阶段1：广相排除

```
centerDelta = puck.pos - paddle.pos
minDist = puck.radius + paddle.radius       // paddle.radius = boundsRadius
maxDist = minDist + max(0.12, |puck.vel| * dt)
if |centerDelta|² > maxDist²: 跳过（不碰撞）
```

### 4.3 阶段2：法线选择

**AI 球拍**（圆形）：
```
circleNormal = normalize(centerDelta)
normal = circleNormal
mode = "arcade-circle"
```

**玩家球拍**（多边形形状）：
```
localCenter = puck.pos - paddle.pos
shapeContact = findNearestShapeSurface(localCenter, profile)
shapeNormal = normalize(shapeContact.normal)

// 确保法线朝外（与圆法线同向）
if dot(shapeNormal, circleNormal) < -0.15:
    shapeNormal = -shapeNormal

if dot(shapeNormal, circleNormal) > 0.01:
    normal = shapeNormal              // 100% 形状法线！不混合圆！
    mode = "hybrid-shape"
else:
    normal = circleNormal             // 法线不可靠，回退到圆
```

### 4.4 阶段3：穿透修正

**AI（圆形）**：
```
penetration = minDist - dist
if penetration > 0:
    puck.pos += circleNormal * (penetration + collisionSkin)
```

**玩家（形状）**：
```
if shapeContact.inside OR shapeContact.distance < puck.radius:
    shapePen = puck.radius - shapeContact.distance
    if shapePen > 0:
        puck.pos += normal * (shapePen + collisionSkin)
```

### 4.5 阶段4：精确守卫

```
// 重新计算球到最近形状边缘的距离
sc2 = findNearestShapeSurface(puck.pos - paddle.pos, profile)
if sc2.distance > puck.radius + collisionSkin * 2 AND NOT sc2.inside:
    return  // 球还没碰到形状边缘，跳过冲量计算
```

这个守卫确保球**严格在形状边缘上**才触发碰撞，而不是在 boundsRadius 圆的范围内就触发。

### 4.6 阶段5：冲量计算

```
// 接触速度 = 球拍速度 + 击球速度
contactVel = paddle.vel + paddle.strikeVel * (isPlayer ? 0.72 : 0.18)
contactVel = clamp(contactVel, maxStrikeSpeed)

// 有效球拍速度
effectivePaddleVel = contactVel * material.velocityTransfer

// 相对速度
relVel = puck.vel - effectivePaddleVel
normalSpeed = dot(relVel, normal)
paddlePush = max(0, dot(contactVel, normal))

// 冲量条件
if normalSpeed < 0 OR paddlePush > 0.1:
    restitution = clamp((material.restitution + puck.restitution) * 0.5, 0.9, 1.0)
    impulse = max(0, -(1 + restitution) * normalSpeed) + paddlePush * 0.75
    impulse = min(impulse, maxPuckSpeed * 1.05)
    puck.vel += normal * impulse
```

### 4.7 切向摩擦

```
tangent = (-normal.y, normal.x)
tangentSpeed = dot(puck.vel - contactVel, tangent)
puck.vel -= tangent * tangentSpeed * material.friction
```

### 4.8 形状切片效果（hybrid-shape 模式下）

```
cvTangent = dot(contactVel, tangent)
signVal = sign(cvTangent) 或 sign(normal.x) 或 1
slice = clamp(
    cvTangent * paddle.shapeSpin * 0.09
    + signVal * sharpness * paddle.shapeInfluence * 0.9,
    -3.6, 3.6
)
puck.vel += tangent * slice
```

### 4.9 最小出射速度

```
minExitSpeed = 9.0
exitSpeed = dot(puck.vel, normal)
if exitSpeed > 0 AND |puck.vel| < minExitSpeed:
    puck.vel += normal * (minExitSpeed - |puck.vel|)
```

### 4.10 findNearestShapeSurface 算法

```
function findNearestShapeSurface(localCenter, profile):
    inside = pointInPolygon(localCenter, profile.localPoints)
    best = nil
    
    for each segment in profile.segments:
        point = closestPointOnSegment(localCenter, segment.a, segment.b)
        delta = localCenter - point
        dist = |delta|
        
        if dist > 1e-6:
            normal = delta / dist
        else:
            normal = segment.normal
        
        // 外部点：如果计算法线强烈反对边法线，使用边法线
        if NOT inside AND dot(normal, segment.normal) < -0.35:
            normal = segment.normal
        
        if best == nil OR dist < best.distance:
            best = {point, normal, edgeIndex, sharpness, distance, inside}
    
    return best
```

---

## 5. DNA 球拍生成系统

### 5.1 DNA 参数

```lua
dna = {
    seed = 888,           -- PRNG 种子（决定随机形状细节）
    sides = 0,            -- 形状边数: 0(圆),3,4,5,6,8,10,12
    sizeTier = 3,         -- 大小等级: 1-5
    symmetryTier = 1,     -- 不对称度: 1-12（越高越畸形）
    patternTier = 1,      -- 花纹: 1-5
    hue = 180,            -- 色相: 0-360
}
```

### 5.2 PRNG（确定性随机数）

使用 Splitmix 风格哈希算法，确保同一 seed 在所有平台生成相同球拍：

```
function PRNG.next():
    seed = (seed + 0x6D2B79F5) & 0xFFFFFFFF
    t = seed
    t = imul(t ^ (t >>> 15), t | 1)
    t = t ^ (t + imul(t ^ (t >>> 7), t | 61))
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
```

注：`imul` 是 32 位整数乘法，`>>>` 是无符号右移。Lua 中需要用 `bit32` 库实现。

### 5.3 顶点生成

```
baseRadius = 5.5
scaleMap = {[1]=0.8, [2]=0.9, [3]=1.0, [4]=1.12, [5]=1.25}
dnaScaleFactor = 0.1454

sides_actual = (sides == 0) ? 12 : sides
t = (symmetryTier - 1) / 11            // 归一化不对称度 0-1

for i = 0 to sides_actual - 1:
    angle = (i / sides_actual) * 2π + (rng.next() - 0.5) * t * 0.5
    r = baseRadius * (1 + (rng.next() - 0.5) * t * 1.5) * scaleMap[sizeTier]
    point = (cos(angle) * r, sin(angle) * r)
    
// 如果 sides == 0（圆形），用 Catmull-Rom 样条插值到 72 个点

// 最终坐标乘以 dnaScaleFactor 转换到碰撞空间
collisionPoint = (point.x * dnaScaleFactor, -point.y * dnaScaleFactor)
```

### 5.4 属性计算

设 `s = sizeTier`, `sd = sides（实际边数）`, `t = symmetryTier`:

```
moveSpeed       = 100 - (s - 1) * 15                              // 55-100
defenseCoverage = 40 + (s - 1) * 15                                // 40-100
control         = 20 + (sd - 3)/9 * 40 + (12 - t)/11 * 40         // 20-100
angleThreat     = 100 - (sd - 3)/9 * 40 - (12 - t)/11 * 40        // 0-100
selfRisk        = 100 - (12 - t)/11 * 60 - (sd - 3)/9 * 20        // 20-100
```

### 5.5 碰撞轮廓构建

从顶点生成碰撞数据：

```
segments = []
for i = 0 to n-1:
    a = points[i]
    b = points[(i+1) % n]
    edge = b - a
    edgeLen = |edge|
    normal = (edge.y / edgeLen, -edge.x / edgeLen)  // 右手法则外法线
    segments.push({a, b, normal, index=i, sharpness})

boundsRadius = max(|point| for all points)
```

**锐度（sharpness）计算**：
```
prevNormal = segments[i-1].normal
currNormal = segments[i].normal
turn = 1 - dot(prevNormal, currNormal)    // 0 = 平行，2 = 完全翻转
chaos = chaosT                             // 混沌因子
sharpness = clamp(turn * 0.65 + chaos * 0.35, 0, 1)
```

### 5.6 形状影响系数

```
shapeInfluence = clamp(
    0.18 + angleThreat/100 * 0.38 + selfRisk/100 * 0.22,
    0.22, 0.76
)

shapeSpin = clamp(
    angleThreat/100 * 0.28 + selfRisk/100 * 0.22,
    0.04, 0.42
)
```

### 5.7 材质参数

```
material.restitution      = clamp(0.96 + angleThreat/100 * 0.04, 0.94, 1.0)
material.friction         = clamp(0.018 + (1 - control/100) * 0.018, 0.012, 0.045)
material.velocityTransfer = clamp(0.85 + moveSpeed/100 * 0.1, 0.58, 0.72)
```

注：高 angleThreat → 弹性更高（球弹得更快），低 control → 摩擦更大（球偏转更多），高 moveSpeed → 速度传递更高。

### 5.8 显示名称

```lua
patternNames = {
    [1] = "元气波点",
    [2] = "清爽条纹",
    [3] = "野餐棋盘格",
    [4] = "软糖波浪",
    [5] = "动森同心圆",
}

function getSanityName(symmetryTier):
    if tier <= 2:  return "标准"
    if tier <= 5:  return "轻微突变"
    if tier <= 8:  return "明显突变"
    if tier <= 10: return "严重突变"
    return "基因突变"

-- 显示格式："{getSanityName}的{sides==0 ? '圆盘' : sides..'角突变'}"
-- 例如："严重突变的3角突变"
```

---

## 6. 技能系统

### 6.1 形状 → 技能映射

每种球拍形状对应一个唯一主动技能。**形状即技能**——技能的功能与形状的物理特征直觉对应。

| 边数 | 形状 | 技能名 | 直觉逻辑 | 基础CD |
|------|------|--------|----------|--------|
| 0 | 圆形 | 旋涡场 | 圆=旋转=涡流 | 6s |
| 3 | 三角 | 急冻射线 | 三角=箭头=发射 | 5s |
| 4 | 方形 | 沼泽 | 方块=沉重=黏滞 | 6s |
| 5 | 五边 | 裂变 | 五芒星=分裂能量 | 7s |
| 6 | 六边 | 蜂巢陷阱 | 蜂巢=困住猎物 | 6s |
| 8 | 八边 | 时停(慢动作) | STOP标志=停止 | 8s |
| 10 | 十边 | 冰道 | 多边=光滑=冰面 | 5s |
| 12 | 十二边 | 镜像突袭 | ≈圆=传送门环 | 7s |

### 6.2 混沌曲线系统

`symmetryTier` 不仅影响形状，还决定技能的风险/收益比：

```
chaosT = (symmetryTier - 1) / 11          // 归一化到 0.0 ~ 1.0

// 收益曲线（后期加速）
chaosB(base, range) = base + range * chaosT^1.5

// 风险曲线（也加速，但稍慢）
chaosR(base, range) = base + range * chaosT^1.3
```

**示例：symmetryTier 从 1 到 12 的 chaosT 值和效果倍数：**

| tier | chaosT | t^1.5（收益） | t^1.3（风险） |
|------|--------|--------------|--------------|
| 1 | 0.000 | 0.000 | 0.000 |
| 2 | 0.091 | 0.027 | 0.043 |
| 3 | 0.182 | 0.078 | 0.107 |
| 4 | 0.273 | 0.143 | 0.182 |
| 5 | 0.364 | 0.220 | 0.264 |
| 6 | 0.455 | 0.307 | 0.351 |
| 7 | 0.545 | 0.403 | 0.441 |
| 8 | 0.636 | 0.507 | 0.534 |
| 9 | 0.727 | 0.620 | 0.630 |
| 10 | 0.818 | 0.740 | 0.729 |
| 11 | 0.909 | 0.867 | 0.831 |
| 12 | 1.000 | 1.000 | 1.000 |

### 6.3 冷却时间公式

```
actualCooldown = baseCd * (0.7 + sizeTier * 0.12)
```

| sizeTier | 倍率 | 示例（baseCd=6） |
|----------|------|-----------------|
| 1 | 0.82 | 4.92s |
| 2 | 0.94 | 5.64s |
| 3 | 1.06 | 6.36s |
| 4 | 1.18 | 7.08s |
| 5 | 1.30 | 7.80s |

### 6.4 八种技能详细设计

---

#### 技能 0：旋涡场 (Vortex Field)

**激活**: 按下后进入 2 秒绘制模式  
**效果**: 球拍移动路径上每 4 物理步（~33ms）生成一个旋涡区域  
**区域行为**: 球进入旋涡区域时，受到垂直于运动方向的力，轨迹被弯曲  

**参数**:
```
区域半径 = 0.8 + 1.2 * chaosT^1.3
弯曲力 = 3 + 12 * chaosT^1.5
区域持续 = 3.0 秒
```

**弯曲力公式（每物理步）**:
```
toPuck = puck.pos - zoneCenter
perp = normalize(-toPuck.y, toPuck.x)   // 垂直于连线
puck.vel += perp * force * dt
```

**关键**: 每帧只应用一次（即使在多个重叠区域内），取最强区域。

---

#### 技能 3：急冻射线 (Freeze Ray)

**激活**: 瞬间从球拍位置向 AI 方向发射一道光线  
**效果**: 光线碰墙反弹，命中 AI 球拍或球则冻结目标  

**参数**:
```
射线速度 = 14 + 16 * chaosT^1.2
最大弹墙次数 = floor(1 + 4 * chaosT^1.3)
冻结时长 = chaosB(0.8, 1.8)
射线存活时间 = 3.5 秒
自冻概率 = chaosT^1.8        // tier 1 = 0%, tier 12 = 100%
```

**命中检测**:
```
if distance(ray.pos, ai.pos) < ai.radius + 0.3: 冻结 AI
if distance(ray.pos, puck.pos) < puck.radius + 0.2: 冻结球（球速度归零，冻结时长 = freezeDur × 0.8）
if canHitSelf AND bounces > 0 AND distance(ray.pos, player.pos) < player.radius + 0.3:
    冻结自己（眩晕 = freezeDur * 0.6）
```

**冻结效果**:
- AI 被冻结: `aiFrozenTimer > 0` 期间 AI 不动
- 球被冻结: `puckFrozenTimer > 0` 期间球不动
- 自己被冻结: `stunTimer > 0` 期间玩家不能移动

**视觉**: 发光蓝色球体头部 + 18 个粒子拖尾 + 被冻目标外覆 3D 半透明冰块

---

#### 技能 4：沼泽 (Swamp)

**激活**: 按下后进入 2 秒绘制模式  
**效果**: 球拍移动路径上每 4 物理步生成一个减速区域  

**参数**:
```
减速系数 = 0.5 - 0.35 * chaosT^1.5    // 低混沌=50%速度, 高混沌=15%速度
区域半径 = 0.6 + 1.0 * chaosT^1.2
区域持续 = chaosR(3, 3) 秒
自己也减速 = (chaosT > 0.4)
```

**减速公式（每物理步，单次应用）**:
```
minSpeed = 1.2
currentSpeed = |puck.vel|
if currentSpeed > minSpeed:
    dragPerStep = 1 - (1 - slowFactor) * 0.08
    puck.vel *= max(minSpeed / currentSpeed, dragPerStep)
```

**关键**: 即使多个沼泽区域重叠，每帧只应用一次减速（防止指数衰减到零）。

---

#### 技能 5：裂变 (Fission)

**激活**: 下一次击球时球分裂成多个  
**效果**: 激活后设置 `fissionArmed = true`。当玩家球拍碰到球时，生成额外的球  

**参数**:
```
分裂数 = floor(2 + 2 * chaosT^1.5)    // 低混沌=2个, 高混沌=4个
扇形角度 = (15 + 35 * chaosT^1.3)°
```

**额外球生成**:
```
baseAngle = atan2(mainVel.y, mainVel.x)
for i = 1 to count-1:
    offset = i * spreadAngle / count * (i%2==0 ? 1 : -1)
    angle = baseAngle + offset
    speed = |mainVel| * (0.7 + random() * 0.3)
    fissionPuck.vel = (cos(angle) * speed, sin(angle) * speed)
    fissionPuck.radius = puckRadius * 0.9
    fissionPuck.life = 4.0 秒
```

**裂变球规则**:
- 与墙壁碰撞会反弹
- 可以进球得分！（与真球一样计分）
- 4 秒后或进球后消失
- 不与球拍碰撞（只做墙壁和球门检测）

---

#### 技能 6：蜂巢陷阱 (Honeycomb Trap)

**激活**: 在球拍当前位置放置一个六边形陷阱  
**效果**: 球进入陷阱后被捕获，弹射数次后高速弹出  

**参数**:
```
陷阱半径 = 1.0 + 0.5 * chaosT
陷阱持续 = 8.0 秒
内部弹射次数 = floor(2 + 4 * chaosT^1.3)
弹出速度倍率 = 1.5 + 1.5 * chaosT^1.5
弹出角度偏差 = (10 + 50 * chaosT^1.4)°
```

**捕获行为**:
```
捕获时间 = 0.3 + 0.2 * trapBounces
捕获期间: 球在陷阱中心振动（随机偏移 ±0.3），速度为零
时间到: 
    launchAngle = atan2(capturedVel) + random(-1,1) * angleDev
    launchSpeed = |capturedVel| * launchSpeedMul
    puck.vel = (cos(launchAngle), sin(launchAngle)) * launchSpeed
```

---

#### 技能 8：时停 / 慢动作 (Za Warudo Style)

**这不是完全冻结！是慢动作 + 势能累积。**

**激活**: 世界减速到 8%，玩家正常速度  
**效果**: 玩家可以在慢动作中多次击球，累积势能。结束时释放所有能量  

**参数**:
```
慢动作持续 = chaosB(1.2, 2.0) 秒
世界速度因子 = 0.08（球和AI以8%速度运动）
最大累积能量 = chaosB(25, 35)
```

**慢动作期间**:
```
puckDt = dt * 0.08        // 球以8%速度移动
AI.maxSpeed = 2            // AI爬行
玩家正常移动
```

**势能累积（每次击球时）**:
```
storedHits += 1
storedImpulse += normal * impulse    // 累积方向
storedEnergy += impulse * 1.2        // 累积能量
```

**结束时释放**:
```
if storedEnergy > 2:
    dir = normalize(storedImpulse) 或 (0, -1)
    releaseSpeed = min(storedEnergy, maxEnergy)
    puck.vel += dir * releaseSpeed
    屏幕震动(0.2 + releaseSpeed / 30)
```

**视觉**: 蓝色滤镜（透明度随累积击球次数加深），球发光增强，球体积增大（每多打一次 +8%）

**直播高光预测**: 玩家在慢动作中疯狂连击球 5-6 次，累积巨大能量 → 时停结束 → 球以导弹般速度飞向对面 → 如果算好角度就是完美得分，如果角度错了就飞进自己门。

---

#### 技能 10：冰道 (Ice Trail)

**激活**: 按下后进入 2 秒模式，**球的运动轨迹**（不是球拍）变成冰面  
**效果**: 未来球经过冰面时加速  

**参数**:
```
加速倍率 = 1.3 + 1.2 * chaosT^1.5
区域半径 = 0.5 + 1.0 * chaosT^1.3
区域持续 = chaosR(3, 4) 秒
```

**加速公式（每物理步，单次应用）**:
```
maxBoostPerFrame = 1 + (speedMul - 1) * dt * 2
puck.vel *= min(maxBoostPerFrame, speedMul)
clampPuckSpeed()
```

**关键区别**: 冰道跟踪的是**球的位置**而不是球拍位置。激活后球走过的路径变成冰面。

---

#### 技能 12：镜像突袭 (Mirror Rush)

**激活**: 球拍瞬移到对面半场的镜像位置  
**效果**: 可以在对手区域干扰/直接击球  

**参数**:
```
持续时间 = chaosB(0.8, 1.2) 秒
坐标偏移随机量 = 2.5 * chaosT^1.5    // 高混沌=传送位置不准
结束后眩晕 = 0.3 秒
```

**传送逻辑**:
```
offsetX = (random() - 0.5) * 2 * 2.5 * chaosT^1.5
origPos = player.pos                    // 保存原位置
player.pos = (pos.x + offsetX, -pos.y)  // Y 轴翻转
```

**持续期间**: 玩家活动范围扩展到整张桌面 `y: [-8.65, 9.0 - radius]`

**结束时**:
```
player.pos = origPos                    // 瞬移回来
stunTimer = 0.3                         // 短暂眩晕
```

**直播高光预测**: 传送到对手球门口精确一击 → 进球！或者高混沌下传送到犄角旮旯，自己家完全空防 → 被进球。

---

## 7. 场地效果系统

### 7.1 效果池

最大同时存在 40 个场地效果。超出时移除最旧的。

### 7.2 效果类型

| 类型 | 颜色 | 透明度 | 行为 |
|------|------|--------|------|
| swamp | 深棕 #3d2b1f | 0.35 | 减速球 |
| ice | 浅蓝 #88ccff | 0.3 | 加速球 |
| vortex | 紫色 #9944ff | 0.3 | 弯曲球轨迹（旋转渲染） |
| trap | 橙色 #ffaa00 | 0.4 | 捕获球→弹射 |
| ray | 亮蓝 #44ddff | 0.9 | 射线投射物 |

### 7.3 单次应用原则

沼泽、冰道、旋涡效果在每个物理步中**只应用一次**，即使球同时在多个同类区域内。这防止了多个重叠区域导致效果指数叠加。

实现方式：先遍历所有效果，标记球所在的各类型区域（只标记一个最强的），然后在循环外统一应用。

---

## 8. 视觉反馈（Juice）系统

### 8.1 屏幕震动

```
触发: 碰撞时 shakeIntensity = 0.06 + intensity * 0.22
衰减: 每帧 *= 0.88
阈值: < 0.005 时停止
应用: camera.x += random(-1,1) * shakeIntensity
      camera.z += random(-1,1) * shakeIntensity
```

### 8.2 击球冻结帧（Hitstop）

```
触发: impulse > 14 时 hitFreezeFrames = round(2 + intensity * 2)
效果: 跳过整个物理累积器循环（不是每个子步）
频率: 按帧率衰减（~60Hz），不是物理步率（120Hz）
慢动作期间不触发
```

### 8.3 击球闪光

```
puck emissive: hitFlashPuck, 每帧 *= 0.82
player emissive: hitFlashPlayer, 每帧 *= 0.82
颜色: puck emissive = (v*0.8, v*0.85, v)  // 白偏蓝
```

### 8.4 击球缩放脉冲

```
puck: hitScalePuck = 1.0 + intensity * 0.15, 每帧 += (1.0 - current) * 0.18
player: hitScalePlayer = 1.0 + intensity * 0.18, 同上
```

### 8.5 进球效果

```
shakeIntensity = 0.5
goalFlash = 1.0（全屏白色闪光，每帧 *= 0.88）
cameraZoomOffset = 2.5（相机拉近，每帧 *= 0.88）
重置 puckCurve 和 puckSizeMutTarget
```

### 8.6 屏幕倾斜

```
触发: selfRisk > 50 时
角度: random(-1,1) * (selfRisk-50)/50 * intensity * 6 度
衰减: 每帧 *= 0.9
应用: canvas容器 CSS transform rotate + scale
```

### 8.7 球速拖尾

```
条件: |puck.vel| > 6
实现: 12 个小球体，记录最近 12 帧的球位置
透明度: (1 - i/count) * min(1, speed/18) * 0.7
大小: 1 - i/12 * 0.6
颜色: 金黄色 #ffcc44
```

### 8.8 幽灵分身球（三角形专属）

```
条件: sides == 3 AND intensity > 0.2
生成: 2 个半透明假球
方向: 主球方向 ± random * 0.6 + (±0.25)
速度: |puckVel| * (0.7 + random * 0.3)
持续: 0.6 + random * 0.3 秒
颜色: 蓝紫色 #8888ff, 透明度 0.45
带旋转和抖动效果
```

### 8.9 粒子系统

```
池大小: 40 个粒子
生成: 碰撞时 6 + intensity * 8 个
方向: 法线方向 ± 0.4π 扇形
速度: 4 + random * 12 * intensity
垂直弹射: vy = 2 + random * 4
重力: vy -= 18 * dt
持续: 0.2 + random * 0.15 秒
白色球体, 透明度随生命衰减
```

---

## 9. AI 行为

### 9.1 基本追踪

```
if 球在AI半场 (puck.y < 0):
    targetPos.x = puck.x * 0.86
    targetPos.y = puck.y - 1.1
else:
    targetPos = (0, -5.8)         // 回到防守位

targetPos.x = clamp(targetPos.x, -4.2, 4.2)
targetPos.y = clamp(targetPos.y, -8.65, -1.15)
```

### 9.2 角落防卡

```
nearCorner = 球在AI半场 AND |puck.x| > xLimit-1.5 AND puck.y < -(yLimit-2.5)
isStuck = nearCorner AND |puck.vel| < 3.0

if isStuck: cornerStuckFrames++
else: cornerStuckFrames = max(0, cornerStuckFrames - 3)

if cornerStuckFrames > 60:
    退回中路 targetPos = (0, -4.5)
    if cornerStuckFrames > 120 AND |puck.vel| < 1.5:
        推球: puck.vel.x += -sign(puck.x) * 3.0, puck.vel.y += 2.0
        cornerStuckFrames = 0
elif nearCorner:
    cornerAvoid = -sign(puck.x) * 1.2
    targetPos.x += cornerAvoid
```

### 9.3 AI 球拍参数

```
radius = 0.86（固定）
maxSpeed = 15
response = 52
碰撞模式 = "arcade-circle"（纯圆形，不做形状碰撞）
```

---

## 10. 音效系统

### 10.1 球拍击球音（形状感知）

| 形状 | 音色 | 描述 |
|------|------|------|
| 圆(0)/多边(>4) | 噪音爆发 + 三角波 | 正常 "thwack" |
| 三角(3) | 正弦高频 + 短噪音 | 金属叮当声 |
| 方(4) | 低频正弦 + 三角波 | 沉闷重击 |
| 不规则(symTier>7) | 随机选择 | 橡皮鸭叫/弹簧弹射/玻璃碎裂/卡通撞击 |

所有音效的音量和音高随 `intensity`（碰撞强度）缩放。强击时额外叠加低频 bass (80Hz)。

### 10.2 墙壁反弹音

短促正弦波下滑: 600+intensity*400 Hz → 200 Hz, 持续 50ms

### 10.3 进球音

- 玩家得分: 上行琶音 [440, 554, 659, 880] Hz, 间隔 80ms
- 对手得分: 下行琶音 [440, 370, 311, 220] Hz, 间隔 100ms

---

## 11. 多人网络架构

### 11.1 模式

- `MODE_AI`: 客户端本地运行全部物理 + AI。玩家打开游戏立即开始。
- `MODE_PVP`: 服务端权威。客户端只负责输入和渲染。

### 11.2 匹配流程

```
玩家打开游戏 → 立即进入 AI 对战
              → 后台自动匹配（平台处理）
              → 匹配成功: "ServerReady" 事件
              → 玩家接受 → 切换 MODE_PVP
              → 从此物理由服务端驱动
```

### 11.3 输入传输

客户端每帧写入 UrhoX controls:
```
connection.controls.yaw    = paddleX     // float
connection.controls.pitch  = paddleZ     // float  
connection.controls.buttons = useSkill ? 1 : 0  // bit flag
```

### 11.4 状态广播（服务端→客户端，20Hz）

```json
{
    "bx": 0.5, "bz": 1.2,              // 球位置
    "bvx": 3.0, "bvz": -5.0,           // 球速度（用于插值）
    "p1x": 0.0, "p1z": -3.5,           // 玩家1 球拍位置
    "p1r": 0.35, "p1fr": 0,            // 玩家1 半径/冻结状态
    "p2x": 0.0, "p2z": 3.5,            // 玩家2 球拍位置
    "p2r": 0.35, "p2fr": 0,            // 玩家2 半径/冻结状态
    "l1": 5, "l2": 5,                  // 双方生命
    "sc": "", "w": 0                   // 得分事件/赢家
}
```

### 11.5 坐标镜像

Slot 2 的客户端需要镜像所有数据：
```
所有 z 值 *= -1
所有 vz 值 *= -1
交换 p1/p2（我的数据变 p1 显示在下方）
交换 l1/l2
```

### 11.6 服务端关键规则

- 无头运行（无渲染/UI/输入）
- 纯逻辑：物理 + 碰撞 + 技能 + AI
- 20Hz 广播（不是每帧）
- 最多 2 人，先来 Slot 1
- Game Over 后 5 秒自动重开
- 断线判负

---

## 12. 主循环顺序

### 12.1 客户端 AI 模式（每物理步 120Hz）

```
1. 检查 hitstop（跳过整个物理步）
2. 同步球碰撞半径 (syncPuckRadius)
3. 更新技能 (updateSkill)
4. 更新场地效果 (updateFieldEffects)
5. 更新裂变球 (updateFissionPucks)
6. 击球速度衰减 (strikeMemoryDecay)
7. 移动玩家球拍（如果不在眩晕中）
8. AI 行为 + 移动 AI 球拍（如果不被冻结；慢动作时限速）
9. 移动球（如果不被冻结；应用慢动作因子）
10. 香蕉弧线球 (applyBananaCurve)
11. 碰撞检测：球 vs 玩家球拍
12. 碰撞检测：球 vs AI 球拍
13. 碰撞果汁触发（震动/闪光/缩放/弧线/幽灵球/裂变/大小变异/屏幕倾斜/慢动作累积）
14. 墙壁反弹 + 进球检测 (containPuckOrScore)
15. 墙壁音效触发
16. 进球处理（减生命/重置回合/结束游戏）
```

### 12.2 帧循环（~60Hz 渲染）

```
1. 计算帧时间
2. 检查 hitstop（如果 hitFreezeFrames > 0: 跳过物理，只渲染）
3. 物理累积器: accumulator += frameSeconds
4. while accumulator >= dt: 执行一次物理步, accumulator -= dt
5. 更新 Juice 衰减 (updateJuice)
6. 同步 3D 对象位置 (syncPositions)
7. 处理音效队列 (processSoundQueue)
8. 更新 HUD
9. 渲染帧
```

---

## 13. 回合重置

当进球或需要重置时，以下状态全部清零：

```
-- 球
puck.pos = (0, 0)
puck.vel = (random(-0.7, 0.7), servesToPlayer ? 8.2 : -8.2)

-- 玩家
player.pos = (0, 6), player.targetPos = (0, 6)
player.vel = (0,0), player.inputVel = (0,0), player.strikeVel = (0,0)

-- AI
ai.pos = (0, -6), ai.targetPos = (0, -6)
ai.vel = (0,0)

-- 视觉
juice.puckCurve = 0, juice.puckSizeMut = 1.0, juice.screenTilt = 0
清空拖尾历史, 清空幽灵球, 清空场地效果, 清空裂变球
隐藏冰块特效, 隐藏射线光束

-- 技能
skill.active = false, skill.activeTimer = 0
skill.stunTimer = 0, skill.aiFrozenTimer = 0, skill.puckFrozenTimer = 0
skill.state = {}

-- AI 状态
cornerStuckFrames = 0
```

---

## 14. UrhoX 特有实现说明

### 14.1 需要 MAKER 用 UrhoX API 实现的部分

以下功能在 Lua 代码中标记为 `TODO(MAKER)`，需要用 UrhoX 的 API 完成：

1. **3D 场景创建** (TableBuilder.lua)
   - Scene, Camera (Y=26 俯视), Light
   - 桌面 mesh (白色 + 红线纹理)
   - 球拍/球的 mesh (StaticModel / CustomGeometry)
   - DNA 球拍的程序化 mesh 生成

2. **输入处理** (InputHandler.lua)
   - 触摸/鼠标事件 → 3D 射线 → 桌面平面交点
   - 使用 `input:GetTouch()` 或 `input:GetMousePosition()`
   - 射线检测: `camera:GetScreenRay()` + `ray:HitDistance(plane)`

3. **UI 系统** (HUD.lua)
   - Yoga Flexbox 布局
   - 菜单/HUD/技能按钮/冷却指示器

4. **音效** (SoundEngine.lua)
   - 可以用 AI 生成音效文件，或用 UrhoX 音频 API

5. **网络事件** (NetworkBridge.lua)
   - `SubscribeToEvent("ServerReady", ...)` 
   - `SendRemoteEvent("AH_State", ...)` 
   - `connection.controls.yaw/pitch/buttons`

### 14.2 纯 Lua 模块（不需要 UrhoX）

以下模块是纯 Lua 数学/逻辑，在标准 Lua 5.4 中可直接运行：

- Config.lua — 常量
- Physics.lua — 物理计算
- Collision.lua — 碰撞检测
- DNA.lua — DNA 生成（需要 bit32 库）
- Skills.lua — 技能逻辑
- AI.lua — AI 行为
- GameState.lua — 状态管理
- Juice.lua — 视觉反馈数据

---

## 15. 版本历史

| 版本 | 内容 |
|------|------|
| v1.0 | 基础空气曲棍球 + DNA 球拍 |
| v1.1 | 添加视觉反馈（屏幕震动、粒子、音效、拖尾） |
| v1.2 | AI 角落防卡修复 |
| v1.3 | 8 种形状技能系统 + 混沌曲线 |
| v1.4 | 碰撞系统升级：100% 形状法线 + 动态球半径 |
| v1.5 | 慢动作势能累积系统 + 急冻射线视觉升级 |
| v2.0 | TapTap Maker 移植 + 多人网络架构 |

-- PMC로 만든 인형. 세그먼트 + 관절 이음새(seam)
local P = {}
P.flipWinding = P.flipWinding or false
P.models, P.textures = {}, {}

local PMC_CLASS = "/Script/ProceduralMeshComponent.ProceduralMeshComponent"
local SCENE_CLASS = "/Script/Engine.SceneComponent"

local COLOR_MAT = "/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"
local UNLIT_MAT = "/Engine/EngineMaterials/Widget3DPassThrough_Opaque_OneSided.Widget3DPassThrough_Opaque_OneSided"
local ID = {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = {X = 0, Y = 0, Z = 0}, Scale3D = {X = 1, Y = 1, Z = 1}}

local function qaxis(ax, ay, az, deg)
  local h = math.rad(deg) * 0.5; local s = math.sin(h)
  return {ax * s, ay * s, az * s, math.cos(h)}
end
local function qmul(a, b)
  return {
    a[4]*b[1] + a[1]*b[4] + a[2]*b[3] - a[3]*b[2],
    a[4]*b[2] - a[1]*b[3] + a[2]*b[4] + a[3]*b[1],
    a[4]*b[3] + a[1]*b[2] - a[2]*b[1] + a[3]*b[4],
    a[4]*b[4] - a[1]*b[1] - a[2]*b[2] - a[3]*b[3]}
end
local function qrot(q, v)
  local x, y, z, w = q[1], q[2], q[3], q[4]
  local tx = 2 * (y * v[3] - z * v[2]); local ty = 2 * (z * v[1] - x * v[3]); local tz = 2 * (x * v[2] - y * v[1])
  return {v[1] + w * tx + (y * tz - z * ty), v[2] + w * ty + (z * tx - x * tz), v[3] + w * tz + (x * ty - y * tx)}
end
P.qaxis, P.qmul, P.qrot = qaxis, qmul, qrot
local QI = {0, 0, 0, 1}

function P.loadModel(name)
  if P.models[name] then return P.models[name] end
  local t0 = os.clock()
  local f, e = loadfile(MODDIR .. "puppets/" .. name .. "/model.lua", "t", {})
  if not f then log("puppet load " .. name .. ": " .. tostring(e)); return nil end
  local m = f()
  m.byName = {}
  for i, s in ipairs(m.segments) do m.byName[s.name] = s; s.i = i end
  P.models[name] = m
  log(string.format("puppet model %s: %d segments, %.0f ms", name, #m.segments, (os.clock() - t0) * 1000))
  return m
end

local function checkWorld(world)
  local wn = (_G.worldKey and worldKey(world)) or world:GetFullName()
  if P.texWorld ~= wn then P.texWorld = wn; P.textures = {}; P.white = nil end
end

local function texture(world, name, file)
  checkWorld(world)
  local key = name .. "/" .. file
  local t = P.textures[key]
  if t and t:IsValid() then return t end
  local RL = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
  t = RL:ImportFileAsTexture2D(world, MODDIR .. "puppets/" .. name .. "/" .. file)
  P.textures[key] = t
  return t
end

local function whiteTex(world)
  if P.white and P.white:IsValid() then return P.white end
  local RL = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
  P.white = RL:ImportFileAsTexture2D(world, MODDIR .. "tex/white.png")
  return P.white
end

function P.spawn(world, name, at, opts)
  opts = opts or {}
  local m = P.loadModel(name); if not m then return nil end
  local t0 = os.clock()
  local GSo = StaticFindObject("/Script/Engine.Default__GameplayStatics")
  local xf = {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = at or {X = 0, Y = 0, Z = 0}, Scale3D = {X = 1, Y = 1, Z = 1}}
  local actor = GSo:BeginDeferredActorSpawnFromClass(world, StaticFindObject("/Script/Engine.Actor"), xf, 1, nil, 0)
  GSo:FinishSpawningActor(actor, xf, 0)
  actor:AddComponentByClass(StaticFindObject(SCENE_CLASS), false, ID, false)

  if at then actor:K2_SetActorLocation(at, false, {}, true) end
  local colorMat = LoadAsset(COLOR_MAT)
  local unlitMat = LoadAsset(UNLIT_MAT)
  local pmcClass = StaticFindObject(PMC_CLASS)
  local pup = {actor = actor, comps = {}, model = m, name = name}
  local nv = 0
  for _, s in ipairs(m.segments) do
    if #s.sections > 0 then
      local c = actor:AddComponentByClass(pmcClass, false, ID, false)
      if opts.collision then
        pcall(function() c:SetCollisionProfileName(FName("BlockAll"), true) end)
        c:SetCollisionEnabled(3)
      else
        c:SetCollisionEnabled(0)
      end
      c:SetCastShadow(true)
      for si, sec in ipairs(s.sections) do
        local V, N, UV, T = {}, {}, {}, {}
        local v, n, uv, ix = sec.v, sec.n, sec.uv, sec.i
        for k = 1, #v, 3 do V[#V + 1] = {X = v[k], Y = v[k + 1], Z = v[k + 2]} end
        for k = 1, #n, 3 do N[#N + 1] = {X = n[k], Y = n[k + 1], Z = n[k + 2]} end
        for k = 1, #uv, 2 do UV[#UV + 1] = {X = uv[k], Y = uv[k + 1]} end
        if P.flipWinding then
          for k = 1, #ix, 3 do T[#T + 1] = ix[k]; T[#T + 1] = ix[k + 2]; T[#T + 1] = ix[k + 1] end
        else
          T = ix
        end
        c:CreateMeshSection_LinearColor(si - 1, V, T, N, UV, {}, {}, {}, {}, {}, opts.collision and true or false, false)

        local gameMat = sec.slot and opts.slotMats and opts.slotMats[sec.slot]
        if gameMat then
          local mi = StaticFindObject(gameMat)
          if not (mi and mi:IsValid()) then pcall(function() mi = LoadAsset(gameMat) end) end
          if mi and mi:IsValid() then c:SetMaterial(si - 1, mi) else gameMat = nil end
        end
        if gameMat then

        elseif sec.mode == "tex" then

          local mid = c:CreateDynamicMaterialInstance(si - 1, unlitMat, FName("PupT_" .. s.name .. "_" .. si))
          mid:SetTextureParameterValue(FName("SlateUI"), texture(world, name, sec.tex))
        else

          local mid = c:CreateDynamicMaterialInstance(si - 1, colorMat, FName("PupC_" .. s.name .. "_" .. si))
          local col = sec.col or {0.8, 0.8, 0.8}
          local k = (s.name == "eyelid") and 0.88 or 1
          mid:SetVectorParameterValue(FName("Color"), {R = col[1] * k, G = col[2] * k, B = col[3] * k, A = 1})
        end
        nv = nv + #V
      end
      pup.comps[s.name] = c
    end
  end

  if m.seam and #m.seam > 0 then
    local c = actor:AddComponentByClass(pmcClass, false, ID, false)
    c:SetCollisionEnabled(0)
    for si, sec in ipairs(m.seam) do
      local V, N, UV, T = {}, {}, {}, {}
      local v, n, uv, ix = sec.v, sec.n, sec.uv, sec.i
      for k = 1, #v, 3 do V[#V + 1] = {X = v[k], Y = v[k + 1], Z = v[k + 2]} end
      for k = 1, #n, 3 do N[#N + 1] = {X = n[k], Y = n[k + 1], Z = n[k + 2]} end
      for k = 1, #uv, 2 do UV[#UV + 1] = {X = uv[k], Y = uv[k + 1]} end
      if P.flipWinding then
        for k = 1, #ix, 3 do T[#T + 1] = ix[k]; T[#T + 1] = ix[k + 2]; T[#T + 1] = ix[k + 1] end
      else T = ix end
      c:CreateMeshSection_LinearColor(si - 1, V, T, N, UV, {}, {}, {}, {}, {}, false, false)
      if sec.mode == "tex" then
        local mid = c:CreateDynamicMaterialInstance(si - 1, unlitMat, FName("PupST_" .. si))
        mid:SetTextureParameterValue(FName("SlateUI"), texture(world, name, sec.tex))
      else
        local mid = c:CreateDynamicMaterialInstance(si - 1, colorMat, FName("PupSC_" .. si))
        local col = sec.col or {0.8, 0.8, 0.8}
        mid:SetVectorParameterValue(FName("Color"), {R = col[1], G = col[2], B = col[3], A = 1})
      end
      nv = nv + #V
    end
    pup.seamComp = c
  end
  log(string.format("puppet spawn %s: %d verts, %.0f ms", name, nv, (os.clock() - t0) * 1000))
  P.pose(pup, {})
  return pup
end

local function vsub(a, b) return {a[1] - b[1], a[2] - b[2], a[3] - b[3]} end
local function vdot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function vcross(a, b) return {a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1]} end
local function vlen(a) return math.sqrt(vdot(a, a)) end
local function vnorm(a) local l = vlen(a); if l < 1e-6 then return {0, 0, 0} end; return {a[1] / l, a[2] / l, a[3] / l} end
local function qconj(q) return {-q[1], -q[2], -q[3], q[4]} end

local function qfromto(a, b)
  local d = vdot(a, b)
  if d < -0.9999 then
    local ax = vcross({1, 0, 0}, a); if vlen(ax) < 1e-3 then ax = vcross({0, 1, 0}, a) end
    ax = vnorm(ax); return {ax[1], ax[2], ax[3], 0}
  end
  local c = vcross(a, b); local w = 1 + d
  local l = math.sqrt(c[1] * c[1] + c[2] * c[2] + c[3] * c[3] + w * w)
  return {c[1] / l, c[2] / l, c[3] / l, w / l}
end
P.vnorm, P.qfromto = vnorm, qfromto

local function armIK(m, side, S, T)
  local up, fo, ha = m.byName["upper_" .. side], m.byName["fore_" .. side], m.byName["hand_" .. side]
  local a = vlen(vsub(fo.pivot, up.pivot)); local b = vlen(vsub(ha.pivot, fo.pivot))
  local st = vsub(T, S); local d = vlen(st)
  d = math.max(math.abs(a - b) + 1, math.min(d, (a + b) * 0.97))
  local dir = vnorm(st)
  local cosA = (a * a + d * d - b * b) / (2 * a * d)
  local sinA = math.sqrt(math.max(0, 1 - cosA * cosA))

  local pole = {-0.4, 0, -1}
  local perp = vsub(pole, {dir[1] * vdot(pole, dir), dir[2] * vdot(pole, dir), dir[3] * vdot(pole, dir)})
  perp = vnorm(perp)
  local E = {S[1] + a * (cosA * dir[1] + sinA * perp[1]), S[2] + a * (cosA * dir[2] + sinA * perp[2]),
             S[3] + a * (cosA * dir[3] + sinA * perp[3])}
  local W = {S[1] + dir[1] * d, S[2] + dir[2] * d, S[3] + dir[3] * d}
  local qU = qfromto(vnorm(vsub(fo.pivot, up.pivot)), vnorm(vsub(E, S)))
  local qF = qfromto(vnorm(vsub(ha.pivot, fo.pivot)), vnorm(vsub(W, E)))
  return qU, qF
end

function P.applyRot(pup, rot)
  local m = pup.model
  local wr, wp = {}, {}
  local ik, ikFore = rot.__ik or {}, {}
  for _, s in ipairs(m.segments) do
    local L = rot[s.name] or QI
    if s.parent then
      local pr, pp, ps = wr[s.parent], wp[s.parent], m.byName[s.parent]
      local off = qrot(pr, {s.pivot[1] - ps.pivot[1], s.pivot[2] - ps.pivot[2], s.pivot[3] - ps.pivot[3]})
      wp[s.name] = {pp[1] + off[1], pp[2] + off[2], pp[3] + off[3]}
      local side = s.name:match("^upper_(%a)$")
      if side and ik[side] then
        local qU, qF = armIK(m, side, wp[s.name], ik[side])
        wr[s.name] = qU; ikFore["fore_" .. side] = qF
      elseif ikFore[s.name] then
        wr[s.name] = ikFore[s.name]
      else
        wr[s.name] = qmul(pr, L)
      end
    else
      wr[s.name] = L
      wp[s.name] = {s.pivot[1], s.pivot[2], s.pivot[3] + (rot.__pelvisZ or 0)}
    end
    local c = pup.comps[s.name]
    if c then
      local q, p = wr[s.name], wp[s.name]

      local o = rot.__offset and rot.__offset[s.name]
      if o then local w = qrot(q, o); p = {p[1] + w[1], p[2] + w[2], p[3] + w[3]} end
      local sc = rot.__scale and rot.__scale[s.name] or {1, 1, 1}

      pup.lastXf = pup.lastXf or {}
      local lx = pup.lastXf[s.name]
      local same = lx and math.abs(lx[1] - q[1]) + math.abs(lx[2] - q[2]) + math.abs(lx[3] - q[3]) + math.abs(lx[4] - q[4]) < 0.001
        and math.abs(lx[5] - p[1]) + math.abs(lx[6] - p[2]) + math.abs(lx[7] - p[3]) < 0.1
        and lx[8] == sc[1] and lx[9] == sc[2] and lx[10] == sc[3]
      if not same then pup.lastXf[s.name] = {q[1], q[2], q[3], q[4], p[1], p[2], p[3], sc[1], sc[2], sc[3]} end
      if not same then c:K2_SetRelativeTransform({Rotation = {X = q[1], Y = q[2], Z = q[3], W = q[4]},
        Translation = {X = p[1], Y = p[2], Z = p[3]}, Scale3D = {X = sc[1], Y = sc[2], Z = sc[3]}}, false, {}, true) end
    end
  end

  local mats = pup.segMats or {}
  for i, s in ipairs(m.segments) do
    local q, p = wr[s.name], wp[s.name]
    local x, y, z, w = q[1], q[2], q[3], q[4]
    local m11, m12, m13 = 1 - 2*(y*y + z*z), 2*(x*y - z*w), 2*(x*z + y*w)
    local m21, m22, m23 = 2*(x*y + z*w), 1 - 2*(x*x + z*z), 2*(y*z - x*w)
    local m31, m32, m33 = 2*(x*z - y*w), 2*(y*z + x*w), 1 - 2*(x*x + y*y)
    local px, py, pz = s.pivot[1], s.pivot[2], s.pivot[3]
    mats[i] = {m11, m12, m13, m21, m22, m23, m31, m32, m33,
      p[1] - (m11*px + m12*py + m13*pz), p[2] - (m21*px + m22*py + m23*pz), p[3] - (m31*px + m32*py + m33*pz)}
  end
  pup.segMats = mats
  pup.segRot, pup.segPos = wr, wp
  pup.seamDirty = true
end

local function seamBones(sec)
  if sec.bones then return sec.bones end
  local set, list = {}, {}
  for k = 2, #sec.w, 2 do
    local b = sec.w[k - 1]
    if b ~= 0 and sec.w[k] ~= 0 and not set[b] then set[b] = true; list[#list + 1] = b end
  end
  sec.bones = list
  return list
end

local function boneDelta(a, b)
  if not b then return 1e9 end
  local r = 0
  for i = 1, 9 do local d = math.abs(a[i] - b[i]); if d > r then r = d end end
  local t = math.max(math.abs(a[10] - b[10]), math.abs(a[11] - b[11]), math.abs(a[12] - b[12]))
  return r * 40 + t
end
P.seamEps = 0.15
P.seamEpsIdle = 0.6
-- 이음새 스키닝, 가중치 4개. 제일 무거운 부분
function P.updateSeam(pup, eps)
  eps = eps or P.seamEps
  local c, m, mats = pup.seamComp, pup.model, pup.segMats
  if not (c and mats and m.seam) then return end
  pup.seamSent = pup.seamSent or {}
  for si, sec in ipairs(m.seam) do
    local sent = pup.seamSent[si]
    local moved = not sent
    if sent then
      for _, b in ipairs(seamBones(sec)) do
        if boneDelta(mats[b], sent[b]) > eps then moved = true; break end
      end
    end
    if moved then
    local snap = {}
    for _, b in ipairs(seamBones(sec)) do snap[b] = mats[b] end
    pup.seamSent[si] = snap
    local v, wt, V = sec.v, sec.w, {}
    local nv = #v // 3
    for k = 0, nv - 1 do
      local vx, vy, vz = v[k*3 + 1], v[k*3 + 2], v[k*3 + 3]
      local ox, oy, oz = 0, 0, 0
      local b = k * 8
      for j = 0, 3 do
        local si2, ww = wt[b + j*2 + 1], wt[b + j*2 + 2]
        if si2 == 0 or ww == 0 then break end
        local M = mats[si2]
        ox = ox + ww * (M[1]*vx + M[2]*vy + M[3]*vz + M[10])
        oy = oy + ww * (M[4]*vx + M[5]*vy + M[6]*vz + M[11])
        oz = oz + ww * (M[7]*vx + M[8]*vy + M[9]*vz + M[12])
      end
      V[k + 1] = {X = ox, Y = oy, Z = oz}
    end
    c:UpdateMeshSection_LinearColor(si - 1, V, {}, {}, {}, {}, {}, {}, {}, false)
    end
  end
  pup.seamDirty = false
end

P.armDown = 72
P.sitTail = 55
-- 걷기/앉기/쭈그리기 포즈 대충 절차적으로
function P.pose(pup, a)
  local ph, sp = a.phase or 0, a.speed01 or 0
  local sw = math.sin(ph) * 28 * sp
  local knee = math.max(0, math.sin(ph + 1.2)) * 35 * sp
  local knee2 = math.max(0, math.sin(ph + 1.2 + math.pi)) * 35 * sp
  local idle = math.sin((a.t or 0) * 1.6) * 1.5
  local rot = {
    pelvis = qaxis(0, 0, 1, math.sin(ph) * 6 * sp),
    spine1 = qaxis(0, 1, 0, -3 * sp + idle * 0.3),
    spine3 = qaxis(0, 0, 1, -math.sin(ph) * 8 * sp),

    neck = qmul(qaxis(0, 0, 1, (a.headYaw or 0) * 0.35), qaxis(0, 1, 0, -(a.headPitch or 0) * 0.35)),
    head = qmul(qaxis(0, 0, 1, (a.headYaw or 0) * 0.65), qaxis(0, 1, 0, -(a.headPitch or 0) * 0.65)),
    thigh_l = qaxis(0, 1, 0, -sw), thigh_r = qaxis(0, 1, 0, sw),
    shin_l = qaxis(0, 1, 0, knee), shin_r = qaxis(0, 1, 0, knee2),
    upper_l = qmul(qaxis(0, 1, 0, sw * 0.8), qaxis(1, 0, 0, P.armDown + idle)),
    upper_r = qmul(qaxis(0, 1, 0, -sw * 0.8), qaxis(1, 0, 0, -(P.armDown + idle))),
    fore_l = qaxis(0, 0, 1, -12 - 10 * sp), fore_r = qaxis(0, 0, 1, 12 + 10 * sp),
  }

  local c = a.crouch or 0
  if c > 0.001 then
    rot.__pelvisZ = -38 * c
    rot.pelvis = qmul(rot.pelvis, qaxis(0, 1, 0, 0))
    rot.spine1 = qmul(rot.spine1, qaxis(0, 1, 0, 22 * c))
    rot.thigh_l = qmul(rot.thigh_l, qaxis(0, 1, 0, -75 * c)); rot.thigh_r = qmul(rot.thigh_r, qaxis(0, 1, 0, -75 * c))
    rot.shin_l = qmul(rot.shin_l, qaxis(0, 1, 0, 120 * c)); rot.shin_r = qmul(rot.shin_r, qaxis(0, 1, 0, 120 * c))
    rot.foot_l = qaxis(0, 1, 0, -45 * c); rot.foot_r = qaxis(0, 1, 0, -45 * c)
  end

  local sit = a.sit or 0
  if sit > 0.001 then
    local pv = pup.model.byName["pelvis"]
    local lift = (_G.CoopSeat and CoopSeat.lift) or 30
    local raise = a.sitRaise or 0
    local want = (a.half or 88) - lift + 8 + raise
    if pv then rot.__pelvisZ = (rot.__pelvisZ or 0) + (want - pv.pivot[3]) * sit end
    rot.thigh_l = qmul(rot.thigh_l, qaxis(0, 1, 0, -88 * sit)); rot.thigh_r = qmul(rot.thigh_r, qaxis(0, 1, 0, -88 * sit))
    rot.shin_l = qmul(rot.shin_l, qaxis(0, 1, 0, 85 * sit)); rot.shin_r = qmul(rot.shin_r, qaxis(0, 1, 0, 85 * sit))
    rot.spine1 = qmul(rot.spine1, qaxis(0, 1, 0, -6 * sit))
    rot.upper_l = qmul(rot.upper_l, qaxis(0, 1, 0, -35 * sit)); rot.upper_r = qmul(rot.upper_r, qaxis(0, 1, 0, -35 * sit))
    rot.fore_l = qmul(rot.fore_l, qaxis(0, 1, 0, -35 * sit)); rot.fore_r = qmul(rot.fore_r, qaxis(0, 1, 0, -35 * sit))
  end

  if a.reach then rot.__ik = a.reach end

  rot.hairtail = qmul(qaxis(0, 1, 0, (a.headPitch or 0) * 0.85 - 22 * c + math.sin(ph) * 4 * sp),
                      qaxis(1, 0, 0, math.sin(ph * 0.5) * 3 * sp))

  if (a.sit or 0) > 0.001 then rot.hairtail = qmul(rot.hairtail, qaxis(0, 1, 0, P.sitTail * a.sit)) end

  P.eyes(pup, a, rot)
  P.applyRot(pup, rot)

  pup.frame = (pup.frame or 0) + 1
  local t0 = os.clock()
  P.updateSeam(pup, a.idle and P.seamEpsIdle or P.seamEps)
  local ms = (os.clock() - t0) * 1000
  pup.seamMs = (pup.seamMs or ms) * 0.9 + ms * 0.1
  if pup.frame % 300 == 1 then log(string.format("seam %s: %.1f ms avg", pup.name, pup.seamMs)) end
end

P.eyeRange = {y = 0.28, z = 0.16}
P.lidRest, P.lidTravel = 0.32, 0.30
-- 눈 깜빡임이랑 시선. 은근 귀여움
function P.eyes(pup, a, rot)
  local seg = pup.model.byName["eyes"]; if not seg then return end
  local now = os.clock()
  local e = pup.eye or {}; pup.eye = e

  if not e.nextSacc or now > e.nextSacc then
    e.sy, e.sz = (math.random() * 2 - 1) * 0.6, (math.random() * 2 - 1) * 0.5
    e.nextSacc = now + 0.35 + math.random() * 1.05
  end

  local ty, tz = e.sy, e.sz
  if a.lookAt then
    local dx, dy, dz = a.lookAt[1] - seg.pivot[1], a.lookAt[2] - seg.pivot[2], a.lookAt[3] - seg.pivot[3]
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    if d > 1 and dx > 0 then
      ty = ty * 0.3 + (dy / d) * 1.6
      tz = tz * 0.3 + (dz / d) * 1.6
    end
  end
  ty, tz = math.max(-1, math.min(1, ty)), math.max(-1, math.min(1, tz))
  e.y = (e.y or 0) + (ty - (e.y or 0)) * 0.35
  e.z = (e.z or 0) + (tz - (e.z or 0)) * 0.35

  local BL = 0.16
  if not e.nextBlink or now > e.nextBlink + BL then
    if e.double then e.double = nil; e.nextBlink = now + 0.12
    else
      e.nextBlink = now + 2 + math.random() * 3
      if math.random() < 0.25 then e.double = true end
    end
  end
  local closed = 0
  if now > e.nextBlink and now < e.nextBlink + BL then
    local k = (now - e.nextBlink) / BL
    closed = math.min(1, (1 - math.abs(k * 2 - 1)) * 1.6)
  end

  if not e.nextSquint or now > e.nextSquint + 1.2 then e.nextSquint = now + 6 + math.random() * 7 end
  if now > e.nextSquint and now < e.nextSquint + 1.2 then
    local k = (now - e.nextSquint) / 1.2
    closed = math.max(closed, 0.38 * math.min(1, math.min(k, 1 - k) * 5))
  end
  if a.blink then closed = (type(a.blink) == "number") and a.blink or 1 end
  rot.__offset = rot.__offset or {}; rot.__scale = rot.__scale or {}
  local open = 1 - closed
  rot.__offset.eyes = {0, e.y * P.eyeRange.y * open, e.z * P.eyeRange.z * open}

  local hh = P.eyeHeight(pup)
  if closed > 0.01 and hh then
    rot.__scale.eyelid = {1, 1, math.min(1, P.lidRest + P.lidTravel * closed)}
  else
    rot.__scale.eyelid = {1, 1, 0.001}
  end

  local h = P.eyeHeight(pup)
  rot.__scale.lash = {1, 1, 0.001}

  if h then rot.__offset.upperlid = {0.5, 0, -closed * h * P.lidTravel} end
end

function P.eyeHeight(pup)
  if pup.eyeH ~= nil then return pup.eyeH or nil end
  local seg = pup.model.byName["lash"]
  local mn = 0
  if seg then for _, sec in ipairs(seg.sections) do for k = 3, #sec.v, 3 do mn = math.min(mn, sec.v[k]) end end end
  pup.eyeH = (mn < -0.5) and -mn or false
  return pup.eyeH or nil
end

P.seamEvery = P.seamEvery or 2
P.seamIdleEvery = P.seamIdleEvery or 10

function P.destroy(pup)
  if pup and pup.actor and pup.actor:IsValid() then pup.actor:K2_DestroyActor() end
end

return P

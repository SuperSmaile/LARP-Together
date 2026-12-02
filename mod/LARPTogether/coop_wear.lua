-- 모자/헬멧 쓰기. J키. 인형 머리에 맞춰서 크기 조절
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local W = _G.CoopWear or {}
_G.CoopWear = W
W.key = "J"
W.worn = W.worn or {}
W.order = {"face", "head", "body"}

W.fix = W.fix or {}

W.rotDefault = {head = {0, -90, 0}, face = {-90, 0, 0}, body = {0, -90, 90}}

local I = function() return _G.CoopItems end
local function pidOf(pawn) local ok, v = pcall(function() return pawn.PlayerState:GetPlayerId() end); return ok and v or nil end
local function myPawn() local p = pc(); return p and p.Pawn and p.Pawn:IsValid() and p.Pawn or nil end
local function classPath(a) return (a:GetClass():GetFullName():gsub("^%S+%s+", "")) end
local function cname(a) return a:GetClass():GetFName():ToString() end

function W.slotOf(a)
  local ok, path = pcall(classPath, a); if not ok then return nil end

  if path:find("/Game/Items/Armor/", 1, true) then return nil end

  local CA = _G.CoopAssets; if CA and CA.wear and CA.wear[path] then return CA.wear[path] end
  if path:find("/Game/Items/Misc/Hats/", 1, true) then return "head" end
  if path:find("/Game/Items/Helmets/", 1, true) then
    local n = path:match("([^/%.]+)%.[^/]*$") or ""

    if n:find("Mask") and not n:find("^Maska") then return nil end
    return "head"
  end
  return nil
end

local function live(a)
  if not alive(a) then return false end
  local ok, v = pcall(function()
    local l = a:K2_GetActorLocation()
    return math.abs(l.X) + math.abs(l.Y) + math.abs(l.Z) > 1
  end)
  return ok and v
end
W.live = live
local function idOf(a) local c = I(); return c and c.idOf[a:GetFullName()] end
local function byId(id) local c = I(); return c and c.byId[id] end
local function pawnOf(pid)
  for _, pw in ipairs(FindAllOf("OstaPlayerCharacter_C") or {}) do
    if live(pw) and pidOf(pw) == pid then return pw end
  end
end
local function puppetOf(pawn)
  local CP = _G.CoopPuppets; if not (CP and pawn) then return nil end
  local st = CP.byPawn[pawn:GetFullName()]
  return st and st.pup and st.pup.actor and st.pup.actor:IsValid() and st.pup or nil
end

local function headDims(pup)
  if pup.wearDims then return pup.wearDims end
  local seg = pup.model.byName and pup.model.byName["head"]
  local d = {top = 30, front = 14, back = -16, w = 28, eye = 5}
  if seg then

    local zs = {}
    for _, sec in ipairs(seg.sections) do for k = 3, #sec.v, 3 do zs[#zs + 1] = sec.v[k] end end
    table.sort(zs)
    local top = #zs > 0 and zs[math.max(1, math.floor(#zs * 0.98))] or 30

    local mnY, mxY, mnX, mxX = 1e9, -1e9, 1e9, -1e9
    for _, sec in ipairs(seg.sections) do
      local v = sec.v
      for k = 1, #v, 3 do
        if v[k + 2] > top - 12 then
          if v[k + 1] < mnY then mnY = v[k + 1] end; if v[k + 1] > mxY then mxY = v[k + 1] end
          if v[k] < mnX then mnX = v[k] end; if v[k] > mxX then mxX = v[k] end
        end
      end
    end
    d.top = top
    if mxY > mnY then d.w = mxY - mnY; d.front = mxX; d.back = mnX end
    local eyes = pup.model.byName["eyes"]
    if eyes then d.eye = eyes.pivot[3] - seg.pivot[3] end
    d.faceFront = 0
    for _, sec in ipairs(seg.sections) do
      local v = sec.v
      for k = 1, #v, 3 do
        if math.abs(v[k + 1]) < 6 and math.abs(v[k + 2] - d.eye) < 6 and v[k] > d.faceFront then d.faceFront = v[k] end
      end
    end
  end
  local chest = pup.model.byName and (pup.model.byName["spine3"] or pup.model.byName["spine2"])

  local nk, pv = pup.model.byName and pup.model.byName["neck"], pup.model.byName and pup.model.byName["pelvis"]

  if nk and pv then
    local top, bottom = nk.pivot[3] + W.vestAbove, pv.pivot[3] - W.vestBelow
    d.torsoH = top - bottom; d.torsoZ = (top + bottom) / 2
  else d.torsoH = 36; d.torsoZ = 110 end
  local neck = pup.model.byName and pup.model.byName["neck"]
  d.chest = neck and (neck.pivot[3] - 15) or 114
  pup.wearDims = d
  return d
end

local function bounds(a)
  local ok, b = pcall(function() return a.RootMesh.StaticMesh:GetBounds() end)
  if ok and b and b.Origin then
    local o, e = b.Origin, b.BoxExtent
    return {X = o.X - e.X, Y = o.Y - e.Y, Z = o.Z - e.Z}, {X = o.X + e.X, Y = o.Y + e.Y, Z = o.Z + e.Z}
  end
  return {X = -10, Y = -10, Z = -8}, {X = 10, Y = 10, Z = 8}
end

local function axesOf(r)
  local P, Y, R = math.rad(r[1]), math.rad(r[2]), math.rad(r[3])
  local SP, CP, SY, CY, SR, CR = math.sin(P), math.cos(P), math.sin(Y), math.cos(Y), math.sin(R), math.cos(R)
  return {{CP * CY, CP * SY, SP}, {SR * SP * CY - CR * SY, SR * SP * SY + CR * CY, -SR * CP},
    {-(CR * SP * CY + SR * SY), CY * SR - CR * SP * SY, CR * CP}}
end

local function rotBounds(mn, mx, r)
  local P, Y, R = math.rad(r[1]), math.rad(r[2]), math.rad(r[3])
  local SP, CP, SY, CY, SR, CR = math.sin(P), math.cos(P), math.sin(Y), math.cos(Y), math.sin(R), math.cos(R)
  local ax = {CP * CY, CP * SY, SP}
  local ay = {SR * SP * CY - CR * SY, SR * SP * SY + CR * CY, -SR * CP}
  local az = {-(CR * SP * CY + SR * SY), CY * SR - CR * SP * SY, CR * CP}
  local lo, hi = {1e9, 1e9, 1e9}, {-1e9, -1e9, -1e9}
  for _, x in ipairs({mn.X, mx.X}) do for _, y in ipairs({mn.Y, mx.Y}) do for _, z in ipairs({mn.Z, mx.Z}) do
    for k = 1, 3 do
      local v = x * ax[k] + y * ay[k] + z * az[k]
      if v < lo[k] then lo[k] = v end; if v > hi[k] then hi[k] = v end
    end
  end end end
  return {X = lo[1], Y = lo[2], Z = lo[3]}, {X = hi[1], Y = hi[2], Z = hi[3]}
end

local function rotQuat(r)
  local p, y, rl = math.rad(r[1]) / 2, math.rad(r[2]) / 2, math.rad(r[3]) / 2
  local SP, CP, SY, CY, SR, CR = math.sin(p), math.cos(p), math.sin(y), math.cos(y), math.sin(rl), math.cos(rl)
  return {CR * SP * SY - SR * CP * CY, -CR * SP * CY - SR * CP * SY, CR * CP * SY - SR * SP * CY, CR * CP * CY + SR * SP * SY}
end

local function boxFit(a, r, target, center, lo, hi)
  local m0, x0 = bounds(a)
  local ext = {x0.X - m0.X, x0.Y - m0.Y, x0.Z - m0.Z}
  local axes = axesOf(r)
  local sc = {}
  for k = 1, 3 do
    local v = axes[k]; local j = 1
    for q = 2, 3 do if math.abs(v[q]) > math.abs(v[j]) then j = q end end
    sc[k] = math.max(lo, math.min(hi, target[j] / math.max(ext[k], 1)))
  end
  local mS = {X = m0.X * sc[1], Y = m0.Y * sc[2], Z = m0.Z * sc[3]}
  local xS = {X = x0.X * sc[1], Y = x0.Y * sc[2], Z = x0.Z * sc[3]}
  local rm, rx = rotBounds(mS, xS, r)
  local c = {X = (rm.X + rx.X) / 2, Y = (rm.Y + rx.Y) / 2, Z = (rm.Z + rx.Z) / 2}
  return {X = center.X - c.X, Y = center.Y - c.Y, Z = center.Z - c.Z}, {X = sc[1], Y = sc[2], Z = sc[3]}
end

-- 어디에 얼마나 크게 붙일지
local function fitOnPuppet(pup, slot, a)
  local d = headDims(pup)
  local r = W.fix[cname(a)] or W.rotDefault[slot]
  local mn, mx = bounds(a)
  mn, mx = rotBounds(mn, mx, r)
  local wy = mx.Y - mn.Y
  local cx, cy, cz = (mn.X + mx.X) / 2, (mn.Y + mx.Y) / 2, (mn.Z + mx.Z) / 2
  if slot == "body" then

    local at, sc = boxFit(a, r, {W.torsoD, W.chestW, d.torsoH}, {X = W.torsoX, Y = 0, Z = d.torsoZ}, 0.3, 2.0)
    return pup.actor.RootComponent, at, r, sc
  end
  local parent = pup.comps.head or pup.actor.RootComponent
  if slot == "face" and W.stretchFace then

    local depth = (d.front - d.back) * W.faceDepth
    local width = math.min(d.w, depth * 0.8) + W.faceWide
    local top, bottom = d.top + 2, d.eye - W.faceChin
    local at, sc = boxFit(a, r, {depth, width, top - bottom}, {X = (d.front + d.back) / 2 + W.faceFwd, Y = 0, Z = (top + bottom) / 2}, 0.3, 8.0)
    return parent, at, r, sc
  end
  if slot == "face" then
    local s = math.max(0.9, math.min(1.3, d.w * 0.75 / math.max(wy, 1)))

    return parent, {X = d.faceFront - s * mn.X - s * (mx.X - mn.X) * W.faceWrap, Y = -s * cy, Z = d.eye - 3 - s * cz}, r, s
  end
  local hx = (d.front + d.back) / 2 + W.headFwd
  local okP, path = pcall(classPath, a)

  local deep
  for pat, up in pairs(W.deepHats) do if cname(a):find(pat) then deep = up end end
  if okP and path:find("/Misc/Hats/", 1, true) and not deep then

    local s = math.max(0.9, math.min(1.5, d.w * 1.1 / math.max(wy, 1)))
    local bottom = d.top - math.min(0.4 * s * (mx.Z - mn.Z), W.hatSink)
    return parent, {X = hx - s * cx, Y = -s * cy, Z = bottom - s * mn.Z}, r, s
  end

  local s = math.max(0.9, math.min(W.headMaxScale, d.w * W.helmetWide / math.max(wy, 1)))

  local cn = cname(a)
  for pat, k in pairs(W.wideBrim) do if cn:find(pat) then s = math.min(W.headMaxScale * k, s * k) end end
  local z = d.top + W.helmetTop - s * mx.Z + (deep or 0)

  local CA = _G.CoopAssets; local fit = okP and CA and CA.fit and CA.fit[path]
  if fit and fit.brow then z = math.max(d.top + 1.5 - s * mx.Z, d.eye + W.browUp - s * fit.brow) end
  return parent, {X = hx - s * cx, Y = -s * cy, Z = z}, r, s
end
W.fitOnPuppet = fitOnPuppet
W.headMaxScale = 1.8
W.helmetWide = 1.2
W.helmetTop = 1.0
W.deepHats = {Panamka = 5, M88Cap = 2}
W.wideBrim = {}
W.stretchFace = true
W.faceDepth = 1.2
W.faceChin = 14
W.faceWide = 7
W.faceFwd = 2.5
W.headFwd = 2.5
W.hatSink = 4
W.browUp = 7
W.chestW = 36
W.torsoD = 30
W.torsoX = 1
W.vestAbove = 1
W.vestBelow = 10
W.chestFront = 12
W.faceWrap = 0.6

local function setPhysOff(a)
  pcall(function() a.RootMesh:SetSimulatePhysics(false) end)
  pcall(function() a:SetActorEnableCollision(false) end)
end

W.vis = W.vis or {}
function W.visualModel(a)
  local n = cname(a)
  if n:find("GP5") then return n:find("Black") and "gp5black" or "gp5" end
end
local function dropVis(id)
  local v = id and W.vis[id]
  if v then pcall(function() if v.actor:IsValid() then v.actor:K2_DestroyActor() end end); W.vis[id] = nil end
end
W.dropVis = dropVis
local function showVis(pup, a, model)
  local id = idOf(a); if not id then return false end
  local head = pup.comps.head; if not head then return false end
  local v = W.vis[id]
  local ok = v and v.actor:IsValid() and v.parent == head:GetFullName()
  if not ok then
    dropVis(id)
    v = Puppet.spawn(pc():GetWorld(), model, a:K2_GetActorLocation())
    if not v then return false end
    v.parent = head:GetFullName()
    W.vis[id] = v
    v.actor:K2_AttachToComponent(head, FName("None"), 2, 2, 1, false)
  end

  local d = headDims(pup)
  local zc = d.eye + 3
  local rx = (d.front - d.back) / 2 + 1.5
  local ry = math.min(d.w / 2, rx * 0.8) + 1.5
  local rz = d.top + 1.5 - zc
  pcall(function()
    v.actor:K2_SetActorRelativeLocation({X = (d.front + d.back) / 2 + 1, Y = 0, Z = zc}, false, {}, true)
    v.actor:K2_SetActorRelativeRotation({Pitch = 0, Yaw = 0, Roll = 0}, false, {}, true)
    v.actor:SetActorRelativeScale3D({X = rx, Y = ry, Z = rz})
  end)
  pcall(function() a:SetActorHiddenInGame(true) end)
  return true
end

function W.attach(pid, slot, a)
  if not alive(a) then return false end

  local c = I(); local id = idOf(a)
  if c and id then c.remote[id] = nil; if c.tail and c.tail.id == id then c.tail = nil end end
  setPhysOff(a)
  local me = myPawn()
  if me and pidOf(me) == pid then

    a:K2_AttachToComponent(me.RootComponent, FName("None"), 2, 2, 1, false)
    pcall(function() a:K2_SetActorRelativeLocation({X = 0, Y = 0, Z = slot == "body" and 20 or 60}, false, {}, true) end)
    pcall(function() a:SetActorHiddenInGame(true) end)
    dropVis(id)
    return true
  end
  local pup = puppetOf(pawnOf(pid)); if not pup then return false end
  local parent, at, r, s = fitOnPuppet(pup, slot, a)
  a:K2_AttachToComponent(parent, FName("None"), 2, 2, 1, false)
  local s3 = type(s) == "table" and s or {X = s, Y = s, Z = s}
  pcall(function() a:SetActorRelativeScale3D(s3) end)
  pcall(function() a:K2_SetActorRelativeRotation({Pitch = r[1], Yaw = r[2], Roll = r[3]}, false, {}, true) end)
  pcall(function() a:K2_SetActorRelativeLocation(at, false, {}, true) end)
  if slot == "body" and id then W.bodyOn[id] = {pup = pup, at = at, q = rotQuat(r), s = s3} end
  local model = not W.stretchFace and W.visualModel(a)
  if model and slot == "face" and _G.Puppet and showVis(pup, a, model) then return true end
  dropVis(id)
  pcall(function() a:SetActorHiddenInGame(false) end)
  return true
end

W.bodyOn = W.bodyOn or {}
W.bodySeg = "spine2"
function W.follow(pup)
  if not (pup and pup.segRot and _G.Puppet) then return end
  for id, e in pairs(W.bodyOn) do
    if e.pup == pup then
      local a = byId(id)
      local q = pup.segRot[W.bodySeg]; local sp = pup.segPos[W.bodySeg]; local seg = pup.model.byName[W.bodySeg]
      if not (alive(a) and q and sp and seg) then W.bodyOn[id] = nil
      else
        local rel = Puppet.qrot(q, {e.at.X - seg.pivot[1], e.at.Y - seg.pivot[2], e.at.Z - seg.pivot[3]})
        local qq = Puppet.qmul(q, e.q)
        pcall(function()
          a:K2_SetActorRelativeTransform({Rotation = {X = qq[1], Y = qq[2], Z = qq[3], W = qq[4]},
            Translation = {X = sp[1] + rel[1], Y = sp[2] + rel[2], Z = sp[3] + rel[3]}, Scale3D = e.s}, false, {}, true)
        end)
      end
    end
  end
end

function W.detach(a)
  if not alive(a) then return end
  local did = idOf(a); if did then W.bodyOn[did] = nil end
  dropVis(idOf(a))
  pcall(function() a:K2_DetachFromActor(1, 1, 1) end)
  pcall(function() a:SetActorScale3D({X = 1, Y = 1, Z = 1}) end)
  pcall(function() a:SetActorHiddenInGame(false) end)
  pcall(function() a:SetActorEnableCollision(true) end)
end

local function wornBy(pid) W.worn[pid] = W.worn[pid] or {}; return W.worn[pid] end
function W.wornId(id)
  for _, t in pairs(W.worn) do for _, wid in pairs(t) do if wid == id then return true end end end
  return false
end
function W.isWorn(a)
  local id = idOf(a); if type(id) ~= "number" then return nil end
  for pid, t in pairs(W.worn) do for slot, wid in pairs(t) do if wid == id then return pid, slot end end end
end

local function dropInFront(a)
  local p = pc(); local me = myPawn(); if not (p and me) then return end
  W.detach(a)
  local cam = p.PlayerCameraManager
  local l, r = cam:GetCameraLocation(), cam:GetCameraRotation()
  local yaw = math.rad(r.Yaw)
  local at = {X = l.X + math.cos(yaw) * 55, Y = l.Y + math.sin(yaw) * 55, Z = l.Z - 25}
  pcall(function() a:K2_SetActorLocationAndRotation(at, {Pitch = 0, Yaw = r.Yaw, Roll = 0}, false, {}, true) end)
  pcall(function() a.RootMesh:SetSimulatePhysics(true) end)
  local c = I(); local id = idOf(a)
  if c and type(id) == "number" then
    if N.isHost() then if c.sentPos then c.sentPos[id] = nil end
    else c.finAt = c.finAt or {}; c.finAt[id] = os.clock() + 2.5 end
  end
end

local function takeOff(pid, slot, local_)
  local t = wornBy(pid); local id = t[slot]; if not id then return end
  t[slot] = nil
  local a = byId(id)
  if local_ then
    if a then dropInFront(a) end
    N.send(table.concat({"wear", pid, slot, id, 0}, "|"))
    log("wear: took off " .. slot .. " " .. id)
  elseif a then
    W.detach(a)
    pcall(function() a.RootMesh:SetSimulatePhysics(false) end)
  end
end

local function held(pawn)
  local ok1, h = pcall(function() return pawn.ItemInHand end)
  if ok1 and h and h:IsValid() then return h, "hand" end
  local ok2, e = pcall(function() return pawn.EquippedItem end)
  if ok2 and e and e:IsValid() then return e, "equip" end
end

function W.press()
  local me = myPawn(); if not me then return end
  local pid = pidOf(me); if not pid then return end
  local a, how = held(me)
  if a then
    local slot = W.slotOf(a)
    if not slot then log("wear: " .. cname(a) .. " can't be worn"); return end
    local id = idOf(a)
    if type(id) ~= "number" then log("wear: item not synced yet"); return end
    if how == "hand" then pcall(function() me:DropItemInHand() end) else pcall(function() me:RemoveEquippedItem() end) end
    ExecuteInGameThreadWithDelay(80, function()
      pcall(function()
        if wornBy(pid)[slot] then takeOff(pid, slot, true) end
        wornBy(pid)[slot] = id
        W.attach(pid, slot, a)
        N.send(table.concat({"wear", pid, slot, id, 1}, "|"))
        log("wear: put on " .. slot .. " " .. cname(a) .. " #" .. id)
      end)
    end)
    return
  end
  for _, slot in ipairs(W.order) do
    if wornBy(pid)[slot] then takeOff(pid, slot, true); return end
  end
end

N.on("wear", function(m, from)
  local pid, slot, id, on = tonumber(m[4]), m[5], tonumber(m[6]), m[7] == "1"

  if N.isHost() and from then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, table.concat(m, "|", 3)) end
    end
    if from:IsLocalController() then return end
  end
  if on then
    local t = wornBy(pid)
    if t[slot] and t[slot] ~= id then takeOff(pid, slot, false) end
    t[slot] = id
    local a = byId(id); if a then W.attach(pid, slot, a) end
  else
    takeOff(pid, slot, false)
  end
end)

W.away = W.away or {}; W.goneAt = W.goneAt or {}; W.seenAt = W.seenAt or {}
function W.guestStep(now)
  local me = myPawn(); local mine = me and pidOf(me)

  for pid, t in pairs(W.worn) do
    for slot, id in pairs(t) do
      if not live(byId(id)) then
        local found
        for _, w in ipairs(W.savedWorn or {}) do
          if w.pid == pid and w.slot == slot then
            local c = I()
            for nid, a in pairs((c and c.byId) or {}) do
              if live(a) and not W.wornId(nid) then
                local ok, cp = pcall(classPath, a)
                local l = a:K2_GetActorLocation()
                if ok and cp == w.cls and (l.X - w.at.X) ^ 2 + (l.Y - w.at.Y) ^ 2 + (l.Z - w.at.Z) ^ 2 < 60 ^ 2 then found = nid; break end
              end
            end
          end
        end
        if found then
          dropVis(id)
          t[slot] = found; W.attach(pid, slot, byId(found)); W.lastAnn = 0
          log("wear: worn item was recreated by the game - put back on (" .. id .. " -> " .. found .. ")")
        else
          W.lostAt = W.lostAt or {}; W.lostAt[id] = W.lostAt[id] or now
          if now - W.lostAt[id] > 20 then t[slot] = nil; W.lostAt[id] = nil; log("wear: worn item " .. id .. " is gone") end
        end
      end
    end
  end
  for pid, t in pairs(W.worn) do
    if pid ~= mine and not pawnOf(pid) then
      W.goneAt[pid] = W.goneAt[pid] or now
      if now - W.goneAt[pid] > 3 then
        for slot, id in pairs(t) do
          local a = byId(id)
          if alive(a) then
            W.detach(a)
            pcall(function() a.RootMesh:SetSimulatePhysics(true) end)
            local c = I(); if c and c.sentPos then c.sentPos[id] = nil end
          end
          W.away[slot] = id
        end
        W.worn[pid] = nil; W.goneAt[pid] = nil
        log("wear: guest left - their worn items dropped, will put back on when they return")
      end
    else
      W.goneAt[pid] = nil
    end
  end
  if not next(W.away) then return end
  for _, pw in ipairs(FindAllOf("OstaPlayerCharacter_C") or {}) do
    local pid = alive(pw) and not pw:IsLocallyControlled() and pidOf(pw)
    if pid and pid ~= mine then
      W.seenAt[pid] = W.seenAt[pid] or now
      if now - W.seenAt[pid] > 4 and puppetOf(pw) then
        local c = I(); local n = 0
        for slot, id in pairs(W.away) do
          local a = byId(id)
          local free = alive(a) and not I().attached(a) and not (c and (c.remote[id] or c.holding == id))
          if free and not wornBy(pid)[slot] then wornBy(pid)[slot] = id; W.attach(pid, slot, a); n = n + 1 end
        end
        W.away = {}
        log("wear: guest is back - " .. n .. " worn item(s) put back on")
        W.lastAnn = 0
        return
      end
    end
  end
end

function W.announce()
  for pid, t in pairs(W.worn) do
    for slot, id in pairs(t) do
      for _, p in ipairs(Controllers()) do
        if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, table.concat({"wear", pid, slot, id, 1}, "|")) end
      end
    end
  end
end

function W.saveXf(a)
  local pid = W.isWorn(a); if not pid then return nil end
  local pw = pawnOf(pid); if not pw then return nil end
  local l = pw:K2_GetActorLocation()
  local half = 90; pcall(function() half = pw.CapsuleComponent:GetScaledCapsuleHalfHeight() end)
  return {X = l.X + 25, Y = l.Y, Z = l.Z - half + 15}
end

local TR, PHYS = "Transform_2_0FBDAF5B4BD0269AEB2716A1E779901F", "SimulatesPhysics_32_2B83024B4DB872F7E79A11B1A3AF7076"
function W.fixSave(obj)
  local want = {}
  for pid, t in pairs(W.worn) do
    for slot, id in pairs(t) do
      local a = byId(id)
      if alive(a) then
        local at = W.saveXf(a)
        if at then want[#want + 1] = {l = a:K2_GetActorLocation(), at = at, pid = pid, slot = slot, cls = classPath(a)} end
      end
    end
  end
  if #want == 0 then return 0 end

  W.savedWorn = want
  local fixed = 0
  obj.Items:ForEach(function(i, it)
    local d = it:get(); local tr = d[TR]; local tl = tr.Translation
    for k, w in ipairs(want) do
      if not w.done and math.abs(tl.X - w.l.X) + math.abs(tl.Y - w.l.Y) + math.abs(tl.Z - w.l.Z) < 3 then
        tl.X, tl.Y, tl.Z = w.at.X, w.at.Y, w.at.Z
        tr.Rotation.X, tr.Rotation.Y, tr.Rotation.Z, tr.Rotation.W = 0, 0, 0, 1
        tr.Scale3D.X, tr.Scale3D.Y, tr.Scale3D.Z = 1, 1, 1
        d[PHYS] = true
        w.done = true; fixed = fixed + 1
        break
      end
    end
  end)
  return fixed
end
if not W.saveHooked then
  W.saveHookLoop = LoopInGameThreadWithDelay(2000, function()
    if W.saveHooked then return end
    local ok = pcall(RegisterHook, "/Game/Saving/OstaGameInstance.OstaGameInstance_C:SaveItems", function(self, obj)
      local ok2, n = pcall(function() return W.fixSave(obj:get()) end)
      if not ok2 then log("wear: save fix failed " .. tostring(n)) elseif n > 0 then log("wear: " .. n .. " worn items saved at the feet") end
    end)
    if ok then W.saveHooked = true; log("wear: save hook on") end
  end)
end

if not W.loop then
  W.loop = LoopInGameThreadWithDelay(50, function()
    pcall(function()
      local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
      local wk = worldKey(p:GetWorld())
      if W.world ~= wk then W.world = wk; W.worn = {}; W.away = {}; W.goneAt = {}; W.seenAt = {}; W.vis = {} end
      local down = false
      pcall(function() down = p:IsInputKeyDown({KeyName = FName(W.key)}) end)
      if down and not W.keyWas then
        local ui = false; pcall(function() ui = p.UIOpen end)
        if not ui then pcall(W.press) end
      end
      W.keyWas = down
      local now = os.clock()

      if not W.lastFix or now - W.lastFix > 0.5 then
        W.lastFix = now
        for pid, t in pairs(W.worn) do
          for slot, id in pairs(t) do
            local a = byId(id)
            if alive(a) then
              local par; pcall(function() par = a:GetAttachParentActor() end)
              local want
              local me = myPawn()
              if me and pidOf(me) == pid then want = me else local pup = puppetOf(pawnOf(pid)); want = pup and pup.actor end
              if want and not (par and par:IsValid() and par:GetFullName() == want:GetFullName()) then W.attach(pid, slot, a) end
            end
          end
        end
      end
      if N.isHost() and (not W.lastGuest or now - W.lastGuest > 1) then W.lastGuest = now; pcall(W.guestStep, now) end
      if N.isHost() and (not W.lastAnn or now - W.lastAnn > 5) then W.lastAnn = now; W.announce() end
    end)
  end)
end
log("coop_wear on")
return W

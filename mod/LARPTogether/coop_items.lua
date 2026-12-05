-- 아이템 동기화. id는 호스트가 관리함
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local I = _G.CoopItems or {}
_G.CoopItems = I
I.byId = I.byId or {}
I.idOf = I.idOf or {}
I.nextId = I.nextId or 1
I.remote = I.remote or {}
I.sendHz = 15

local function fname(a) return a:GetFName():ToString() end
local function full(a) return a:GetFullName() end
local function classPath(a)
  return (a:GetClass():GetFullName():gsub("^%S+%s+", ""))
end
local function f1(x) return string.format("%.1f", x) end
local function itemMsg(id, a)
  local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation()
  local phys = 0
  local m = a.RootMesh
  if m and m:IsValid() and m:IsSimulatingPhysics(FName("None")) then phys = 1 end

  local sale, cur, sell = 0, 0, 0
  pcall(function() sale = a.IsForSale and 1 or 0; cur = a.CurrentPrice; sell = a.SellingPrice end)
  local parts, cond, flags = I.partsOf(a), I.condOf(a), I.partFlags(a)

  I.stateCache = I.stateCache or {}; I.stateCache[full(a)] = cond .. "#" .. parts .. "#" .. flags
  return table.concat({"it", id, fname(a), classPath(a), f1(l.X), f1(l.Y), f1(l.Z), f1(r.Pitch), f1(r.Yaw), f1(r.Roll), phys, parts,
    sale, tostring(cur), tostring(sell), cond, flags}, "|")
end
local function mine() return N.isHost() and "H" or "C" end

local function worn(id) return _G.CoopWear and CoopWear.wornId and CoopWear.wornId(id) end

function I.partsOf(a)
  local t = {}
  pcall(function() a.AttachedParts:ForEach(function(i, e) local c = e:get(); if c and c:IsValid() then t[#t + 1] = (c:GetFullName():gsub("^%S+%s+", "")) end end) end)
  return table.concat(t, ";")
end

function I.condOf(a)
  local t = {0, 0, 0, 0, 0, 0}
  pcall(function()
    t = {a.MetalsRestored and 1 or 0, a.WoodRestored and 1 or 0, a.Durability or 0, a.BeyondRepair and 1 or 0,
         a.Toggled and 1 or 0, a.PriceTagDisabled and 1 or 0}
  end)
  return table.concat(t, ",")
end

function I.setCondFields(a, cond)
  if not cond or cond == "" then return end
  local v = {}
  for x in cond:gmatch("[^,]+") do v[#v + 1] = tonumber(x) end
  if #v < 6 then return end
  pcall(function()
    a.MetalsRestored = v[1] == 1; a.WoodRestored = v[2] == 1; a.Durability = v[3]
    a.Toggled = v[5] == 1; a.PriceTagDisabled = v[6] == 1
    if v[4] == 1 then a.BeyondRepair = true end
  end)
end
function I.applyCond(a, cond)
  if not cond or cond == "" then return end
  local v = {}
  for x in cond:gmatch("[^,]+") do v[#v + 1] = tonumber(x) end
  if #v < 6 then return end
  pcall(function()
    a.MetalsRestored = v[1] == 1; a.WoodRestored = v[2] == 1; a.Durability = v[3]
    a.Toggled = v[5] == 1; a.PriceTagDisabled = v[6] == 1
  end)
  pcall(function() a:SetMaterialsData() end)
  if v[4] == 1 then pcall(function() a.BeyondRepair = true; a:MakeBeyondRepair() end) end
  I.condCache = I.condCache or {}; I.condCache[full(a)] = I.condOf(a)
end
function I.applySale(a, sale, cur, sell)
  pcall(function()
    a.IsForSale = (sale == "1")
    if tonumber(cur) then a.CurrentPrice = tonumber(cur) end
    if tonumber(sell) then a.SellingPrice = tonumber(sell) end
  end)
  pcall(function() a:CheckIfForSale() end)
  pcall(function() a:RefreshPriceTag() end)
  pcall(function()
    local on = (sale == "1") and not a.PriceTagDisabled
    if a.PriceTag and a.PriceTag:IsValid() then a.PriceTag:SetVisibility(on, true) end
    if a.PriceText and a.PriceText:IsValid() then a.PriceText:SetVisibility(on, true) end
  end)
  if sale == "1" then I.forSale = (I.forSale or 0) + 1 end
end
function I.applyParts(a, list)
  if not list or list == "" then return 0 end
  local have = {}
  pcall(function() a.AttachedParts:ForEach(function(i, e) local c = e:get(); if c and c:IsValid() then have[(c:GetFullName():gsub("^%S+%s+", ""))] = true end end) end)
  local n = 0
  for path in list:gmatch("[^;]+") do
    if not have[path] then
      local cls = StaticFindObject(path); if not (cls and cls:IsValid()) then cls = (LoadAny or LoadAsset)(path) end
      if cls and cls:IsValid() then

        local out = {}
        local ok, err = pcall(function() a:AddPartToTarget(a, cls, false, false, out) end)
        if ok and out.AddedPart == false then
          out = {}; ok, err = pcall(function() a:AddPartToTarget(a, cls, true, false, out) end)
        end
        if ok and out.AddedPart ~= false then n = n + 1
        elseif not ok then log("parts: add failed " .. tostring(err)) end
      end
    end
  end
  if n > 0 then pcall(function() a:SetPartsVisible() end) end
  return n
end

local PF = {"MetalRestored_5_2CF76DD64AB291A1441D33AAF114C650", "WoodRestored_7_0F76B899480145D172DC08AF3FCBE951",
  "BeyondRepair_9_3C91720646E82F92DFD5229766B68952"}
function I.partFlags(a)
  local t = {}
  pcall(function()
    a.AttachedPartsNew:ForEach(function(i, e)
      local s = e:get(); local f = ""
      for _, k in ipairs(PF) do local ok, v = pcall(function() return s[k] end); f = f .. ((ok and v) and "1" or "0") end
      t[#t + 1] = f
    end)
  end)
  return table.concat(t, ";")
end
function I.applyPartFlags(a, flags)
  if not flags or flags == "" then return end
  local want = {}
  for f in flags:gmatch("[^;]+") do want[#want + 1] = f end
  pcall(function()
    a.AttachedPartsNew:ForEach(function(i, e)
      local f = want[i]; if not f then return end
      local s = e:get()
      for j, k in ipairs(PF) do pcall(function() s[k] = f:sub(j, j) == "1" end) end
    end)
  end)
end

function I.stateOf(a) return I.condOf(a) .. "#" .. I.partsOf(a) .. "#" .. I.partFlags(a) end

local function out(msg)
  if N.isHost() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, msg) end
    end
  else
    N.send(msg)
  end
end

I.attOut = function(msg) out(msg) end

function I.present(a)
  if not alive(a) then return false end
  local ok, l = pcall(function() return a:K2_GetActorLocation() end)
  return ok and l and (math.abs(l.X) + math.abs(l.Y) + math.abs(l.Z) > 1)
end

function I.inMyWorld(a)
  if not I.worldAt or os.clock() - I.worldAt > 15 then return true end
  local ok, addr = pcall(function() return a:GetWorld():GetAddress() end)
  return ok and addr == I.worldAddr
end

local function register(a, id)
  id = id or I.nextId
  if id >= I.nextId then I.nextId = id + 1 end
  I.byId[id] = a; I.idOf[full(a)] = id
  I.regAt = I.regAt or {}; I.regAt[id] = os.clock()
  return id
end

local function attached(a) local ok, par = pcall(function() return a:GetAttachParentActor() end); return ok and par ~= nil and par:IsValid() end
I.attached = attached
I.forceSync = I.forceSync or {}
local function rootMesh(a) local ok, m = pcall(function() return a.RootMesh end); if ok and m and m:IsValid() then return m end end
local function setPhysics(a, on) local m = rootMesh(a); if m then pcall(function() m:SetSimulatePhysics(on) end) end end

I.attSent = I.attSent or {}
function I.attMsg(sid, a)
  local okp, par = pcall(function() return a:GetAttachParentActor() end)
  if not (okp and par and par:IsValid()) then return nil end
  local pid = I.idOf[full(par)]
  if type(pid) ~= "number" then return nil end
  local okr, xf = pcall(function() return a:K2_GetRootComponent():GetRelativeTransform() end)
  if not (okr and xf) then return nil end
  local t, q = xf.Translation, xf.Rotation
  return pid, table.concat({"att", sid, pid, f1(t.X), f1(t.Y), f1(t.Z),
    string.format("%.4f", q.X), string.format("%.4f", q.Y), string.format("%.4f", q.Z), string.format("%.4f", q.W)}, "|")
end

function I.attSync(sid, a)
  local pid, msg = I.attMsg(sid, a)
  if pid and I.attSent[sid] ~= pid then I.attSent[sid] = pid; I.attOut(msg) end
end
N.on("att", function(m, from)
  if N.isHost() and from and not from:IsLocalController() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, table.concat(m, "|", 3)) end
    end
  elseif N.isHost() then return end
  local id, pid = tonumber(m[4]), tonumber(m[5])
  local a = I.byId[id]; if not (a and a:IsValid()) then return end
  if pid == 0 then
    pcall(function() a:K2_DetachFromActor(1, 1, 1) end)
    setPhysics(a, not (I.phys and I.phys[id] == false))
    return
  end
  local par = I.byId[pid]; if not (par and par:IsValid()) then return end
  setPhysics(a, false)
  if I.auth then I.auth[id] = nil end
  pcall(function()
    a:K2_AttachToActor(par, FName("None"), 0, 0, 0, false)
    a:K2_SetActorRelativeTransform({Translation = {X = tonumber(m[6]), Y = tonumber(m[7]), Z = tonumber(m[8])},
      Rotation = {X = tonumber(m[9]), Y = tonumber(m[10]), Z = tonumber(m[11]), W = tonumber(m[12])}, Scale3D = {X = 1, Y = 1, Z = 1}}, false, {}, true)
  end)
end)

I.passes = I.passes or {}
function I.pass(name, period, build, fn, onStart, onEnd)
  local st = I.passes[name]; if not st then st = {}; I.passes[name] = st end
  local now = os.clock()
  if not st.arr or st.i > #st.arr then
    if st.t0 and now - st.t0 < period then return end
    st.arr = build(); st.i = 1; st.t0 = now; st.ended = nil
    if onStart then onStart(st) end
  end

  local k = math.max(8, math.ceil(#st.arr / (period * 0.7 * 60)))
  local last = math.min(#st.arr, st.i + k - 1)
  for j = st.i, last do fn(st.arr[j], st) end
  st.i = last + 1
  if st.i > #st.arr and not st.ended then st.ended = true; if onEnd then onEnd(st) end end
end
function I.resetPasses() I.passes = {} end
local function idList() local t = {}; for id in pairs(I.byId) do t[#t + 1] = id end; return t end
I.idList = idList

-- 새로 생긴 거 / 사라진 거 찾기
function I.hostScan(broadcastNew)
  local seen = {}
  for _, a in ipairs(FindAllOf("ItemParent_C") or {}) do
    if alive(a) and I.inMyWorld(a) then
      local k = full(a); seen[k] = true
      if not I.idOf[k] then
        local id = register(a)
        if broadcastNew then N.broadcast(itemMsg(id, a)) end
      end
    end
  end
  for id, a in pairs(I.byId) do
    local gone = true
    if a:IsValid() then
      local ok, k = pcall(full, a)
      gone = not (ok and seen[k])
    end
    if gone then
      I.byId[id] = nil
      if broadcastNew then N.broadcast("rm|" .. id) end
    end
  end
end

N.on("isnap", function(m, from)
  if not N.isHost() then return end
  I.hostScan(false)
  local n = 0
  for id, a in pairs(I.byId) do
    if a:IsValid() then N.sendTo(from, itemMsg(id, a)); n = n + 1 end
  end

  local cc = StaticFindObject("/Game/Items/CrateParent.CrateParent_C")
  if cc and cc:IsValid() then
    for id, a in pairs(I.byId) do
      if a:IsValid() and a:IsA(cc) then
        local ok, v = pcall(function() return a["CrateOpeningTimeline_LidCurve_9EDEA17C4F1CCB731C83678B3D64686B"] end)
        N.sendTo(from, "lid|" .. id .. "|" .. ((ok and type(v) == "number" and v > 0.5) and 1 or 0))
      end
    end
  end

  local na = 0
  for id, a in pairs(I.byId) do
    if a:IsValid() and attached(a) then
      local pid, msg = I.attMsg(id, a)
      if pid then N.sendTo(from, msg); I.attSent[id] = pid; na = na + 1 end
    end
  end
  if na > 0 then log("items: snapshot attachments " .. na) end
  N.sendTo(from, "isnap_end|" .. n)
  I.resyncAt = os.clock() + 3.0
  log("items: snapshot sent " .. n)
end)

local function spawnItem(cls, x, y, z, p, yw, r, cond)
  local c = StaticFindObject(cls)
  if not (c and c:IsValid()) then c = (LoadAny or LoadAsset)(cls) end
  if not (c and c:IsValid()) then log("items: no class " .. cls); return nil end
  local p0 = pc(); if not p0 then return nil end
  local world = p0:GetWorld()
  local q = {X = 0, Y = 0, Z = 0, W = 1}
  local xf = {Rotation = q, Translation = {X = x, Y = y, Z = z}, Scale3D = {X = 1, Y = 1, Z = 1}}
  local a = GS():BeginDeferredActorSpawnFromClass(world, c, xf, 1, nil, 0)
  I.setCondFields(a, cond)
  GS():FinishSpawningActor(a, xf, 0)
  a:K2_SetActorLocationAndRotation({X = x, Y = y, Z = z}, {Pitch = p, Yaw = yw, Roll = r}, false, {}, true)
  return a
end

I.spawnItem = spawnItem

function I.heldByGuests()
  local t, now = {}, os.clock()
  for id, st in pairs(I.remote) do
    if st.holder == "C" and now - (st.t or 0) < 1.5 then t[id] = true end
  end
  return t
end

N.on("it", function(m)
  if N.isHost() then return end

  if not I.asked then return end
  local id, fn, cls = tonumber(m[4]), m[5], m[6]
  local x, y, z, p, yw, r = tonumber(m[7]), tonumber(m[8]), tonumber(m[9]), tonumber(m[10]), tonumber(m[11]), tonumber(m[12])
  local a = I.byId[id]
  if not (a and a:IsValid()) then

    if not I.candIdx or os.clock() - (I.candAt or 0) > 3 then
      I.candIdx, I.candAt = {}, os.clock()
      for _, cand in ipairs(FindAllOf("ItemParent_C") or {}) do
        if I.present(cand) and I.inMyWorld(cand) then
          local key = fname(cand) .. "|" .. classPath(cand)
          local t = I.candIdx[key]; if not t then t = {}; I.candIdx[key] = t end
          t[#t + 1] = cand
        end
      end
    end
    local list = I.candIdx[fn .. "|" .. cls]
    if list then
      for j = #list, 1, -1 do
        local cand = list[j]; table.remove(list, j)
        if cand:IsValid() and not I.idOf[full(cand)] then a = cand; break end
      end
    end
    if not a then a = spawnItem(cls, x, y, z, p, yw, r, m[18]); I.spawned = (I.spawned or 0) + 1 end
    if not a then return end
    register(a, id)
  end
  a:K2_SetActorLocationAndRotation({X = x, Y = y, Z = z}, {Pitch = p, Yaw = yw, Roll = r}, false, {}, true)

  if m[13] then setPhysics(a, m[13] == "1"); I.phys = I.phys or {}; I.phys[id] = (m[13] == "1") end
  if m[14] and m[14] ~= "" then I.partsAdded = (I.partsAdded or 0) + I.applyParts(a, m[14]) end
  if m[19] and m[19] ~= "" then I.applyPartFlags(a, m[19]) end
  if m[15] then I.applySale(a, m[15], m[16], m[17]) end
  if m[18] then I.applyCond(a, m[18]) end
  I.stateCache = I.stateCache or {}; I.stateCache[full(a)] = I.stateOf(a)
  I.snapSeen = I.snapSeen or {}; I.snapSeen[full(a)] = true
  I.auth = I.auth or {}; I.auth[id] = {x, y, z, p, yw, r}
end)

N.on("isnap_end", function(m)
  if N.isHost() then return end

  local removed = 0
  for _, a in ipairs(FindAllOf("ItemParent_C") or {}) do
    if a:IsValid() and I.inMyWorld(a) and not (I.snapSeen and I.snapSeen[full(a)]) then a:K2_DestroyActor(); removed = removed + 1 end
  end
  log(string.format("items: snapshot %s from host, spawned %d, removed local %d, parts added %d, for sale %d", m[4], I.spawned or 0, removed, I.partsAdded or 0, I.forSale or 0))
  I.snapSeen = nil; I.synced = true
end)

N.on("rm", function(m)
  local id = tonumber(m[4]); local a = I.byId[id]
  if a and a:IsValid() then a:K2_DestroyActor() end
  I.byId[id] = nil
end)

N.on("mv", function(m, from)
  local id = tonumber(m[4]); local a = I.byId[id]
  if N.isHost() and from and not from:IsLocalController() then

    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then
        N.sendTo(p, table.concat(m, "|", 3))
      end
    end
  end
  if not (a and a:IsValid()) then return end
  local x, y, z = tonumber(m[5]), tonumber(m[6]), tonumber(m[7])
  if m[11] == "S" then

    if I.remote[id] then return end
    if attached(a) then return end
    local l = a:K2_GetActorLocation()
    I.auth = I.auth or {}; I.auth[id] = {x, y, z, tonumber(m[8]), tonumber(m[9]), tonumber(m[10])}
    if math.abs(l.X - x) + math.abs(l.Y - y) + math.abs(l.Z - z) < 5 then return end
    a:K2_SetActorLocationAndRotation({X = x, Y = y, Z = z}, {Pitch = tonumber(m[8]), Yaw = tonumber(m[9]), Roll = tonumber(m[10])}, false, {}, true)
    return
  end
  if worn(id) then return end
  local st = I.remote[id]
  if not st then
    st = {}; I.remote[id] = st; setPhysics(a, false)
    pcall(function() a:SetActorEnableCollision(false) end)
  end
  st.t = os.clock(); st.holder = m[11]
  a:K2_SetActorLocationAndRotation({X = x, Y = y, Z = z}, {Pitch = tonumber(m[8]), Yaw = tonumber(m[9]), Roll = tonumber(m[10])}, false, {}, true)
  if m[11] ~= "S" then I.remoteHold = {id = id, x = x, y = y, z = z, t = os.clock()} end
end)
N.on("cond", function(m, from)
  if N.isHost() and from and not from:IsLocalController() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, table.concat(m, "|", 3)) end
    end
  end
  local id = tonumber(m[4]); local a = I.byId[id]
  if not alive(a) then return end
  if m[6] == nil then I.applyCond(a, m[5]); return end
  local parts, flags = m[6] or "", m[7] or ""

  local function rwb(c) local v = {}; for x in (c or ""):gmatch("[^,]+") do v[#v + 1] = x end; return (v[1] or "") .. (v[2] or "") .. (v[4] or "") end
  if rwb(I.condOf(a)) ~= rwb(m[5]) or I.partsOf(a) ~= parts or I.partFlags(a) ~= flags then
    I.respawn(id, m[5], parts, flags)
  else
    I.applyCond(a, m[5])
    I.stateCache = I.stateCache or {}; I.stateCache[full(a)] = m[5] .. "#" .. parts .. "#" .. flags
  end
end)

function I.respawn(id, cond, parts, flags)
  local a = I.byId[id]
  if not I.present(a) then return end
  if id == I.holding then
    I.applyParts(a, parts); I.applyPartFlags(a, flags); I.applyCond(a, cond); return
  end
  local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation()
  local phys = false; pcall(function() phys = a.RootMesh:IsSimulatingPhysics(FName("None")) end)
  local sale, cur, sell = "0", "0", "0"
  pcall(function() sale = a.IsForSale and "1" or "0"; cur = tostring(a.CurrentPrice); sell = tostring(a.SellingPrice) end)
  local par, rel
  pcall(function()
    local p = a:GetAttachParentActor()
    if p and p:IsValid() then par = p; rel = a:K2_GetRootComponent():GetRelativeTransform() end
  end)
  local b = spawnItem(classPath(a), l.X, l.Y, l.Z, r.Pitch, r.Yaw, r.Roll, cond)
  if not alive(b) then return end
  I.idOf[full(a)] = nil
  pcall(function() a:K2_DestroyActor() end)
  if parts ~= "" then I.applyParts(b, parts) end
  I.applyPartFlags(b, flags)
  I.applyCond(b, cond)
  if sale == "1" then I.applySale(b, sale, cur, sell) end
  register(b, id)
  if par and par:IsValid() and rel then
    setPhysics(b, false)
    pcall(function()
      b:K2_AttachToActor(par, FName("None"), 0, 0, 0, false)
      b:K2_SetActorRelativeTransform(rel, false, {}, true)
    end)
  elseif I.remote[id] then
    setPhysics(b, false); pcall(function() b:SetActorEnableCollision(false) end)
  else
    setPhysics(b, phys)
  end
  I.stateCache = I.stateCache or {}; I.stateCache[full(b)] = I.stateOf(b)
  log("items: " .. id .. " rebuilt with new state (" .. b:GetClass():GetFName():ToString() .. ")")
end
N.on("rel", function(m) local st = I.remote[tonumber(m[4])]; if st then st.released = os.clock() end end)
N.on("fin", function(m, from)
  local id = tonumber(m[4]); local a = I.byId[id]
  if N.isHost() and from and not from:IsLocalController() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, table.concat(m, "|", 3)) end
    end
  end
  if not (a and a:IsValid()) then return end
  if worn(id) then I.remote[id] = nil; return end
  local phys = m[5] == "1"
  I.phys = I.phys or {}; I.phys[id] = phys
  I.remote[id] = nil
  pcall(function() a:SetActorEnableCollision(true) end)
  if I.clientOwned then I.clientOwned[id] = nil end
  local x, y, z = tonumber(m[6]), tonumber(m[7]), tonumber(m[8])
  a:K2_SetActorLocationAndRotation({X = x, Y = y, Z = z}, {Pitch = tonumber(m[9]), Yaw = tonumber(m[10]), Roll = tonumber(m[11])}, false, {}, true)
  setPhysics(a, phys)
  I.auth = I.auth or {}; I.auth[id] = {x, y, z, tonumber(m[9]), tonumber(m[10]), tonumber(m[11])}
  if N.isHost() then I.sentPos = I.sentPos or {}; I.sentPos[id] = {x, y, z, tonumber(m[10]), tonumber(m[9]), tonumber(m[11])} end
end)

I.remoteCrouch = I.remoteCrouch or 0
N.on("cr", function(m, from)
  I.remoteCrouch = tonumber(m[4]) or 0
  if N.isHost() and from and not from:IsLocalController() then return end
end)
N.on("gest", function(m)
  I.gesture = {x = tonumber(m[5]), y = tonumber(m[6]), z = tonumber(m[7]), t = os.clock()}
end)

function I.moving(a)
  if not (a and a:IsValid()) then return false end
  local ok, mv = pcall(function()
    local v = a.RootMesh:GetPhysicsLinearVelocity(FName("None"))
    return v.X * v.X + v.Y * v.Y + v.Z * v.Z > 15 * 15
  end)
  return ok and mv
end
function I.finishTail()
  local t = I.tail; I.tail = nil
  if not t then return end
  local a = I.byId[t.id]
  if a and a:IsValid() then
    local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation()
    local ph = 0; local rm = a.RootMesh
    if rm and rm:IsValid() and rm:IsSimulatingPhysics(FName("None")) then ph = 1 end
    out(table.concat({"fin", t.id, ph, f1(l.X), f1(l.Y), f1(l.Z), f1(r.Pitch), f1(r.Yaw), f1(r.Roll)}, "|"))
    I.auth = I.auth or {}; I.auth[t.id] = {l.X, l.Y, l.Z, r.Pitch, r.Yaw, r.Roll}
  end
end

local function heldItem(pawn)
  local ok1, h = pcall(function() return pawn.ItemInHand end)
  if ok1 and h and h:IsValid() then return h end
  local ok2, e = pcall(function() return pawn.EquippedItem end)
  if ok2 and e and e:IsValid() then return e end
end

-- 매 프레임. 손에 든 거 위치 스트리밍 + 이것저것
function I.step()
  local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
  local pawn = p.Pawn
  if not pawn:IsA(StaticFindObject("/Script/Engine.Character")) then return end
  local wn = worldKey(p:GetWorld())
  if I.world ~= wn then I.reset(); I.world = wn end
  local now = os.clock()

  if not N.isHost() and not I.synced and not I.asked then
    I.asked = true; N.send("isnap"); log("items: snapshot requested")
  end

  if N.isHost() then
    I.pass("hscan", 1.0, function() return FindAllOf("ItemParent_C") or {} end, function(a, st)
      if I.present(a) and I.inMyWorld(a) then
        local k = full(a); st.seen[k] = true
        if not I.idOf[k] then local id = register(a); N.broadcast(itemMsg(id, a)) end
      end
    end, function(st) st.seen = {} end, function(st)
      for id, a in pairs(I.byId) do

        if not (I.regAt and I.regAt[id] and I.regAt[id] >= st.t0) then
          local gone = true
          if a:IsValid() then local ok, k = pcall(full, a); gone = not (ok and st.seen[k]) end
          if gone then I.byId[id] = nil; N.broadcast("rm|" .. id) end
        end
      end
    end)
  end

  if N.isHost() and (not I.lastSettle or now - I.lastSettle > 0.5) then
    I.lastSettle = now
    I.sentPos = I.sentPos or {}

    local due = {}
    for fid, ts in pairs(I.forceSync) do
      local keep = {}
      for _, t in ipairs(ts) do if now >= t then due[fid] = true else keep[#keep + 1] = t end end
      if #keep > 0 then I.forceSync[fid] = keep else I.forceSync[fid] = nil end
    end
    if not I.lastFull or now - I.lastFull > 20 then
      I.lastFull = now
      local others = {}
      for _, c in ipairs(Controllers()) do
        if c:IsValid() and not c:IsLocalController() and c.Pawn and c.Pawn:IsValid() then others[#others + 1] = c.Pawn:K2_GetActorLocation() end
      end
      for sid, a in pairs(I.byId) do
        if a:IsValid() then
          local l = a:K2_GetActorLocation()
          for _, o in ipairs(others) do
            if (l.X - o.X) ^ 2 + (l.Y - o.Y) ^ 2 < 2500 ^ 2 then due[sid] = true; break end
          end
        end
      end
    end
    for sid in pairs(due) do
      local a = I.byId[sid]
      if a and a:IsValid() and sid ~= I.holding and not I.remote[sid] and not attached(a) then
        local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation()
        out(table.concat({"mv", sid, f1(l.X), f1(l.Y), f1(l.Z), f1(r.Pitch), f1(r.Yaw), f1(r.Roll), "S"}, "|"))
        I.sentPos[sid] = {l.X, l.Y, l.Z, r.Yaw, r.Pitch, r.Roll}
      end
    end
    if I.resyncAt and now > I.resyncAt then I.resyncAt = nil; I.sentPos = {}; I.forceNext = true end
  end

  if N.isHost() then
    I.sentPos = I.sentPos or {}; I.hot = I.hot or {}
    local function settle(sid, st)
      local a = I.byId[sid]
      if not (a and a:IsValid()) or sid == I.holding or I.remote[sid] then return end
      if I.clientOwned and I.clientOwned[sid] and I.clientOwned[sid] > now then return end
      local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation()
      local o = I.sentPos[sid]
      if not o or math.abs(o[1] - l.X) + math.abs(o[2] - l.Y) + math.abs(o[3] - l.Z) > 3
         or math.abs(o[4] - r.Yaw) + math.abs(o[5] - r.Pitch) + math.abs(o[6] - r.Roll) > 4 then
        if attached(a) then I.attSync(sid, a); return end
        if I.attSent[sid] then I.attSent[sid] = nil; I.attOut("att|" .. sid .. "|0") end
        if o or (st and st.force) then out(table.concat({"mv", sid, f1(l.X), f1(l.Y), f1(l.Z), f1(r.Pitch), f1(r.Yaw), f1(r.Roll), "S"}, "|")) end
        I.sentPos[sid] = {l.X, l.Y, l.Z, r.Yaw, r.Pitch, r.Roll}
        if o then I.hot[sid] = now + 2.0 end
      end
    end
    I.pass("settle", 1.0, idList, settle, function(st) st.force = I.forceNext; I.forceNext = nil end)
    I.pass("hot", 0.2, function()
      local t = {}
      for id, untilT in pairs(I.hot) do if untilT > now then t[#t + 1] = id else I.hot[id] = nil end end
      return t
    end, function(sid) settle(sid, nil) end)
  end

  if not N.isHost() and I.synced then

    I.pass("cscan", 1.0, function() return FindAllOf("ItemParent_C") or {} end, function(a) I.clientNew(a) end)

    I.pass("crm", 0.7, idList, function(id) I.checkRemoved(id) end)
  end

  if not N.isHost() and I.synced then
    I.pass("drift", 1.5, function() local t = {}; for id in pairs(I.auth or {}) do t[#t + 1] = id end; return t end, function(did)
      local au = I.auth and I.auth[did]; local a = I.byId[did]
      if not (au and a and a:IsValid()) then return end
      if did == I.holding or I.remote[did] or (I.tail and I.tail.id == did) or (I.finAt and I.finAt[did]) then return end
      local l = a:K2_GetActorLocation()
      if math.abs(l.X - au[1]) + math.abs(l.Y - au[2]) + math.abs(l.Z - au[3]) <= 6 then return end
      if attached(a) then I.auth[did] = nil; return end

      if I.moving(a) then return end
      a:K2_SetActorLocationAndRotation({X = au[1], Y = au[2], Z = au[3]}, {Pitch = au[4], Yaw = au[5], Roll = au[6]}, false, {}, true)
      pcall(function() a.RootMesh:SetPhysicsLinearVelocity({X = 0, Y = 0, Z = 0}, false, FName("None")) end)
      I.driftFixed = (I.driftFixed or 0) + 1
    end)
  end

  for fid, t in pairs(I.finAt or {}) do
    if now > t then
      I.finAt[fid] = nil
      local a = I.byId[fid]
      if a and alive(a) then
        local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation()
        local ph = 0; local rm = a.RootMesh
        if rm and rm:IsValid() and rm:IsSimulatingPhysics(FName("None")) then ph = 1 end
        out(table.concat({"fin", fid, ph, f1(l.X), f1(l.Y), f1(l.Z), f1(r.Pitch), f1(r.Yaw), f1(r.Roll)}, "|"))
        I.auth = I.auth or {}; I.auth[fid] = {l.X, l.Y, l.Z, r.Pitch, r.Yaw, r.Roll}
      end
    end
  end

  if N.isHost() or I.synced then
    I.stateCache = I.stateCache or {}
    I.pass("cond", 3.0, idList, function(cid)
      local a = I.byId[cid]
      if alive(a) then
        local k = full(a); local c, parts, flags = I.condOf(a), I.partsOf(a), I.partFlags(a)
        local st = c .. "#" .. parts .. "#" .. flags
        if I.stateCache[k] and I.stateCache[k] ~= st then
          out(table.concat({"cond", cid, c, parts, flags}, "|"))
          log("items: " .. cid .. " changed (" .. a:GetClass():GetFName():ToString() .. ") " .. st)
        end
        I.stateCache[k] = st
      end
    end)
  end

  if not I.lastLid or now - I.lastLid > 0.25 then I.lastLid = now; I.lidScan() end

  local okc, cr = pcall(function() return pawn.IsCrouching end)
  cr = (okc and cr) and 1 or 0
  if cr ~= I.myCrouch then I.myCrouch = cr; out("cr|" .. cr) end

  local h = heldItem(pawn)
  local id = h and I.idOf[full(h)]
  if id and id ~= I.holding then

    local l = h:K2_GetActorLocation(); local pl = pawn:K2_GetActorLocation()
    if l.Z < pl.Z - 40 then out(string.format("gest|reach|%s|%s|%s", f1(l.X), f1(l.Y), f1(l.Z))) end
  end
  if I.holding and I.holding ~= id then
    if I.tail then I.finishTail() end
    out("rel|" .. I.holding); I.tail = {id = I.holding, until_ = now + 2.0}
  end
  I.holding = id
  if I.tail and worn(I.tail.id) then I.tail = nil end

  if I.tail and now >= I.tail.until_ and (now > I.tail.until_ + 8 or not I.moving(I.byId[I.tail.id])) then
    I.finishTail()
  end

  if id and I.byId[id] and (not I.lastHeldScan or now - I.lastHeldScan > 0.3) then
    I.lastHeldScan = now
    local box = I.byId[id]
    I.heldContents = I.heldContents or {}
    pcall(function()
      box.ItemsInContainer:ForEach(function(_, e)
        local it = e:get()
        local cid = it and it:IsValid() and I.idOf[full(it)]
        if type(cid) == "number" and not I.heldContents[cid] and attached(it) then
          local pid, msg = I.attMsg(cid, it)
          if pid == id then I.heldContents[cid] = id; I.attSent[cid] = id; out(msg) end
        end
      end)
    end)
  end
  if I.heldContents and next(I.heldContents) and id == nil and not I.contentsReleaseAt then I.contentsReleaseAt = now + 0.6 end
  if I.contentsReleaseAt and now > I.contentsReleaseAt then
    I.contentsReleaseAt = nil
    for cid in pairs(I.heldContents or {}) do
      local it = I.byId[cid]
      if alive(it) and not attached(it) then
        I.attSent[cid] = nil
        out("att|" .. cid .. "|0")
        local l, r = it:K2_GetActorLocation(), it:K2_GetActorRotation()
        local ph = 0; local rm = it.RootMesh
        if rm and rm:IsValid() and rm:IsSimulatingPhysics(FName("None")) then ph = 1 end
        out(table.concat({"fin", cid, ph, f1(l.X), f1(l.Y), f1(l.Z), f1(r.Pitch), f1(r.Yaw), f1(r.Roll)}, "|"))
        I.auth = I.auth or {}; I.auth[cid] = {l.X, l.Y, l.Z, r.Pitch, r.Yaw, r.Roll}
      end
    end
    I.heldContents = {}
  end
  local sendId = id or (I.tail and I.tail.id)
  if sendId and worn(sendId) then sendId = nil end
  if sendId and (not I.lastSend or now - I.lastSend >= 1 / I.sendHz) then
    local a = I.byId[sendId]
    if a and a:IsValid() then
      I.lastSend = now
      local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation()
      out(table.concat({"mv", sendId, f1(l.X), f1(l.Y), f1(l.Z), f1(r.Pitch), f1(r.Yaw), f1(r.Roll), mine()}, "|"))
    end
  end

  for rid, st in pairs(I.remote) do
    if now - st.t > 0.8 then
      local a = I.byId[rid]
      if a and a:IsValid() and not worn(rid) then
        pcall(function() a:SetActorEnableCollision(true) end)
        setPhysics(a, not (I.phys and I.phys[rid] == false))
      end
      I.remote[rid] = nil
    end
  end
end

I.pendingNew = I.pendingNew or {}
I.nextTmp = I.nextTmp or 1
function I.clientNew(a)
  if alive(a) and I.inMyWorld(a) then
    local k = full(a)
    if not I.idOf[k] then
      local tmp = I.nextTmp; I.nextTmp = tmp + 1
      I.pendingNew[tmp] = a; I.idOf[k] = "pending"
      local msg = itemMsg(0, a):gsub("^it|0|[^|]*|", "")
      N.send("cnew|" .. tmp .. "|" .. msg)
    end
  end
end
function I.clientScan()
  for _, a in ipairs(FindAllOf("ItemParent_C") or {}) do I.clientNew(a) end
  I.clientRemovals()
end
function I.checkRemoved(id)
  local a = I.byId[id]; if not a then return end
  local ok, valid = pcall(I.present, a)
  if not (ok and valid) then
    I.byId[id] = nil
    if not (I.suppressCrmUntil and os.clock() < I.suppressCrmUntil) then N.send("crm|" .. id) end
  end
end
function I.clientRemovals()
  for id in pairs(I.byId) do I.checkRemoved(id) end
end

N.on("cnew", function(m, from)
  if not N.isHost() then return end
  local tmp, cls = m[4], m[5]
  local a = spawnItem(cls, tonumber(m[6]), tonumber(m[7]), tonumber(m[8]), tonumber(m[9]), tonumber(m[10]), tonumber(m[11]), m[17])
  if not a then return end
  if m[12] then setPhysics(a, m[12] == "1") end
  if m[13] and m[13] ~= "" then I.applyParts(a, m[13]) end
  if m[18] and m[18] ~= "" then I.applyPartFlags(a, m[18]) end
  if m[14] then I.applySale(a, m[14], m[15], m[16]) end
  if m[17] then I.applyCond(a, m[17]) end
  I.stateCache = I.stateCache or {}; I.stateCache[full(a)] = I.stateOf(a)

  setPhysics(a, false)
  local id = register(a)
  I.clientOwned = I.clientOwned or {}; I.clientOwned[id] = os.clock() + 6
  I.sentPos = I.sentPos or {}
  local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation()
  I.sentPos[id] = {l.X, l.Y, l.Z, r.Yaw, r.Pitch, r.Roll}
  N.sendTo(from, "cmap|" .. tmp .. "|" .. id)
  for _, p in ipairs(Controllers()) do
    if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, itemMsg(id, a)) end
  end
end)

N.on("cmap", function(m)
  local tmp, id = tonumber(m[4]), tonumber(m[5])
  local a = I.pendingNew[tmp]; I.pendingNew[tmp] = nil
  if a and a:IsValid() then
    register(a, id)
    I.finAt = I.finAt or {}; I.finAt[id] = os.clock() + 2.5
  else N.send("crm|" .. id) end
end)

N.on("crm", function(m, from)
  if not N.isHost() then return end
  local id = tonumber(m[4]); local a = I.byId[id]
  I.byId[id] = nil
  if a and a:IsValid() then I.idOf[full(a)] = nil; a:K2_DestroyActor() end
  for _, p in ipairs(Controllers()) do
    if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, "rm|" .. id) end
  end
end)

local LIDCURVE = "CrateOpeningTimeline_LidCurve_9EDEA17C4F1CCB731C83678B3D64686B"
local function lidOpen(a)
  local ok, v = pcall(function() return a[LIDCURVE] end)
  return ok and type(v) == "number" and v > 0.5
end
I.lidOpen = lidOpen
I.lidState = I.lidState or {}
I.lidWant = I.lidWant or {}
I.lidWantT = I.lidWantT or {}
-- 상자 뚜껑 상태
function I.lidScan()
  I.crateClass = (I.crateClass and I.crateClass:IsValid()) and I.crateClass or StaticFindObject("/Game/Items/CrateParent.CrateParent_C")
  if not (I.crateClass and I.crateClass:IsValid()) then return end
  local now = os.clock()

  if not I.openHooked then
    I.openHooked = true
    pcall(RegisterHook, "/Game/Items/CrateParent.CrateParent_C:Open", function(self)
      local c = self:get(); local cid = I.idOf[full(c)]
      if cid and type(cid) == "number" and I.lidWant[cid] == nil then
        I.openTry = I.openTry or {}; I.openTry[cid] = {t = os.clock(), wasOpen = lidOpen(c)}
      end
    end)
  end
  for cid, tr in pairs(I.openTry or {}) do
    if now - tr.t > 0.45 then
      local c = I.byId[cid]
      if c and c:IsValid() and tr.wasOpen and lidOpen(c) then
        pcall(function() c.Overstacked = false; c.PlayingAnimation = false; c.CrateOpeningTimeline:Reverse() end)
        log("crate " .. cid .. ": close was refused by the game, forced")
      end
      I.openTry[cid] = nil
    end
  end
  I.crateContents = I.crateContents or {}
  for id, a in pairs(I.byId) do
    if a:IsValid() and a:IsA(I.crateClass) then
      local open = lidOpen(a)
      if N.isHost() then
        I.contentsAt = I.contentsAt or {}
        if not open and now - (I.contentsAt[id] or 0) > 1.0 then
          I.contentsAt[id] = now
          local ids = {}
          pcall(function() a.ItemsInContainer:ForEach(function(i, e) local it = e:get(); local cid = it and it:IsValid() and I.idOf[full(it)]; if cid then ids[#ids + 1] = cid end end) end)
          I.crateContents[id] = ids
        elseif open and I.lidState[id] == false and I.crateContents[id] then

          for _, cid in ipairs(I.crateContents[id]) do I.forceSync[cid] = {now + 1.5, now + 4.0} end
          I.crateContents[id] = nil
        end
      end
      local want = I.lidWant[id]
      if want ~= nil then

        if open == want or now - (I.lidWantT[id] or 0) > 3 then I.lidWant[id] = nil
        elseif not want and now - (I.lidWantT[id] or 0) > 0.4 and not I.lidForced then

          pcall(function() a.Overstacked = false; a.PlayingAnimation = false; a.CrateOpeningTimeline:Reverse() end)
          I.lidWantT[id] = now - 2.0
        end
        I.lidState[id] = open
      elseif I.lidState[id] ~= nil and I.lidState[id] ~= open then
        out("lid|" .. id .. "|" .. (open and 1 or 0))
        I.lidState[id] = open
      else
        I.lidState[id] = open
      end
    end
  end
end
N.on("lid", function(m, from)
  local id, want = tonumber(m[4]), m[5] == "1"
  if N.isHost() and from and not from:IsLocalController() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, table.concat(m, "|", 3)) end
    end
  end
  local a = I.byId[id]
  if not (a and a:IsValid()) then return end
  if lidOpen(a) ~= want and I.lidWant[id] == nil then
    I.lidWant[id] = want; I.lidWantT[id] = os.clock()
    pcall(function() a:Open() end)
  end
end)

function I.mapChange()
  I.reset()
  I.worldAddr = nil
  I.world = nil
  I.candIdx = nil
end

function I.reset()
  I.byId, I.idOf, I.remote, I.sentPos = {}, {}, {}, {}
  I.pendingNew, I.lidState, I.lidWant, I.lidWantT, I.auth, I.finAt = {}, {}, {}, {}, {}, {}
  I.synced, I.asked, I.holding, I.tail, I.remoteHold, I.gesture = nil, nil, nil, nil, nil, nil
  I.nextId = 1; I.spawned = 0
  I.passes = {}; I.attSent = {}
  I.worldAt = os.clock()
  pcall(function() I.worldAddr = pc():GetWorld():GetAddress() end)
end

if not I.loop then
  I.loop = LoopInGameThreadAfterFrames(1, function()
    local ok, err = xpcall(I.step, debug.traceback)
    if not ok and not I.errShown then I.errShown = true; log("coop_items error: " .. tostring(err)) end
  end)
end
log("coop_items on")
return I

-- 복사본 맵의 아이템 저장/복원
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local PS = _G.CoopPersist or {}
_G.CoopPersist = PS
PS.far = 200000
PS.physLater = PS.physLater or {}
PS.origin = PS.origin or {}
PS.backedUp = PS.backedUp or {}

local F = {
  id = "ID_41_B2F941EB4E2EF9EA8F63B69FDC8E26C0", tr = "Transform_2_0FBDAF5B4BD0269AEB2716A1E779901F",
  sell = "SellingPrice_5_947F03214C0F3A692C2127AACC3FA865", sale = "IsForSale_8_B72C339348C1CF7A8A28D981425E4393",
  metal = "MetalsRestored_10_9B1CB89A4DBA3705CCDF0FB72814BAB0", wood = "WoodRestored_12_149E111943364495D44BF18F718F8210",
  tog = "Toggled_14_AF3364F14E338BF2B213A784F462DDC2", dur = "Durability_17_FEC43F8E491F3A6640865389337BAEA9",
  parts = "AttachedParts_43_E8B4B0B74EFBC5F734F005970E829602", phys = "SimulatesPhysics_32_2B83024B4DB872F7E79A11B1A3AF7076",
  museum = "IsInMuseumSlot_34_4B92AC4F4B6D75C5113C8B8DD0CFF08A", box = "ItemInBox_42_45EA67F3443C554A332EB984C7911739",
  beyond = "BeyondRepair_45_FCCB93EA4A357F1FBA949C9BC58AAF2C", notag = "DisablePriceTag_47_0F50AA2E4478FED0235ECAB6CDF10BF3",
  ptr = "Transform_2_0FBDAF5B4BD0269AEB2716A1E779901F",
}
local function gi() return FindFirstOf("OstaGameInstance_C") end
local function lib() return StaticFindObject("/Game/OstaFunctionLibrary.Default__OstaFunctionLibrary_C") end
local function slotOf(map) local g = gi(); return "Save" .. tostring(g and g.CurrentSave or 1) .. map end
local function savePath(slot)
  local base = os.getenv("LOCALAPPDATA") or ""
  return base .. "/Osta/Saved/SaveGames/" .. slot .. ".sav"
end

function PS.backup(slot)
  if PS.backedUp[slot] then return end
  PS.backedUp[slot] = true
  local src = io.open(savePath(slot), "rb"); if not src then return end
  local data = src:read("*a"); src:close()
  os.execute('mkdir "' .. (MODDIR .. "backups"):gsub("/", "\\") .. '" 2>nul')
  local dst = io.open(MODDIR .. "backups/" .. slot .. "_" .. os.date("%Y%m%d_%H%M%S") .. ".sav", "wb")
  if dst then dst:write(data); dst:close(); log("persist: backup " .. slot) end
end

PS.keepHostBackups = 5
local function listDir(pattern)
  local t = {}
  local ok = pcall(function()
    local f = io.popen('dir /b ' .. pattern .. ' 2>nul')
    if f then for line in f:lines() do t[#t + 1] = line end; f:close() end
  end)
  return ok and t or {}
end
function PS.backupSlotAll(slot)
  local dir = ((os.getenv("LOCALAPPDATA") or "") .. "/Osta/Saved/SaveGames/"):gsub("/", "\\")
  local root = (MODDIR .. "backups"):gsub("/", "\\")
  local prefix = "Save" .. slot
  local files = {}
  for _, name in ipairs(listDir('"' .. dir .. prefix .. '*.sav"')) do

    if name:sub(1, #prefix) == prefix and name:sub(#prefix + 1, #prefix + 1):match("%a") then files[#files + 1] = name end
  end
  if #files == 0 then log("persist: host backup - slot " .. slot .. " has no files yet"); return 0 end
  local stamp = "host_slot" .. slot .. "_" .. os.date("%Y%m%d_%H%M%S")
  os.execute('mkdir "' .. root .. "\\" .. stamp .. '" 2>nul')
  local n = 0
  for _, name in ipairs(files) do
    local src = io.open(dir .. name, "rb")
    if src then
      local data = src:read("*a"); src:close()
      local dst = io.open(root .. "\\" .. stamp .. "\\" .. name, "wb")
      if dst then dst:write(data); dst:close(); n = n + 1 end
    end
  end

  local old = {}
  for _, d in ipairs(listDir('"' .. root .. '\\host_slot' .. slot .. '_*" /ad')) do
    if d:match("^host_slot" .. slot .. "_%d+_%d+$") then old[#old + 1] = d end
  end
  table.sort(old)
  for i = 1, #old - PS.keepHostBackups do os.execute('rmdir /s /q "' .. root .. "\\" .. old[i] .. '" 2>nul') end
  log("persist: host backup of slot " .. slot .. ": " .. n .. " files -> backups\\" .. stamp)
  return n
end

function PS.idToClass(id) local o = {}; pcall(function() lib():IDToItem(id, pc(), pc(), o) end); return o.Item end
function PS.classToId(cls) local o = {}; pcall(function() lib():ItemToID(cls, pc(), pc(), o) end); return o.ItemId end

local function inBox(l, ox) return math.abs(l.X - ox) < 150000 end
local function load(slot)
  local ok, obj = pcall(function()
    if not GS():DoesSaveGameExist(slot, 0) then return nil end
    return GS():LoadGameFromSlot(slot, 0)
  end)
  if ok and obj and obj:IsValid() then return obj end
end

function PS.loadFor(map) return load(slotOf(map)) end

-- 세이브에서 꺼내서 조금씩 스폰 (한 번에 600개는 렉)
function PS.restoreInstance(map)
  if not N.isHost() then return end
  local e = _G.CoopStream and CoopStream.inst[map]; if not e then return end

  if PS.spawnQ and PS.spawnQ.map ~= map then log("persist: " .. map .. " waits - " .. PS.spawnQ.map .. " is still being restored"); e.restored = os.clock() + 2.0; return end
  local obj = load(slotOf(map))
  if not obj then log("persist: no save for " .. map .. ", keeping default contents"); return end
  local cnt = 0; pcall(function() cnt = obj.Items:GetArrayNum() end)
  if cnt == 0 then log("persist: save of " .. map .. " has no items, keeping default contents"); return end

  for _, p in ipairs(Controllers()) do
    if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, "instclear|" .. e.ox) end
  end
  PS.clearInstance(e.ox)

  local rows = {}
  obj.Items:ForEach(function(i, it)
    local d = it:get()
    local t = d[F.tr]
    local row = {id = d[F.id], sale = d[F.sale], sell = d[F.sell], metal = d[F.metal], wood = d[F.wood], tog = d[F.tog],
      dur = d[F.dur], notag = d[F.notag], beyond = d[F.beyond], phys = d[F.phys], parts = {},
      xf = {Rotation = {X = t.Rotation.X, Y = t.Rotation.Y, Z = t.Rotation.Z, W = t.Rotation.W},
        Translation = {X = t.Translation.X + e.ox, Y = t.Translation.Y + e.oy, Z = t.Translation.Z + e.oz},
        Scale3D = {X = t.Scale3D.X, Y = t.Scale3D.Y, Z = t.Scale3D.Z}}}
    pcall(function() d[F.parts]:ForEach(function(j, pid) row.parts[#row.parts + 1] = pid:get() end) end)
    rows[#rows + 1] = row
  end)
  PS.spawnQ = {rows = rows, i = 0, n = 0, map = map}
  log("persist: restoring " .. #rows .. " saved items into " .. map)
end
PS.batch = 40
function PS.spawnRow(world, r)
  local cls = PS.idToClass(r.id)
  if not (cls and cls:IsValid()) then return false end
  local xf = r.xf
  local a = GS():BeginDeferredActorSpawnFromClass(world, cls, xf, 1, nil, 0)

  local function fields()
    a.IsForSale = r.sale; a.SellingPrice = r.sell; a.MetalsRestored = r.metal; a.WoodRestored = r.wood
    a.Toggled = r.tog; a.Durability = r.dur; a.PriceTagDisabled = r.notag
  end
  pcall(fields)
  GS():FinishSpawningActor(a, xf, 0)
  pcall(function() a:K2_SetActorTransform(xf, false, {}, true) end)
  pcall(fields)
  pcall(function() a:SetMaterialsData() end)
  if r.beyond then pcall(function() a.BeyondRepair = true; a:MakeBeyondRepair() end) end
  for _, pid in ipairs(r.parts) do pcall(function() local pc_ = PS.idToClass(pid); if pc_ then a:AddPartToTarget(a, pc_, false, false, {}) end end) end
  pcall(function() a:SetPartsVisible() end)
  pcall(function() a:RefreshPriceTag() end)

  pcall(function() a.RootMesh:SetSimulatePhysics(false) end)
  if r.phys then PS.physLater[a:GetFullName()] = a end
  PS.origin[a:GetFullName()] = xf
  return true
end
if not PS.spawnLoop then
  PS.spawnLoop = LoopInGameThreadWithDelay(50, function()
    local q = PS.spawnQ; if not q then return end

    if not (_G.CoopStream and CoopStream.inst[q.map]) then PS.spawnQ = nil; return end
    pcall(function()
      local world = pc():GetWorld()
      local stop = math.min(#q.rows, q.i + PS.batch)
      for k = q.i + 1, stop do if PS.spawnRow(world, q.rows[k]) then q.n = q.n + 1 end end
      q.i = stop
      if q.i >= #q.rows then
        PS.spawnQ = nil
        PS.physAt = os.clock() + 3.0
        local e = _G.CoopStream and CoopStream.inst[q.map]; if e then e.restored = true; e.lastSave = os.clock() end
        log("persist: restored " .. q.n .. " saved items into " .. q.map)
      end
    end)
  end)
end
function PS.clearInstance(ox)
  local I = _G.CoopItems
  for _, a in ipairs(FindAllOf("ItemParent_C") or {}) do
    if alive(a) and inBox(a:K2_GetActorLocation(), ox) then
      if I then local id = I.idOf[a:GetFullName()]; if id then I.byId[id] = nil; I.idOf[a:GetFullName()] = nil end end
      a:K2_DestroyActor()
    end
  end
end
N.on("instclear", function(m) if not N.isHost() then PS.clearInstance(tonumber(m[4])) end end)

function PS.dedupe()
  local I = _G.CoopItems
  local seen, n = {}, 0
  for _, a in ipairs(FindAllOf("ItemParent_C") or {}) do
    if alive(a) and not (I and I.attached and I.attached(a)) then
      local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation()
      local key = a:GetClass():GetFName():ToString() .. string.format("|%.0f|%.0f|%.0f|%.0f", l.X * 2, l.Y * 2, l.Z * 2, r.Yaw)
      if seen[key] then
        if I then local id = I.idOf[a:GetFullName()]; if type(id) == "number" then I.byId[id] = nil; I.idOf[a:GetFullName()] = nil; N.broadcast("rm|" .. id) end end
        a:K2_DestroyActor(); n = n + 1
      else
        seen[key] = true
      end
    end
  end
  log("persist: removed " .. n .. " duplicated items after a copy loaded")
end

function PS.saveInstance(map)
  if not N.isHost() then return end
  local e = _G.CoopStream and CoopStream.inst[map]; if not e then return end

  if e.restored ~= true then log("persist: skip saving " .. map .. " (not restored yet)"); return end
  local slot = slotOf(map)
  local obj = load(slot)
  if not obj then
    local cls = StaticFindObject("/Game/Saving/SaveLevelObject.SaveLevelObject_C") or LoadAsset("/Game/Saving/SaveLevelObject.SaveLevelObject_C")
    obj = GS():CreateSaveGameObject(cls)
  end
  if not (obj and obj:IsValid()) then return end
  local rows = {}
  for _, a in ipairs(FindAllOf("ItemParent_C") or {}) do
    local al = alive(a) and a:K2_GetActorLocation()
    if al and inBox(al, e.ox) then
      local id = PS.classToId(a:GetClass())
      if id then
        local t = a:GetTransform()

        local o = PS.origin[a:GetFullName()]
        if al.Z < e.oz - 5000 and o then t = o end
        local parts = {}
        pcall(function() a.AttachedParts:ForEach(function(j, c) local pid = PS.classToId(c:get()); if pid then parts[#parts + 1] = pid end end) end)
        local phys = false; pcall(function() phys = a.RootMesh:IsSimulatingPhysics(FName("None")) end)
        if PS.physLater[a:GetFullName()] then phys = true end

        local feet = _G.CoopWear and CoopWear.saveXf(a)
        if feet then t = {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = feet, Scale3D = {X = 1, Y = 1, Z = 1}}; phys = true end
        local row = {[F.id] = id,
          [F.tr] = {Rotation = {X = t.Rotation.X, Y = t.Rotation.Y, Z = t.Rotation.Z, W = t.Rotation.W},
                    Translation = {X = t.Translation.X - e.ox, Y = t.Translation.Y - e.oy, Z = t.Translation.Z - e.oz},
                    Scale3D = {X = t.Scale3D.X, Y = t.Scale3D.Y, Z = t.Scale3D.Z}},
          [F.phys] = phys, [F.museum] = false, [F.box] = -1}
        pcall(function()
          row[F.sell] = a.SellingPrice; row[F.sale] = a.IsForSale; row[F.metal] = a.MetalsRestored; row[F.wood] = a.WoodRestored
          row[F.tog] = a.Toggled; row[F.dur] = a.Durability; row[F.beyond] = a.BeyondRepair; row[F.notag] = a.PriceTagDisabled
        end)
        rows[#rows + 1] = {row = row, parts = parts}
      end
    end
  end
  PS.backup(slot)
  local ok, err = pcall(function()

    local had = 0; pcall(function() had = obj.Items:GetArrayNum() end)
    if #rows == 0 and had > 0 then error("refusing to overwrite " .. had .. " saved items with 0") end
    obj.Items:Empty()
    for _, r in ipairs(rows) do
      local idx = obj.Items:GetArrayNum() + 1
      obj.Items[idx] = r.row
      if #r.parts > 0 then
        local arr = obj.Items[idx][F.parts]
        for _, pid in ipairs(r.parts) do arr[arr:GetArrayNum() + 1] = pid end
      end
    end

    if _G.CoopAuction then pcall(CoopAuction.writeSave, obj, e.ox) end
    GS():SaveGameToSlot(obj, slot, 0)
  end)
  log("persist: saved " .. #rows .. " items of " .. map .. " -> " .. slot .. " ok=" .. tostring(ok) .. " " .. tostring(err or ""))
end
function PS.saveAllInstances()
  if not (_G.CoopStream and N.isHost()) then return end
  for map in pairs(CoopStream.inst) do pcall(PS.saveInstance, map) end
end

-- 메인 세이브에 섞여 들어간 먼 아이템 정리
function PS.cleanMainSave()
  if not N.isHost() then return end
  local g = gi(); if not g then return end
  local lvl = CoopStream and CoopStream.level() or ""
  if lvl == "" or not next(CoopStream.inst or {}) then return end
  local slot = slotOf(lvl)
  local obj = load(slot); if not obj then return end
  local keep, dropped = {}, 0
  obj.Items:ForEach(function(i, it)
    local d = it:get()
    if d[F.tr].Translation.X > PS.far then dropped = dropped + 1 else keep[#keep + 1] = i end
  end)
  local moved = false
  pcall(function()
    local pt = obj.Player[F.ptr]
    if pt.Translation.X > PS.far then
      local l = CoopStream.spawnOf(nil)
      if l then pt.Translation.X = l.X + 200; pt.Translation.Y = l.Y; pt.Translation.Z = l.Z + 120; moved = true end
    end
  end)
  if dropped == 0 and not moved then return end
  PS.backup(slot)

  local ok, err = pcall(function()
    if dropped > 0 then
      local rows = {}
      obj.Items:ForEach(function(i, it)
        local d = it:get()
        if d[F.tr].Translation.X <= PS.far then
          local t = d[F.tr]
          local row = {}
          for k, f in pairs(F) do
            if k ~= "parts" and k ~= "ptr" and k ~= "tr" then row[f] = d[f] end
          end
          row[F.tr] = {Rotation = {X = t.Rotation.X, Y = t.Rotation.Y, Z = t.Rotation.Z, W = t.Rotation.W},
            Translation = {X = t.Translation.X, Y = t.Translation.Y, Z = t.Translation.Z}, Scale3D = {X = t.Scale3D.X, Y = t.Scale3D.Y, Z = t.Scale3D.Z}}
          local parts = {}
          pcall(function() d[F.parts]:ForEach(function(j, v) parts[#parts + 1] = v:get() end) end)
          rows[#rows + 1] = {row = row, parts = parts}
        end
      end)
      obj.Items:Empty()
      for _, r in ipairs(rows) do
        local idx = obj.Items:GetArrayNum() + 1
        obj.Items[idx] = r.row
        local arr = obj.Items[idx][F.parts]
        for _, pid in ipairs(r.parts) do arr[arr:GetArrayNum() + 1] = pid end
      end
    end
    GS():SaveGameToSlot(obj, slot, 0)
  end)
  log(string.format("persist: cleaned %s: dropped %d far items, player moved=%s ok=%s %s", slot, dropped, tostring(moved), tostring(ok), tostring(err or "")))
end

if not PS.loop then
  PS.loop = LoopInGameThreadWithDelay(1000, function()
    pcall(function()
      if not N.isHost() then return end
      if not PS.hooked then
        PS.hooked = pcall(RegisterHook, "/Game/Saving/OstaGameInstance.OstaGameInstance_C:Save", function()

          local now = os.time()
          PS.jobs = PS.jobs or {}
          table.insert(PS.jobs, {t = now + 2, inst = true})
          table.insert(PS.jobs, {t = now + 6}); table.insert(PS.jobs, {t = now + 15})
        end)
        if PS.hooked then log("persist: save hook on") end
      end
      if PS.physAt and os.clock() > PS.physAt then
        PS.physAt = nil
        local k = 0
        for key, a in pairs(PS.physLater) do
          if alive(a) then pcall(function() a.RootMesh:SetSimulatePhysics(true) end); k = k + 1 end
        end
        PS.physLater = {}
        log("persist: physics on for " .. k .. " restored items")
      end

      if PS.jobs and #PS.jobs > 0 then
        local now, rest = os.time(), {}
        for _, j in ipairs(PS.jobs) do
          if now >= j.t then
            if j.inst then pcall(PS.saveAllInstances) end
            local ok, err = pcall(PS.cleanMainSave); if not ok then log("persist: clean failed " .. tostring(err)) end
          else rest[#rest + 1] = j end
        end
        PS.jobs = rest
      end

      local SMod = _G.CoopStream; if not SMod then return end

      local settled = true
      for _, e3 in pairs(SMod.inst) do if e3.restored ~= true then settled = false end end
      if SMod.reRestore and settled and not SMod.trip and not PS.spawnQ then
        local m2 = table.remove(SMod.reRestore, 1)
        local e2 = m2 and SMod.inst[m2]
        if e2 and e2.restored == true then
          e2.restored = os.clock() + 1.0
          log("persist: copy " .. m2 .. " - restoring its items again after another copy loaded")
        end
        if #SMod.reRestore == 0 then SMod.reRestore = nil end
      end
      for map, e in pairs(SMod.inst) do
        if SMod.ready(map) and not e.restored then
          e.restored = os.clock() + 2.0

        elseif type(e.restored) == "number" and os.clock() > e.restored then

          e.restored = "loading"; e.lastSave = os.clock()
          pcall(PS.restoreInstance, map)
          if e.restored == "loading" and not (PS.spawnQ and PS.spawnQ.map == map) then e.restored = true end
        elseif e.restored == true and os.clock() - (e.lastSave or 0) > 30 then
          e.lastSave = os.clock(); pcall(PS.saveInstance, map)
        end
      end
    end)
  end)
end
log("coop_persist on")
return PS

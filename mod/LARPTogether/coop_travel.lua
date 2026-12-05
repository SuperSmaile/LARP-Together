-- 이동. 호스트는 servertravel, 게스트는 호스트한테 부탁만
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local T = _G.CoopTravel or {}
_G.CoopTravel = T
T.allowClient = (T.allowClient == nil) and true or T.allowClient

function T.setHost(addr)
  T.hostAddr = addr
  local f = io.open(MODDIR .. "last_host.txt", "w"); if f then f:write(addr); f:close() end
end
if not T.hostAddr then
  local f = io.open(MODDIR .. "last_host.txt", "r")
  if f then T.hostAddr = (f:read("*l") or ""):match("^%s*(.-)%s*$"); f:close() end
  if not T.hostAddr or T.hostAddr == "" then T.hostAddr = "127.0.0.1" end
end

local function isNetGame()
  local p = pc(); if not p then return false end
  local ok, standalone = pcall(function() return KSL():IsStandalone(p) end)
  return ok and not standalone
end

local function hostTravelAll(level)
  for _, p in ipairs(Controllers()) do
    if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, "travel|" .. level) end
  end
end

if not T.hooked then
  T.hooked = true
  local ok, err = pcall(RegisterHook, "/Script/Engine.GameplayStatics:OpenLevel", function(ctx, world, levelName, absolute, options)
    local okL, lvl = pcall(function() return levelName:get():ToString() end)
    local okO, opt = pcall(function() return options:get():ToString() end)
    lvl, opt = okL and lvl or "?", okO and opt or ""
    T.lastOpenAt = os.clock(); log("travel: OpenLevel " .. lvl .. " options='" .. opt .. "'")
    if T.bypass then T.bypass = nil; return end
    if not isNetGame() and not T.forceHost then return end

    local gi = FindFirstOf("OstaGameInstance_C")
    local okT, trav = pcall(function() return gi.Traveling end)
    local okC, cur = pcall(function() return GS():GetCurrentLevelName(pc(), true):ToString() end)
    local here = _G.CoopStream and CoopStream.myLocation and CoopStream.myLocation() or "base"
    local reload = okT and trav == false and okC and cur == lvl and here == "base" and lvl ~= T.hostAddr and not T.reqRole
    if reload and N.isHost() then
      local okW = pcall(function() world:set(nil) end)
      if okW then
        log("travel: host loads the last save - reloading " .. lvl .. " for everyone")
        if _G.CoopStream then CoopStream.inst = {} end
        ExecuteInGameThreadWithDelay(100, function()
          local p = pc(); if not p then return end
          _G.CoopArrivalUntil = os.time() + 25; _G.CoopServerTravelAt = os.time()
          T.reloading = os.time()
          N.presaveGuests("reload")
          KSL():ExecuteConsoleCommand(p, "servertravel " .. lvl, p)
        end)
        return
      end
    elseif reload then
      pcall(function() world:set(nil) end)
      log("travel: guest tried to load a save - only the host can")
      if _G.CoopMenu then CoopMenu.msg = "Only the host can load the save / Загрузить сохранение может только хост" end
      if _G.CoopStream then CoopStream.cleanupScreen() end
      return
    end
    if N.isHost() then

      if not T.reqRole and _G.CoopStream and _G.CoopCars then
        local me = pc().Pawn
        local car = CoopCars.lastUsedActor or T.carByRole(CoopCars.lastUsed or "main")
        local list, total = T.travellers(me, car)
        log("travel: " .. #list .. " of " .. total .. " players go (car " .. tostring(car and car:IsValid() and car:GetFName():ToString()) .. ")")
        if #list < total and pcall(function() world:set(nil) end) then
          CoopStream.splitTrip(lvl, CoopCars.lastUsed or "main", list)
          return
        end
      end

      local byGuest = T.reqRole ~= nil
      if T.reqRole then T.reqRole = nil
      elseif _G.CoopCars then CoopCars.moved(CoopCars.lastUsed or "main", lvl) end

      if not byGuest then pcall(T.collectCarItems, (_G.CoopCars and CoopCars.lastUsed) or "main") end

      if _G.CoopPersist then pcall(CoopPersist.saveAllInstances) end
      if T.useServerTravel ~= false then
        local okW = pcall(function() world:set(nil) end)
        if okW then
          local target = lvl
          ExecuteInGameThreadWithDelay(100, function()
            local p = pc(); if p then
              log("travel: servertravel " .. target)
              _G.CoopArrivalUntil = os.time() + 25
              _G.CoopServerTravelAt = os.time()
              N.presaveGuests()
              T.leaveLevel()
              KSL():ExecuteConsoleCommand(p, "servertravel " .. target, p)
            end
          end)
          return
        end
        log("travel: could not cancel OpenLevel, fallback to rejoin")
      end
      hostTravelAll(lvl)
      if not opt:find("listen") then
        local new = (opt == "") and "listen" or (opt .. "?listen")
        local okS, e = pcall(function() options:set(new) end)
        log("travel: host options -> '" .. new .. "' set=" .. tostring(okS) .. " " .. tostring(e or ""))
      end
    else

      if lvl ~= T.hostAddr then
        if _G.CoopItems then CoopItems.suppressCrmUntil = os.clock() + 8 end
        local gi = FindFirstOf("OstaGameInstance_C")
        if gi then pcall(function() gi.Traveling = false; gi.TravelingItems:Empty() end) end
        local role = (_G.CoopCars and CoopCars.lastUsed) or "main"

        N.send("travelreq|" .. lvl .. "|" .. role)

        local okW = pcall(function() world:set(nil) end)
        if not okW then
          local okS = pcall(function() levelName:set(FName(T.hostAddr)) end)
          log("travel: client trip -> rejoin fallback " .. tostring(okS))
        else
          log("travel: client trip cancelled, asked host to go to " .. lvl)
        end
      end
    end
  end)
  log("travel: hook " .. tostring(ok) .. " " .. tostring(err or ""))
end

N.on("travel", function(m)
  if N.isHost() then return end
  T.followLevel = m[4]; T.rejoinAt = os.clock() + 4; T.rejoinTries = 0
  log("travel: host travels to " .. m[4] .. ", will rejoin")
end)

N.on("traveldeny", function(m)
  log("travel: " .. tostring(m[4]))
  if _G.CoopMenu then CoopMenu.msg = m[4] end
  if _G.CoopStream then CoopStream.cleanupScreen() end
end)

function T.travellers(driverPawn, car)
  local list, total = {driverPawn}, 0
  local cl = car and (CoopCars and CoopCars.alive or alive)(car) and car:K2_GetActorLocation()
  local R = (_G.CoopStream and CoopStream.passengerRadius) or 450
  for _, p in ipairs(Controllers()) do
    if p:IsValid() and p.Pawn and p.Pawn:IsValid() then
      total = total + 1
      local pw = p.Pawn
      if pw:GetFullName() ~= driverPawn:GetFullName() and cl then
        local l = pw:K2_GetActorLocation()

        local seated = _G.CoopSeat and CoopSeat.inCar(pw, car)
        if seated or (l.X - cl.X) ^ 2 + (l.Y - cl.Y) ^ 2 < R * R then list[#list + 1] = pw end
      end
    end
  end
  return list, total
end

function T.hostNearCar(role)
  local car = T.carByRole and T.carByRole(role)
  local me = pc() and pc().Pawn
  if not (car and (CoopCars and CoopCars.alive or alive)(car) and me and me:IsValid()) then return false end
  local a, b = car:K2_GetActorLocation(), me:K2_GetActorLocation()
  return (a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2 < 5000 ^ 2
end

N.on("travelreq", function(m, from)
  if not N.isHost() then return end

  local sig = tostring(m[4]) .. "|" .. tostring(m[5])
  if T.lastReq == sig and T.lastReqAt and os.clock() - T.lastReqAt < 3 then log("travel: duplicate request ignored"); return end
  T.lastReq, T.lastReqAt = sig, os.clock()
  local role = m[5] or "main"
  if role == "main" and _G.CoopCars and not CoopCars.allowMain and T.hostNearCar("main") then
    N.sendTo(from, "traveldeny|Host has not allowed you to drive this car"); log("travel: denied (main car)"); return
  end
  log("travel: client asks to go to " .. m[4] .. (T.allowClient and " -> going" or " -> denied"))
  if not T.allowClient then return end
  local gi = FindFirstOf("OstaGameInstance_C"); if gi then gi.Traveling = true end

  if _G.CoopStream and from.Pawn and from.Pawn:IsValid() then
    local list, total = T.travellers(from.Pawn, T.carByRole(role))
    if #list < total then CoopStream.splitTrip(m[4], role, list); return end
  end
  T.collectCarItems(role)
  if _G.CoopCars then CoopCars.moved(role, m[4]) end
  T.reqRole = role
  GS():OpenLevel(pc(), FName(m[4]), true, "")
end)

T.carBox = T.carBox or {x = 230, y = 100, z0 = 15, z1 = 180}

local function boxOf(car)
  local ok, p = pcall(function() return (car:GetClass():GetFullName():gsub("^%S+%s+", "")) end)
  local CA = _G.CoopAssets
  if ok and CA and CA.carBox and CA.carBox[p] then return CA.carBox[p] end
  if ok then
    local okv, v = pcall(function() return ModRef:GetSharedVariable("carbox:" .. p) end)
    if okv and type(v) == "string" then
      local x0, x1, y, z0, z1 = v:match("^([-%d.]+),([-%d.]+),([-%d.]+),([-%d.]+),([-%d.]+)$")
      if x0 then return {x0 = tonumber(x0), x1 = tonumber(x1), y = tonumber(y), z0 = tonumber(z0), z1 = tonumber(z1)} end
    end
  end
  local d = T.carBox
  return {x0 = -d.x, x1 = d.x, y = d.y, z0 = d.z0, z1 = d.z1}
end
T.boxOf = boxOf

local function carOf()
  local sp = FindFirstOf("PlayerCarSpawn_C")
  local ref = (sp and sp:IsValid()) and sp:K2_GetActorLocation() or (pc() and pc().Pawn and pc().Pawn:K2_GetActorLocation())
  local best, bd
  for _, c in ipairs(FindAllOf("PlayerCarParent_C") or {}) do
    local lc = (CoopCars and CoopCars.alive or alive)(c) and c:K2_GetActorLocation()

    if lc and (math.abs(lc.X) + math.abs(lc.Y)) > 100 and not (_G.CoopCars and CoopCars.isSecond(c)) then
      local l = lc
      local d = ref and ((l.X - ref.X) ^ 2 + (l.Y - ref.Y) ^ 2) or 0
      if not bd or d < bd then best, bd = c, d end
    end
  end
  return best
end
T.carOf = carOf
local function carByRole(role)
  local a = _G.CoopCars and CoopCars.actors and CoopCars.actors[role or "main"]
  if a and CoopCars.alive(a) then return a end
  if role == "second" then return nil end
  return carOf()
end
T.carByRole = carByRole
-- 트렁크 물건은 직접 옮김 (게임 쪽 처리가 가끔 놓침)
function T.collectCarItems(role)
  T.carry = nil; T.carryRole = role or "main"
  local car = carByRole(T.carryRole); local I = _G.CoopItems
  if not (car and I) then return end
  local cl, cr = car:K2_GetActorLocation(), car:K2_GetActorRotation()
  local yw = math.rad(cr.Yaw); local c, s = math.cos(yw), math.sin(yw)
  local box = boxOf(car)
  local list = {}
  local held = I.heldByGuests and I.heldByGuests() or {}
  for id, a in pairs(I.byId) do
    if alive(a) and not held[id] then
      local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation()
      local dx, dy, dz = l.X - cl.X, l.Y - cl.Y, l.Z - cl.Z
      local lx, ly = dx * c + dy * s, -dx * s + dy * c
      local par = a:GetAttachParentActor()
      local onCar = par:IsValid() and par:GetFullName() == car:GetFullName()
      if onCar or (lx > box.x0 and lx < box.x1 and math.abs(ly) < box.y and dz > box.z0 and dz < box.z1) then
        list[#list + 1] = {cls = (a:GetClass():GetFullName():gsub("^%S+%s+", "")), lx = lx, ly = ly, lz = dz,
          p = r.Pitch, yw = r.Yaw - cr.Yaw, r = r.Roll, parts = I.partsOf(a), cond = I.condOf(a)}
        a:K2_DestroyActor()
      end
    end
  end
  T.carry = list; T.carryWorld = worldKey(pc():GetWorld()); T.carryTries = 0
  log("travel: carrying " .. #list .. " items in the car")
end
function T.unloadCarItems()
  local list = T.carry; if not list or #list == 0 then return true end
  local car = carByRole(T.carryRole); local I = _G.CoopItems
  if not (car and I) then return false end
  local cl, cr = car:K2_GetActorLocation(), car:K2_GetActorRotation()
  local yw = math.rad(cr.Yaw); local c, s = math.cos(yw), math.sin(yw)
  local world = pc():GetWorld()
  for _, e in ipairs(list) do
    local cls = StaticFindObject(e.cls); if not (cls and cls:IsValid()) then cls = (LoadAny or LoadAsset)(e.cls) end
    if cls and cls:IsValid() then
      local x, y, z = cl.X + e.lx * c - e.ly * s, cl.Y + e.lx * s + e.ly * c, cl.Z + e.lz + 5
      local xf = {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = {X = x, Y = y, Z = z}, Scale3D = {X = 1, Y = 1, Z = 1}}
      local a = GS():BeginDeferredActorSpawnFromClass(world, cls, xf, 1, nil, 0)
      I.setCondFields(a, e.cond)
      GS():FinishSpawningActor(a, xf, 0)
      a:K2_SetActorLocationAndRotation({X = x, Y = y, Z = z}, {Pitch = e.p, Yaw = e.yw + cr.Yaw, Roll = e.r}, false, {}, true)
      if e.parts ~= "" then I.applyParts(a, e.parts) end
      I.applyCond(a, e.cond)
    end
  end
  log("travel: unloaded " .. #list .. " items into the car")
  T.carry = nil
  return true
end

function T.leaveLevel()
  local I = _G.CoopItems
  local dropped = 0
  if I and I.heldByGuests then
    for id in pairs(I.heldByGuests()) do
      local a = I.byId[id]
      if alive(a) then pcall(function() a:K2_DestroyActor() end); dropped = dropped + 1 end
      I.byId[id] = nil
    end
  end
  local gi = FindFirstOf("OstaGameInstance_C")
  if not (gi and gi:IsValid()) then return end

  local okC, cur = pcall(function() return GS():GetCurrentLevelName(pc(), true):ToString() end)
  local okL, was = pcall(function() return gi.CurrentLevel:ToString() end)
  if okC and cur ~= "" and okL and was ~= cur then pcall(function() gi.CurrentLevel = cur end) end
  local ok, err = pcall(function() gi:Save() end)
  if okC and okL and was ~= cur then pcall(function() gi.CurrentLevel = was end) end
  log("travel: saved " .. tostring(cur) .. " before leaving ok=" .. tostring(ok) .. " " .. tostring(err or "") ..
    (dropped > 0 and (", " .. dropped .. " item(s) leave with guests") or ""))
end

function T.rememberHeld(kind)
  T.heldCarry = nil
  if N.isHost() or kind == "reload" then return end
  local p = pc(); local pawn = p and p.Pawn
  if not (pawn and pawn:IsValid()) then return end
  local a, how
  local okE, e = pcall(function() return pawn.EquippedItem end)
  if okE and e and e:IsValid() and alive(e) then a, how = e, "equipped" end
  if not a then
    local okH, h = pcall(function() return pawn.ItemInHand end)

    if okH and h and h:IsValid() and alive(h) then
      local okQ, can = pcall(function() return h.CanBeEquipped end)
      if okQ and can then a, how = h, "hand" end
    end
  end
  if not a then return end
  local I = _G.CoopItems
  T.heldCarry = {cls = (a:GetClass():GetFullName():gsub("^%S+%s+", "")), cond = I and I.condOf(a) or "",
    parts = I and I.partsOf(a) or "", world = worldKey(p:GetWorld()), t = os.clock()}
  log("travel: taking " .. a:GetClass():GetFName():ToString() .. " (" .. how .. ") along")
end
function T.restoreHeld()
  local c = T.heldCarry; local I = _G.CoopItems
  if not (c and I) then return end
  if os.clock() - c.t > 120 then T.heldCarry = nil; return end
  local p = pc(); local pawn = p and p.Pawn
  if not (pawn and pawn:IsValid()) or worldKey(p:GetWorld()) == c.world then return end
  if not I.synced then return end
  T.heldCarry = nil
  local l = pawn:K2_GetActorLocation()
  local a = I.spawnItem(c.cls, l.X, l.Y, l.Z + 40, 0, 0, 0, c.cond)
  if not alive(a) then log("travel: could not bring back " .. c.cls); return end
  if c.parts ~= "" then I.applyParts(a, c.parts) end
  I.applyCond(a, c.cond)
  local ok, err = pcall(function() pawn:SetItemEquipped(a) end)
  log("travel: brought " .. a:GetClass():GetFName():ToString() .. " along, equipped=" .. tostring(ok) .. " " .. tostring(err or ""))
end

if not T.loop then
  T.loop = LoopInGameThreadWithDelay(1000, function()
    if T.heldCarry and not N.isHost() then pcall(T.restoreHeld) end
    pcall(function()

      if T.carry and N.isHost() and not T.carrySplit then
        local wk = worldKey(pc():GetWorld())
        if T.carryWorld == nil then T.carryWorld = wk end
        if wk ~= T.carryWorld then
          T.carryTries = (T.carryTries or 0) + 1
          if T.unloadCarItems() or T.carryTries > 30 then T.carryWorld, T.carryTries = nil, nil end
        end
      end

      if not T.rejoinAt and isNetGame() and not N.isHost() then
        local okA, host = pcall(function() return pc():GetWorld().NetDriver.ServerConnection.URL.Host:ToString() end)
        if okA and host and host ~= "" and host ~= T.hostAddr then T.setHost(host); log("travel: host address " .. host) end
      end
      if not T.rejoinAt or os.clock() < T.rejoinAt then return end
      local p = pc(); if not p then return end
      if isNetGame() and not N.isHost() then

        T.rejoinAt = nil; log("travel: rejoined host on " .. p:GetWorld():GetFullName()); return
      end
      T.rejoinTries = (T.rejoinTries or 0) + 1
      if T.rejoinTries > 20 then T.rejoinAt = nil; log("travel: rejoin gave up"); return end
      log("travel: rejoin attempt " .. T.rejoinTries)

      KSL():ExecuteConsoleCommand(p, "open " .. T.hostAddr, p)
      T.rejoinAt = os.clock() + 6
    end)
  end)
end
log("coop_travel on")
return T

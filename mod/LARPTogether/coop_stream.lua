-- 다른 맵을 같은 월드에 오프셋으로 로드 (따로 이동할 때)
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local SM = _G.CoopStream or {}
_G.CoopStream = SM
SM.inst = SM.inst or {}
SM.hiddenByUs = SM.hiddenByUs or {}
SM.step = 400000
SM.passengerRadius = 250

local function level()
  local p = pc(); if not p then return "" end
  local ok, s = pcall(function() return GS():GetCurrentLevelName(p, true):ToString() end)
  return ok and s or ""
end
SM.level = level

function SM.load(map, ox, oy, oz)
  local e = SM.inst[map]
  if e and e.ls and e.ls:IsValid() then return e end
  local LSD = StaticFindObject("/Script/Engine.Default__LevelStreamingDynamic")
  local out = {}
  local ls = LSD:LoadLevelInstance(pc():GetWorld(), "/Game/Maps/" .. map, {X = ox, Y = oy, Z = oz}, {Pitch = 0, Yaw = 0, Roll = 0}, out, "Coop_" .. map, nil, false)
  SM.inst[map] = {ox = ox, oy = oy, oz = oz, ls = ls}
  log("stream: loading " .. map .. " at " .. ox .. " ok=" .. tostring(out.bOutSuccess))
  return SM.inst[map]
end
function SM.ready(map)
  local e = SM.inst[map]
  if not (e and e.ls and e.ls:IsValid()) then return false end
  local ok, v = pcall(function() return e.ls:IsLevelLoaded() and e.ls:IsLevelVisible() end)
  return ok and v
end

N.on("stream", function(m)
  if N.isHost() then return end
  SM.load(m[4], tonumber(m[5]), tonumber(m[6]), tonumber(m[7]))
  SM.ackWait = SM.ackWait or {}; SM.ackWait[m[4]] = os.clock()

  if m[8] == "1" then
    SM.resync = SM.resync or {}; SM.resync[m[4]] = true
    if _G.CoopItems then CoopItems.synced = false end
  end
end)

SM.cready = SM.cready or {}
N.on("streamok", function(m)
  if not N.isHost() then return end
  SM.cready[m[4]] = true
  log("stream: guest has " .. m[4] .. " loaded")
end)

function SM.sendAll(target)
  for map, e in pairs(SM.inst) do N.sendTo(target, table.concat({"stream", map, e.ox, e.oy, e.oz, 1}, "|")) end
end

function SM.spawnOf(map)
  local e = SM.inst[map]
  local best
  for _, sp in ipairs(FindAllOf("PlayerCarSpawn_C") or {}) do
    if sp:IsValid() then
      local l = sp:K2_GetActorLocation()
      local inInst = e and math.abs(l.X - e.ox) < 150000
      if (e and inInst) or (not e and l.X < SM.step / 2) then best = sp end
    end
  end
  if not best then return nil end
  return best:K2_GetActorLocation(), best:K2_GetActorRotation()
end

SM.spots = {{0, -260}, {0, 260}, {-480, 0}, {480, 0}, {-480, -200}, {-480, 200}, {0, -400}, {0, 400}, {-700, 0}, {700, 0}}
function SM.placePawn(pawn, map, side)
  local l, r = SM.spawnOf(map); if not l then return false end
  local yr = math.rad(r.Yaw)
  local fx, fy = math.cos(yr), math.sin(yr)
  local sx, sy = -math.sin(yr), math.cos(yr)
  local skip = side or 0
  for i, sp in ipairs(SM.spots) do
    if i > skip then
      local at = {X = l.X + fx * sp[1] + sx * sp[2], Y = l.Y + fy * sp[1] + sy * sp[2], Z = l.Z + 120}
      local ok, res = pcall(function() return pawn:K2_TeleportTo(at, {Pitch = 0, Yaw = r.Yaw, Roll = 0}) end)
      if ok and res then
        local nl = pawn:K2_GetActorLocation()
        if math.abs(nl.Z - at.Z) < 300 then return true end
      end
    end
  end
  log("stream: no free spot near the car for a player")
  return false
end

function SM.placeCar(role, map)
  local K = _G.CoopCars; if not K then return end
  local car = (_G.CoopTravel and CoopTravel.carByRole(role))
  local l, r = SM.spawnOf(map); if not (car and l) then return end
  local other = (role == "main") and "second" or "main"
  local lv = level()
  local spots = (role == "second" and (K.loc[other] or lv) == (map or lv)) and K.spotsSecond or K.spotsMain
  local cl, cr = car:K2_GetActorLocation(), car:K2_GetActorRotation()
  local to = K.place(car, l, r, spots); if not to then return end
  K.target[role] = to
  pcall(function() car:SetActorHiddenInGame(false); car:SetActorEnableCollision(true) end)

  if N.isHost() and _G.CoopItems then
    local a0, a1 = math.rad(cr.Yaw), math.rad(r.Yaw)
    local c0, s0, c1, s1 = math.cos(a0), math.sin(a0), math.cos(a1), math.sin(a1)
    local box = (_G.CoopTravel and CoopTravel.carBox) or {x = 230, y = 100, z0 = 15, z1 = 180}
    for _, it in pairs(CoopItems.byId) do
      if alive(it) then
        local il, ir = it:K2_GetActorLocation(), it:K2_GetActorRotation()
        local dx, dy, dz = il.X - cl.X, il.Y - cl.Y, il.Z - cl.Z
        local lx, ly = dx * c0 + dy * s0, -dx * s0 + dy * c0
        if math.abs(lx) < box.x and math.abs(ly) < box.y and dz > box.z0 and dz < box.z1 then
          it:K2_SetActorLocationAndRotation({X = to.X + lx * c1 - ly * s1, Y = to.Y + lx * s1 + ly * c1, Z = to.Z + dz},
            {Pitch = ir.Pitch, Yaw = ir.Yaw + (r.Yaw - cr.Yaw), Roll = ir.Roll}, false, {}, true)
        end
      end
    end
  end
end
N.on("carto", function(m)
  if N.isHost() then return end
  local K = _G.CoopCars; if K then K.loc[m[4]] = m[5] end
  SM.pendingCar = {role = m[4], map = m[5], t = os.clock()}
end)

function SM.cleanupScreen()
  local p = pc(); if not p then return end
  for _, w in ipairs(FindAllOf("UserWidget") or {}) do
    if w:IsValid() and w:IsInViewport() then
      local c = w:GetClass():GetFName():ToString()
      if c:find("BlackScreen") or c:find("BlackFade") or c:find("TravelMenu") or c:find("ConfirmLeaving") then
        pcall(function() w:RemoveFromParent() end)
      end
    end
  end
  local WBL = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
  pcall(function() GS():SetGamePaused(p, false) end)
  pcall(function() p.bShowMouseCursor = false; WBL:SetInputMode_GameOnly(p, false) end)
  pcall(function() p:ResetIgnoreInputFlags() end)

  pcall(function() p.UIOpen = false end)
end
N.on("arrived", function() SM.cleanupScreen() end)

-- 한 명만 떠날 때
function SM.splitTrip(map, role, travelers)
  local base = level()

  if map ~= base and not SM.inst[map] then

    if _G.CoopPersist and next(SM.inst) then
      pcall(CoopPersist.saveAllInstances)
      SM.reRestore = {}
      for m2 in pairs(SM.inst) do SM.reRestore[#SM.reRestore + 1] = m2 end
    end
    local g = FindFirstOf("OstaGameInstance_C")
    if g then local okS = pcall(function() g:Save() end); log("stream: saved before loading " .. map .. " ok=" .. tostring(okS)) end
  end

  SM.stay = {}
  local trav = {}
  for _, t in ipairs(travelers) do trav[t:GetFullName()] = true end
  for _, pw in ipairs(FindAllOf("OstaPlayerCharacter_C") or {}) do
    if alive(pw) and not trav[pw:GetFullName()] then
      SM.stay[#SM.stay + 1] = {pawn = pw, l = pw:K2_GetActorLocation(), r = pw:K2_GetActorRotation()}
    end
  end
  if _G.CoopTravel then CoopTravel.collectCarItems(role); CoopTravel.carrySplit = true end

  SM.openCrates = {}
  local I = _G.CoopItems
  local cc = StaticFindObject("/Game/Items/CrateParent.CrateParent_C")
  if map ~= base and not SM.inst[map] and I and I.lidOpen and cc and cc:IsValid() then
    for _, c in ipairs(FindAllOf("CrateParent_C") or {}) do
      if alive(c) and I.lidOpen(c) then local l = c:K2_GetActorLocation(); SM.openCrates[#SM.openCrates + 1] = {X = l.X, Y = l.Y, Z = l.Z} end
    end
  end
  if map ~= base then
    local e = SM.inst[map]
    if not e then
      local k = 1; for _ in pairs(SM.inst) do k = k + 1 end
      e = SM.load(map, SM.step * k, 0, 0)
    end

    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then
        N.sendTo(p, table.concat({"stream", map, e.ox, e.oy, e.oz}, "|"))
      end
    end
  end
  local instMap = map; if map == base then instMap = nil end
  SM.trip = {map = instMap, mapName = map, role = role, travelers = travelers, t = os.clock()}
  log("stream: split trip to " .. map .. " with " .. #travelers .. " traveller(s), car " .. tostring(role))
end

SM.hideClasses = {"DirectionalLight", "SkyLight", "SkyAtmosphere", "VolumetricCloud", "ExponentialHeightFog",
  "PostProcessVolume", "LandscapeProxy", "InstancedFoliageActor", "SphereReflectionCapture", "BoxReflectionCapture",
  "PointLight", "SpotLight", "RectLight", "StaticMeshActor", "DecalActor"}
function SM.myLocation()
  local p = pc(); local pw = p and p.Pawn; if not (pw and pw:IsValid()) then return nil end
  local l = pw:K2_GetActorLocation()
  for map, e in pairs(SM.inst) do if math.abs(l.X - e.ox) < 150000 then return map end end
  return "base"
end
-- 지금 있는 맵만 그리기. 하늘/조명 두 번 계산되던 거
function SM.applyVisibility(where)
  local levelOf = {}
  for map, e in pairs(SM.inst) do
    local ok, lv = pcall(function() return e.ls:GetLoadedLevel() end)
    if ok and lv and lv:IsValid() then levelOf[lv:GetFullName()] = map end
  end
  local hidden, shown = 0, 0
  for _, cn in ipairs(SM.hideClasses) do
    for _, a in ipairs(FindAllOf(cn) or {}) do
      if a:IsValid() then
        local ok, lv = pcall(function() return a:GetLevel():GetFullName() end)
        local loc = ok and (levelOf[lv] or (lv:find("Coop_") and "?" or "base")) or "base"
        local hide = loc ~= where
        local key = a:GetFullName()
        local isLight = cn:find("Light") or cn:find("Sky") or cn:find("Fog") or cn:find("Cloud") or cn:find("PostProcess")
        if hide and not SM.hiddenByUs[key] then

          local already = false; pcall(function() already = a.bHidden end)
          if not already then
            SM.hiddenByUs[key] = true
            pcall(function() a:SetActorHiddenInGame(true) end)
            if isLight then pcall(function() a.RootComponent:SetVisibility(false, true) end) end
            hidden = hidden + 1
          end
        elseif not hide and SM.hiddenByUs[key] then
          SM.hiddenByUs[key] = nil
          pcall(function() a:SetActorHiddenInGame(false) end)
          if isLight then pcall(function() a.RootComponent:SetVisibility(true, true) end) end
          shown = shown + 1
        end
      end
    end
  end
  log("stream: drawing only " .. where .. " (hidden " .. hidden .. ", shown " .. shown .. ")")
end

if not SM.loop then
  SM.loop = LoopInGameThreadWithDelay(250, function()
    SM.body = SM.body or function()
      local p = pc(); if not p then return end
      local wk = worldKey(p:GetWorld())
      if SM.world ~= wk then SM.world = wk; SM.inst = {}; SM.trip = nil; SM.pendingCar = nil; SM.worldAt = os.clock(); _G.CoopServerTravelAt = nil; SM.hiddenByUs = {}; SM.visSig = nil; SM.cready = {}; SM.ackWait = {}; SM.guestKey = nil; SM.resync = {} end

      if not N.isHost() and SM.ackWait then
        for map, t0 in pairs(SM.ackWait) do
          if SM.ready(map) then
            SM.ackWait[map] = nil; N.send("streamok|" .. map)
            if SM.resync and SM.resync[map] then
              SM.resync[map] = nil
              if not next(SM.resync) then N.send("isnap"); log("stream: " .. map .. " loaded late - asked host for items again") end
            end
          elseif os.clock() - t0 > 60 then
            SM.ackWait[map] = nil
            if SM.resync and SM.resync[map] then SM.resync[map] = nil; if not next(SM.resync) then N.send("isnap") end end
          end
        end
      end

      if N.isHost() then
        local gk
        for _, c in ipairs(Controllers()) do
          local live = true
          pcall(function() local nc = c.NetConnection; live = nc ~= nil and nc:IsValid() end)
          if live and c:IsValid() and not c:IsLocalController() and c.Pawn and c.Pawn:IsValid() then
            gk = c:GetFullName()
            if gk ~= SM.guestKey then
              SM.guestKey = gk; SM.cready = {}
              local n = 0; for _ in pairs(SM.inst) do n = n + 1 end
              if n > 0 then SM.sendAll(c); log("stream: new guest - sent " .. n .. " loaded copies") end
            end
          end
        end
      end
      local tr = SM.trip

      if tr and N.isHost() and SM.stay then
        for _, st in ipairs(SM.stay) do
          if alive(st.pawn) then
            local l = st.pawn:K2_GetActorLocation()
            if (l.X - st.l.X) ^ 2 + (l.Y - st.l.Y) ^ 2 + (l.Z - st.l.Z) ^ 2 > 300 ^ 2 then
              st.pawn:K2_TeleportTo(st.l, st.r); st.moved = (st.moved or 0) + 1
            end
          end
        end
      end

      local guestReady = true
      if tr and N.isHost() and tr.map and not SM.cready[tr.map] and os.clock() - tr.t < 30 then
        for _, pw in ipairs(tr.travelers) do
          if alive(pw) and not pw:IsLocallyControlled() then guestReady = false end
        end
      end
      if tr and N.isHost() and guestReady and (not tr.map or SM.ready(tr.map)) then
        if not tr.readyAt then tr.readyAt = os.clock() end
        if os.clock() - tr.readyAt > 2.0 then
          local mapKey = tr.map or level()
          local K = _G.CoopCars
          if K then K.loc[tr.role] = (tr.mapName ~= level()) and tr.mapName or nil; K.broadcast(); K.reconcile() end
          if _G.CoopTravel then CoopTravel.unloadCarItems(); CoopTravel.carrySplit = nil end
          if _G.CoopSeat then CoopSeat.standPawns(tr.travelers) end
          for i, pawn in ipairs(tr.travelers) do if alive(pawn) then SM.placePawn(pawn, tr.map, i - 1) end end

          for _, st in ipairs(SM.stay or {}) do
            if alive(st.pawn) then
              local l = st.pawn:K2_GetActorLocation()
              if (l.X - st.l.X) ^ 2 + (l.Y - st.l.Y) ^ 2 + (l.Z - st.l.Z) ^ 2 > 300 ^ 2 then
                st.pawn:K2_TeleportTo(st.l, st.r); log("stream: restored a player who was moved by the load")
              end
            end
          end
          SM.stay = nil
          for _, pawn in ipairs(tr.travelers) do
            if alive(pawn) then
              local ctl = pawn.Controller
              if ctl and ctl:IsValid() then
                if ctl:IsLocalController() then SM.cleanupScreen() else N.sendTo(ctl, "arrived") end
              end
            end
          end
          log("stream: travellers placed on " .. tr.mapName)
          SM.reopenAt = os.clock() + 1.5
          SM.trip = nil
        end
      end

      local traveling = _G.CoopServerTravelAt ~= nil and os.time() - CoopServerTravelAt < 20
      local settling = SM.worldAt and os.clock() - SM.worldAt < 4
      local fresh = SM.worldAt and os.clock() - SM.worldAt < 0.3
      if N.isHost() and not traveling and not fresh and (not SM.lastPawnCheck or os.clock() - SM.lastPawnCheck > 0.25) then
        SM.lastPawnCheck = os.clock()
        SM.placed = SM.placed or {}
        local i = 0
        for _, c in ipairs(Controllers()) do

          local connected = true
          pcall(function() local nc = c.NetConnection; connected = nc ~= nil and nc:IsValid() end)
          if c:IsValid() and not c:IsLocalController() and connected then
            i = i + 1
            local pw = c.Pawn
            local l = pw and pw:IsValid() and pw:K2_GetActorLocation()
            local dead = not (pw and alive(pw)) or (l and math.abs(l.X) + math.abs(l.Y) + math.abs(l.Z) < 1)
            local sl, sr = SM.spawnOf(nil)

            SM.noPawn = SM.noPawn or {}
            local key = c:GetFullName()
            if dead and not pw then SM.noPawn[key] = SM.noPawn[key] or os.clock() else SM.noPawn[key] = nil end
            if dead and not pw and os.clock() - SM.noPawn[key] < 8 then dead = false end
            local me = pc().Pawn

            SM.lastGood = SM.lastGood or {}
            if not dead and l then SM.lastGood[key] = {X = l.X, Y = l.Y, Z = l.Z} end
            SM.respawnAt = SM.respawnAt or {}
            if dead and not settling and me and me:IsValid() and os.clock() - (SM.respawnAt[key] or 0) > 2 then
              SM.respawnAt[key] = os.clock()

              local hl = me:K2_GetActorLocation()
              local cands = {}
              local lg = SM.lastGood[key]
              if lg then
                for _, d in ipairs({{0, 0}, {150, 0}, {-150, 0}, {0, 150}, {0, -150}}) do
                  cands[#cands + 1] = {X = lg.X + d[1], Y = lg.Y + d[2], Z = lg.Z + 60}
                end
              end
              for _, d in ipairs({{150, 0}, {-150, 0}, {0, 150}, {0, -150}, {250, 250}}) do
                cands[#cands + 1] = {X = hl.X + d[1], Y = hl.Y + d[2], Z = hl.Z + 40}
              end
              local got, tried = false, 0
              for _, at in ipairs(cands) do
                tried = tried + 1
                pcall(function()
                  local gm = GS():GetGameMode(pc())
                  gm:RestartPlayerAtTransform(c, {Translation = at, Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Scale3D = {X = 1, Y = 1, Z = 1}})
                end)
                local np = c.Pawn
                if np and np:IsValid() and alive(np) then
                  local nl = np:K2_GetActorLocation()
                  if math.abs(nl.X) + math.abs(nl.Y) + math.abs(nl.Z) > 1 then got = true; SM.placed[np:GetFullName()] = true; break end
                end
              end
              log("stream: client had no pawn - respawn " .. (got and ("ok (try " .. tried .. (lg and tried <= 5 and ", at his last place" or ", near the host") .. ")") or "FAILED"))
            elseif not dead and pw and alive(pw) and _G.CoopArrivalUntil and os.time() < CoopArrivalUntil and not SM.placed[pw:GetFullName()] then
              SM.placed[pw:GetFullName()] = true
              if SM.placePawn(pw, nil, i) then log("stream: placed arriving client at the car") end
            end
          end
        end
      end

      if not SM.menuHooks then SM.menuHooks = {} end
      for _, path in ipairs({"/Game/Menus/TravelMenus/PlayerCarTravelMenu.PlayerCarTravelMenu_C:TravelTo",
                             "/Game/Menus/TravelMenus/HighwayTravelMenu.HighwayTravelMenu_C:TravelTo"}) do
        if not SM.menuHooks[path] then
          local cls = StaticFindObject(path:match("^(.-):"))
          if cls and cls:IsValid() then
            SM.menuHooks[path] = pcall(RegisterHook, path, function(self, lvlName)
              local ok, lvl = pcall(function() return lvlName:get():ToString() end)
              if not ok then return end
              local where = SM.myLocation()
              if where and where ~= "base" and lvl == level() then
                log("stream: travel menu chose the main map " .. lvl .. " from the copy " .. where .. " - travelling ourselves")

                local firedAt = os.clock()
                ExecuteInGameThreadWithDelay(300, function()
                  local T = _G.CoopTravel
                  if T and (T.lastOpenAt or 0) >= firedAt then return end
                  pcall(function() GS():OpenLevel(pc(), FName(lvl), true, "") end)
                end)
              end
            end)
            if SM.menuHooks[path] then log("stream: travel-menu hook on " .. path:match("([%w_]+):")) end
          end
        end
      end

      if not SM.lastVis or os.clock() - SM.lastVis > 1.0 then
        SM.lastVis = os.clock()
        local where = SM.myLocation()
        local nready = 0; for map in pairs(SM.inst) do if SM.ready(map) then nready = nready + 1 end end
        local sig = tostring(where) .. "|" .. nready
        if where and next(SM.inst) and sig ~= SM.visSig then SM.visSig = sig; pcall(SM.applyVisibility, where) end
        if not next(SM.inst) then SM.visSig = nil end
      end

      if SM.reopenAt and os.clock() > SM.reopenAt then
        SM.reopenAt = nil
        local I, k = _G.CoopItems, 0
        for _, c in ipairs(FindAllOf("CrateParent_C") or {}) do
          if alive(c) and I and I.lidOpen and not I.lidOpen(c) then
            local l = c:K2_GetActorLocation()
            for _, o in ipairs(SM.openCrates or {}) do
              if (l.X - o.X) ^ 2 + (l.Y - o.Y) ^ 2 + (l.Z - o.Z) ^ 2 < 60 ^ 2 then pcall(function() c:Open() end); k = k + 1; break end
            end
          end
        end
        if k > 0 then log("stream: reopened " .. k .. " crates closed by the load") end
        SM.openCrates = nil
      end

      for map, e in pairs(SM.inst) do
        if not e.done and SM.ready(map) then
          e.done = true
          if _G.CoopCars then CoopCars.dirty = true; CoopCars.dirtyAt = os.clock() + 1.5 end
        end
      end
    end

    local ok, err = xpcall(SM.body, debug.traceback)
    if not ok and SM.lastErr ~= err then SM.lastErr = err; log("stream loop error: " .. tostring(err)) end
  end)
end

SM.menuClasses = {"PlayerCarTravelMenu_C", "HighwayTravelMenu_C"}
function SM.baseButton(menu, base)
  for _, nm in ipairs({"Airport", "Aspen", "Birch", "Dealership", "Fair", "Highway", "Home", "Market", "Pine", "Stores"}) do
    if base:sub(1, #nm) == nm then
      local ok, b = pcall(function() return menu[nm .. "Button"] end)
      if ok and b and b:IsValid() then return b end
    end
  end
end
if not SM.returnLoop then
  SM.returnLoop = LoopInGameThreadAfterFrames(1, function() pcall(function()
    local now = os.clock()

    if not SM.retAt or now - SM.retAt > 0.25 then
      SM.retAt = now; SM.retMenu, SM.retBtn = nil, nil
      local where = next(SM.inst) and SM.myLocation()
      if where and where ~= "base" then
        for _, cn in ipairs(SM.menuClasses) do
          for _, w in ipairs(FindAllOf(cn) or {}) do
            local okv, vis = pcall(function() return w:IsValid() and w:IsInViewport() end)
            if okv and vis then SM.retMenu = w; SM.retBtn = SM.baseButton(w, level()) end
          end
        end
      end
    end
    local b = SM.retBtn
    if not (b and b:IsValid() and SM.retMenu and SM.retMenu:IsValid()) then SM.retWas = false; return end
    local okp, pressed = pcall(function() return b:IsPressed() end)
    pressed = okp and pressed
    if SM.retWas and not pressed and (not SM.retFired or now - SM.retFired > 3) then

      SM.retFired = now
      local base = level()
      log("stream: travel menu - back to the main map " .. base .. " from a copy")
      pcall(function() SM.retMenu:RemoveFromParent() end)
      SM.cleanupScreen()
      pcall(function() GS():OpenLevel(pc(), FName(base), true, "") end)
    end
    SM.retWas = pressed
  end) end)
end
log("coop_stream on")
return SM

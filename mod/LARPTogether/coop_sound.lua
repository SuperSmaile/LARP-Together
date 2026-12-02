-- 소리 거리감. 맵 반대편 소리 들리던 거 수정
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local SD = _G.CoopSound or {}
_G.CoopSound = SD
SD.near, SD.far = 400, 2500
SD.muted = SD.muted or 0

local actorCls, compCls, pawnCls, itemCls
local function classes()
  if not (actorCls and actorCls:IsValid()) then actorCls = StaticFindObject("/Script/Engine.Actor") end
  if not (compCls and compCls:IsValid()) then compCls = StaticFindObject("/Script/Engine.ActorComponent") end
  if not (pawnCls and pawnCls:IsValid()) then pawnCls = StaticFindObject("/Game/OstaPlayerCharacter.OstaPlayerCharacter_C") end
  if not (itemCls and itemCls:IsValid()) then itemCls = StaticFindObject("/Game/Items/ItemParent.ItemParent_C") end
end

function SD.factor(src, at)
  if not (src and src:IsValid()) then return nil end
  classes()
  local a = src
  if compCls and compCls:IsValid() and src:IsA(compCls) then a = src:GetOwner() end
  if not (a and a:IsValid() and actorCls and a:IsA(actorCls)) then return nil end
  local ours = (pawnCls and pawnCls:IsValid() and a:IsA(pawnCls)) or (itemCls and itemCls:IsValid() and a:IsA(itemCls))
  if not ours then return nil end
  if pawnCls and a:IsA(pawnCls) and a:IsLocallyControlled() then return nil end
  local p = pc(); if not p then return nil end
  local cam = p.PlayerCameraManager:GetCameraLocation()
  local l = at or a:K2_GetActorLocation()
  local d = math.sqrt((l.X - cam.X) ^ 2 + (l.Y - cam.Y) ^ 2 + (l.Z - cam.Z) ^ 2)
  if d <= SD.near then return nil end
  if d >= SD.far then return 0 end
  return 1 - (d - SD.near) / (SD.far - SD.near)
end

local function hook(fn)
  return pcall(RegisterHook, "/Script/Engine.GameplayStatics:" .. fn, function(ctx, worldCtx, sound, vol)
    local ok, f = pcall(function() return SD.factor(worldCtx:get()) end)
    if ok and f then
      pcall(function() vol:set((vol:get() or 1) * f) end)
      if f == 0 then SD.muted = SD.muted + 1 end
    end
  end)
end

local function hookAt(fn)
  return pcall(RegisterHook, "/Script/Engine.GameplayStatics:" .. fn, function(ctx, worldCtx, sound, loc, rot, vol, pitch)
    pcall(function() SD.share(worldCtx:get(), sound:get(), vol:get(), pitch:get()) end)
    local ok, f = pcall(function() local l = loc:get(); return SD.factor(worldCtx:get(), {X = l.X, Y = l.Y, Z = l.Z}) end)
    if ok and f then
      pcall(function() vol:set((vol:get() or 1) * f) end)
      if f == 0 then SD.muted = SD.muted + 1 end
    end
  end)
end
if not SD.hooked then
  SD.hooked = true
  local a, b = hook("PlaySound2D"), hook("SpawnSound2D")
  local c, d = hookAt("PlaySoundAtLocation"), hookAt("SpawnSoundAtLocation")
  log("sound: distance hooks 2D " .. tostring(a) .. "/" .. tostring(b) .. ", at location " .. tostring(c) .. "/" .. tostring(d))
end

local function full(a) return a:GetFullName() end
local function heldByMe(a)
  local p = pc(); local pw = p and p.Pawn
  if not (pw and pw:IsValid()) then return false end
  local k = full(a)
  for _, f in ipairs({"ItemInHand", "EquippedItem"}) do
    local ok, h = pcall(function() return pw[f] end)
    if ok and h and h:IsValid() and full(h) == k then return true end
  end
  return false
end
SD.sent, SD.sentAt = 0, os.clock()
-- 손에 든 물건 소리 (탐지기 삑삑)
function SD.share(src, sound, vol, pitch)
  if SD.replaying or not (src and src:IsValid() and sound and sound:IsValid()) then return end
  classes()
  local a = src
  if compCls and compCls:IsValid() and src:IsA(compCls) then a = src:GetOwner() end
  if not (a and a:IsValid() and itemCls and itemCls:IsValid() and a:IsA(itemCls)) then return end
  if not heldByMe(a) then return end
  local I = _G.CoopItems; local id = I and I.idOf[full(a)]
  if type(id) ~= "number" then return end
  if os.clock() - SD.sentAt > 1 then SD.sent, SD.sentAt = 0, os.clock() end
  if SD.sent >= 20 then return end
  SD.sent = SD.sent + 1
  local path = (sound:GetFullName():gsub("^%S+%s+", ""))
  local msg = string.format("snd|%d|%s|%.2f|%.2f", id, path, tonumber(vol) or 1, tonumber(pitch) or 1)
  if N.isHost() then
    for _, c in ipairs(Controllers()) do
      if c:IsValid() and not c:IsLocalController() and c.Pawn and c.Pawn:IsValid() then N.sendTo(c, msg) end
    end
  else N.send(msg) end
end
SD.sounds = SD.sounds or {}
N.on("snd", function(m, from)
  if N.isHost() and from and not from:IsLocalController() then
    for _, c in ipairs(Controllers()) do
      if c:IsValid() and not c:IsLocalController() and c ~= from and c.Pawn and c.Pawn:IsValid() then N.sendTo(c, table.concat(m, "|", 3)) end
    end
  end
  local I = _G.CoopItems; local a = I and I.byId[tonumber(m[4])]
  if not (a and a:IsValid() and alive(a)) then return end
  local path = m[5]
  local snd = SD.sounds[path]
  if not (snd and snd:IsValid()) then
    snd = StaticFindObject(path)
    if not (snd and snd:IsValid()) then pcall(function() snd = LoadAsset(path:match("^(.-)%.") or path) end); snd = StaticFindObject(path) end
    SD.sounds[path] = snd
  end
  if not (snd and snd:IsValid()) then return end
  SD.replaying = true
  pcall(function()
    GS():PlaySoundAtLocation(a, snd, a:K2_GetActorLocation(), {Pitch = 0, Yaw = 0, Roll = 0},
      tonumber(m[6]) or 1, tonumber(m[7]) or 1, 0, nil, nil, nil, nil)
  end)
  SD.replaying = false
end)
if not SD.attachHooked then

  SD.attachHooked = pcall(RegisterHook, "/Script/Engine.GameplayStatics:SpawnSoundAttached",
    function(ctx, sound, comp, pt, loc, rot, ltype, bstop, vol, pitch)
      pcall(function() SD.share(comp:get(), sound:get(), vol:get(), pitch:get()) end)
    end)
  log("sound: shared item sounds hook " .. tostring(SD.attachHooked))
end

SD.planeClass = "/Game/Ambience/AirplaneFlyover.AirplaneFlyover_C"
SD.remotePlanes = SD.remotePlanes or {}
SD.myPlanes = SD.myPlanes or {}
N.on("plane", function(m)
  if N.isHost() then return end
  local key = m[4]
  local at = {X = tonumber(m[5]), Y = tonumber(m[6]), Z = tonumber(m[7])}
  local rot = {Pitch = tonumber(m[8]) or 0, Yaw = tonumber(m[9]) or 0, Roll = 0}
  local e = SD.remotePlanes[key]
  if e and e.a:IsValid() and alive(e.a) then
    e.t = os.clock()
    pcall(function() e.a:K2_SetActorLocationAndRotation(at, rot, false, {}, true) end)
    return
  end
  local cls = StaticFindObject(SD.planeClass)
  if not (cls and cls:IsValid()) then pcall(function() LoadAsset("/Game/Ambience/AirplaneFlyover") end); cls = StaticFindObject(SD.planeClass) end
  if not (cls and cls:IsValid()) then return end
  pcall(function()
    local xf = {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = at, Scale3D = {X = 1, Y = 1, Z = 1}}
    local a = GS():BeginDeferredActorSpawnFromClass(pc():GetWorld(), cls, xf, 1, nil, 0)
    GS():FinishSpawningActor(a, xf, 0)
    a:K2_SetActorLocationAndRotation(at, rot, false, {}, true)
    SD.myPlanes[a:GetFullName()] = true
    SD.remotePlanes[key] = {a = a, t = os.clock()}
    log("sound: host's airplane shown")
  end)
end)
-- 비행기도 같이 보이게
function SD.planeStep()
  local p = pc(); if not p then return end
  local wk = worldKey(p:GetWorld())
  if SD.planeWorld ~= wk then SD.planeWorld = wk; SD.remotePlanes = {}; SD.myPlanes = {} end
  for _, a in ipairs(FindAllOf("AirplaneFlyover_C") or {}) do
    if alive(a) then
      local k = a:GetFullName()
      if N.isHost() then
        local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation()
        local msg = string.format("plane|%s|%.0f|%.0f|%.0f|%.1f|%.1f", (k:match("_(%d+)$") or k), l.X, l.Y, l.Z, r.Pitch, r.Yaw)
        for _, c in ipairs(Controllers()) do
          if c:IsValid() and not c:IsLocalController() and c.Pawn and c.Pawn:IsValid() then N.sendTo(c, msg) end
        end
      elseif not SD.myPlanes[k] then
        pcall(function() a:K2_DestroyActor() end)
      end
    end
  end
  if not N.isHost() then
    for key, e in pairs(SD.remotePlanes) do
      if os.clock() - e.t > 5 then
        if e.a:IsValid() and alive(e.a) then pcall(function() e.a:K2_DestroyActor() end) end
        SD.remotePlanes[key] = nil
      end
    end
  end
end
if not SD.planeLoop then
  SD.planeLoop = LoopInGameThreadWithDelay(1000, function() pcall(SD.planeStep) end)
end
log("coop_sound on")
return SD

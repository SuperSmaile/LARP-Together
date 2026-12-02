-- 접속할 때 월드 상태 한 번에 보냄
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local S = _G.CoopState or {}
_G.CoopState = S

local function gi() return FindFirstOf("OstaGameInstance_C") end
local function b(v) return v and 1 or 0 end

local function mapEach(m, fn)
  pcall(function() m:ForEach(function(k, v) fn(k:get():ToString(), v:get()) end) end)
end

N.on("stsnap", function(m, from)
  if not N.isHost() then return end
  local g = gi(); if not g then return end
  N.sendTo(from, "car|" .. tostring(g.CurrentCar))
  for _, c in ipairs(FindAllOf("PlayerCarParent_C") or {}) do
    if c:IsValid() then N.sendTo(from, "carcls|" .. c:GetClass():GetFName():ToString()) end
  end
  mapEach(g.UnlockableLevels, function(k, v) N.sendTo(from, "lvl|U|" .. k .. "|" .. b(v)) end)
  mapEach(g.RentedLevels, function(k, v) N.sendTo(from, "lvl|R|" .. k .. "|" .. b(v)) end)
  for _, f in ipairs({"FrenchHomeOwned", "AfghanHomeOwned"}) do
    local ok, v = pcall(function() return g[f] end)
    if ok then N.sendTo(from, "home|" .. f .. "|" .. b(v)) end
  end
  for _, q in ipairs(FindAllOf("QuestlinePoster_C") or {}) do
    if q:IsValid() then N.sendTo(from, "qline|" .. q:GetFName():ToString() .. "|" .. tostring(q.CurrentQuest)) end
  end
  if _G.CoopQuests then CoopQuests.sendAll(from) end
  if _G.CoopCars then CoopCars.secondId = CoopCars.secondId or CoopCars.hostSecondId(); N.sendTo(from, CoopCars.stateMsg()) end
  N.sendTo(from, "st_end")
  log("state: snapshot sent")
end)

N.on("car", function(m)
  if N.isHost() then return end
  local g = gi(); if not g then return end
  S.car = tonumber(m[4]); g.CurrentCar = S.car
end)

N.on("carcls", function(m)
  if N.isHost() then return end
  S.carClasses = S.carClasses or {}; S.carClasses[m[4]] = true
end)

function S.pruneCars()
  if not S.carClasses then return end
  for _, c in ipairs(FindAllOf("PlayerCarParent_C") or {}) do
    if c:IsValid() and not (_G.CoopCars and CoopCars.isSecond(c)) and not S.carClasses[c:GetClass():GetFName():ToString()] then
      log("state: removing own car " .. c:GetClass():GetFName():ToString()); c:K2_DestroyActor()
    end
  end
end

N.on("lvl", function(m)
  if N.isHost() then return end
  local g = gi(); if not g then return end
  local map = (m[4] == "U") and g.UnlockableLevels or g.RentedLevels
  local ok, err = pcall(function() map:Add(m[5], m[6] == "1") end)
  if not ok then

    ok, err = pcall(function() map[m[5]] = (m[6] == "1") end)
  end
  if not ok then log("state: map write failed " .. tostring(err)) end
end)

N.on("home", function(m)
  if N.isHost() then return end
  local g = gi(); if g then pcall(function() g[m[4]] = (m[5] == "1") end) end
end)

N.on("qline", function(m)
  if N.isHost() then return end
  for _, q in ipairs(FindAllOf("QuestlinePoster_C") or {}) do
    if q:IsValid() and q:GetFName():ToString() == m[4] then q.CurrentQuest = tonumber(m[5]) end
  end
end)

N.on("st_end", function()
  if N.isHost() then return end

  local sp = FindFirstOf("PlayerCarSpawn_C")
  if sp and sp:IsValid() then pcall(function() sp:Refresh() end) end
  for _, cls in ipairs({"QuestlinePoster_C", "RandomQuestPoster_C"}) do
    for _, q in ipairs(FindAllOf(cls) or {}) do if q:IsValid() then pcall(function() q:Refresh() end) end end
  end
  S.pruneCars(); S.pruneAt = os.clock() + 2

  if _G.CoopCars then CoopCars.dirty = true; CoopCars.dirtyAt = os.clock() + 2.5 end
  S.synced = true
  log("state: applied (car " .. tostring(S.car) .. ")")
end)

if not S.loop then
  S.loop = LoopInGameThreadWithDelay(1000, function()
    local ok, err = xpcall(function()
      local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
      local wn = worldKey(p:GetWorld())
      if S.world ~= wn then S.world = wn; S.synced = nil; S.asked = nil end
      if not N.isHost() and S.pruneAt and os.clock() > S.pruneAt then S.pruneAt = nil; S.pruneCars() end
      if N.isHost() or S.asked then return end
      if not p.Pawn:IsA(StaticFindObject("/Script/Engine.Character")) then return end
      if _G.CoopItems and CoopItems.synced then S.asked = true; N.send("stsnap") end
    end, debug.traceback)
    if not ok and not S.errShown then S.errShown = true; log("coop_state error: " .. tostring(err)) end
  end)
end
log("coop_state on")
return S

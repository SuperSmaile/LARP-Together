-- 게스트 마지막 위치 기억했다가 돌려놓기
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local P = _G.CoopP2 or {}
_G.CoopP2 = P
P.settle = 6

local function gi() return FindFirstOf("OstaGameInstance_C") end
local function slot() local g = gi(); local s = g and g.CurrentSave; return (s and s > 0) and s or 1 end
local function file() return MODDIR .. "p2_slot" .. slot() .. ".txt" end
local function level() return _G.CoopStream and CoopStream.level() or "" end
local function f1(x) return string.format("%.1f", x) end

function P.read()
  local f = io.open(file(), "r"); if not f then return nil end
  local s = f:read("*l"); f:close()
  if not s then return nil end
  local t = {}
  for part in (s .. "|"):gmatch("([^|]*)|") do t[#t + 1] = part end
  if #t < 6 then return nil end
  return {map = t[1], base = t[2] == "1", x = tonumber(t[3]), y = tonumber(t[4]), z = tonumber(t[5]), yaw = tonumber(t[6]),
    role = (t[7] ~= "" and t[7]) or nil}
end
function P.write(r)
  local f = io.open(file(), "w"); if not f then return end
  f:write(table.concat({r.map, r.base and 1 or 0, f1(r.x), f1(r.y), f1(r.z), f1(r.yaw), r.role or ""}, "|") .. "\n")
  f:close()
end

local function guest()
  for _, c in ipairs(Controllers()) do
    local connected = true
    pcall(function() local nc = c.NetConnection; connected = nc ~= nil and nc:IsValid() end)
    if c:IsValid() and not c:IsLocalController() and connected then
      local pw = c.Pawn
      if pw and alive(pw) then
        local l = pw:K2_GetActorLocation()
        if math.abs(l.X) + math.abs(l.Y) + math.abs(l.Z) > 1 then return c, pw end
      end
    end
  end
end
local function busy()
  local SM = _G.CoopStream
  if SM and SM.trip then return true end
  if _G.CoopServerTravelAt and os.time() - CoopServerTravelAt < 20 then return true end
  return false
end

function P.where(pw)
  local SM = _G.CoopStream; local K = _G.CoopCars
  local l, r = pw:K2_GetActorLocation(), pw:K2_GetActorRotation()
  local lvl = level()
  local rec = {map = lvl, base = true, x = l.X, y = l.Y, z = l.Z, yaw = r.Yaw}
  for map, e in pairs((SM and SM.inst) or {}) do
    if math.abs(l.X - e.ox) < 150000 then
      rec = {map = map, base = false, x = l.X - e.ox, y = l.Y - e.oy, z = l.Z - e.oz, yaw = r.Yaw}
    end
  end

  if K and not rec.base then
    if K.loc.second == rec.map then rec.role = "second" elseif K.loc.main == rec.map then rec.role = "main" end
  end
  return rec
end

function P.restore(c, pw, rec)
  local SM = _G.CoopStream
  if rec.map == level() or (rec.base and rec.map == level()) then
    local ok = pcall(function() pw:K2_TeleportTo({X = rec.x, Y = rec.y, Z = rec.z + 5}, {Pitch = 0, Yaw = rec.yaw, Roll = 0}) end)
    log("p2: guest put back on " .. rec.map .. " ok=" .. tostring(ok))
    return true
  end
  if not (SM and rec.role) then log("p2: guest was on " .. rec.map .. " without a car there - staying here"); return true end
  local car = _G.CoopTravel and CoopTravel.carByRole(rec.role)
  if not car then log("p2: no " .. rec.role .. " car - guest stays here"); return true end
  P.restoring = {map = rec.map, rec = rec, pawn = pw, t = os.clock()}
  log("p2: sending guest back to " .. rec.map .. " with the " .. rec.role .. " car")
  SM.splitTrip(rec.map, rec.role, {pw})
  return false
end

if not P.saveHooked then
  P.hookLoop = LoopInGameThreadWithDelay(2000, function()
    if P.saveHooked then return end
    local ok = pcall(RegisterHook, "/Game/Saving/OstaGameInstance.OstaGameInstance_C:SaveItems", function()
      if not N.isHost() or P.restoring or not P.last then return end
      pcall(P.write, P.last)
    end)
    if ok then P.saveHooked = true; log("p2: save hook on") end
  end)
end

if not P.loop then
  P.loop = LoopInGameThreadWithDelay(1000, function()
    pcall(function()
      if not N.isHost() then return end
      local p = pc(); if not p then return end
      local wk = worldKey(p:GetWorld())
      if P.world ~= wk then P.world = wk; P.restoring = nil end
      local c, pw = guest()
      if not c then P.cur = nil; return end
      local key = c:GetFullName()
      local now = os.clock()
      if not P.cur or P.cur.key ~= key then

        P.cur = {key = key, at = now, done = false, rec = P.read()}
        if P.cur.rec then log("p2: guest joined, last place " .. P.cur.rec.map) end
      end
      local cur = P.cur

      if P.restoring then
        local SM = _G.CoopStream; local e = SM and SM.inst[P.restoring.map]
        if not (SM and SM.trip) and e and now - P.restoring.t > 3 then
          local r = P.restoring.rec
          local ok = pcall(function()
            pw:K2_TeleportTo({X = e.ox + r.x, Y = e.oy + r.y, Z = e.oz + r.z + 5}, {Pitch = 0, Yaw = r.yaw, Roll = 0})
          end)
          log("p2: guest back on " .. P.restoring.map .. " ok=" .. tostring(ok))
          P.restoring = nil; cur.done = true
        elseif now - P.restoring.t > 60 then
          log("p2: trip back did not finish"); P.restoring = nil; cur.done = true
        end
        return
      end
      if not cur.done then
        if not cur.rec then cur.done = true
        elseif now - cur.at > P.settle and not busy() then
          cur.done = P.restore(c, pw, cur.rec)
        end
        return
      end
      if not busy() then P.last = P.where(pw) end
    end)
  end)
end
log("coop_p2 on")
return P

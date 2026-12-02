-- 조수석. V키
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local S = _G.CoopSeat or {}
_G.CoopSeat = S
S.key = "V"
S.seat = {f = 10, s = 38, z = 62}
S.lift = 15
S.reach = 420
S.byPid = S.byPid or {}

local function cars() return _G.CoopCars end
function S.pidOf(pawn)
  local ok, v = pcall(function() return pawn.PlayerState:GetPlayerId() end)
  return ok and v or nil
end
function S.roleOfPawn(pawn) local pid = pawn and S.pidOf(pawn); return pid and S.byPid[pid] end

S.seats = {
  Volga = {f = 10, s = 38, z = 50, raise = 5},
  default = {f = 10, s = 38, z = 62, raise = 25},
}
function S.seatOf(car)
  local n = car:GetClass():GetFName():ToString()
  for k, v in pairs(S.seats) do if k ~= "default" and n:find(k) then return v end end
  return S.seats.default
end

function S.seatXf(role)
  local K = cars(); local car = K and K.actors[role]
  if not (car and K.alive(car)) then return nil end
  local st = S.seatOf(car)
  local l, r = car:K2_GetActorLocation(), car:K2_GetActorRotation()
  local yr = math.rad(r.Yaw)
  local fx, fy, sx, sy = math.cos(yr), math.sin(yr), -math.sin(yr), math.cos(yr)
  local at = {X = l.X + fx * st.f + sx * st.s, Y = l.Y + fy * st.f + sy * st.s, Z = l.Z + st.z + S.lift}
  return at, r.Yaw, st.raise
end

function S.apply(pawn, role, on)
  if not (pawn and pawn:IsValid()) then return end
  local cmc = pawn.CharacterMovement
  if on then
    local at, yaw = S.seatXf(role); if not at then return end
    pcall(function() pawn:SetActorEnableCollision(false) end)
    pcall(function() cmc:SetMovementMode(0, 0) end)
    pcall(function() pawn:K2_SetActorLocationAndRotation(at, {Pitch = 0, Yaw = yaw, Roll = 0}, false, {}, true) end)
  else
    pcall(function() pawn:SetActorEnableCollision(true) end)
    pcall(function() cmc:SetMovementMode(1, 0) end)
    local at, yaw = S.seatXf(role)
    if at then

      local yr = math.rad(yaw)
      local out = {X = at.X - math.sin(yr) * 150, Y = at.Y + math.cos(yr) * 150, Z = at.Z + 40}
      local ok, res = pcall(function() return pawn:K2_TeleportTo(out, {Pitch = 0, Yaw = yaw, Roll = 0}) end)
      if not (ok and res) then
        out = {X = at.X + math.cos(yr) * 420, Y = at.Y + math.sin(yr) * 420, Z = at.Z + 40}
        pcall(function() pawn:K2_TeleportTo(out, {Pitch = 0, Yaw = yaw, Roll = 0}) end)
      end
    end
  end
end

local function localPid() local p = pc(); return p and p.Pawn and S.pidOf(p.Pawn) end
local function applyLocal(role, on)
  local p = pc(); if not (p and p.Pawn) then return end
  S.apply(p.Pawn, role, on)
  pcall(function() p:SetIgnoreMoveInput(on and true or false) end)
  S.mine = on and role or nil
end

function S.set(pid, role)
  local prev = S.byPid[pid]
  S.byPid[pid] = role
  for _, c in ipairs(Controllers()) do
    if c:IsValid() and c.Pawn and c.Pawn:IsValid() and S.pidOf(c.Pawn) == pid then
      if not c:IsLocalController() then S.apply(c.Pawn, role or prev, role ~= nil) end
    end
  end
  local msg = "seat|" .. pid .. "|" .. (role or "")
  for _, c in ipairs(Controllers()) do
    if c:IsValid() and c.Pawn and c.Pawn:IsValid() then N.sendTo(c, msg) end
  end
end

function S.standPawns(pawns)
  for _, pw in ipairs(pawns or {}) do
    local pid = alive(pw) and S.pidOf(pw)
    if pid and S.byPid[pid] then
      local role = S.byPid[pid]
      S.byPid[pid] = nil
      pcall(function() pw:SetActorEnableCollision(true); pw.CharacterMovement:SetMovementMode(1, 0) end)
      local msg = "seat|" .. pid .. "|"
      for _, c in ipairs(Controllers()) do
        if c:IsValid() and c.Pawn and c.Pawn:IsValid() then N.sendTo(c, msg .. "|nomove") end
      end
    end
  end
end

function S.inCar(pawn, car)
  local role = S.roleOfPawn(pawn); if not role then return false end
  local K = cars(); local a = K and K.actors[role]
  return a and car and K.alive(a) and a:GetFullName() == car:GetFullName()
end

N.on("seatreq", function(m, from)
  if not N.isHost() then return end
  local pw = from and from.Pawn; if not (pw and pw:IsValid()) then return end
  local pid = S.pidOf(pw); if not pid then return end
  local role = m[4] ~= "" and m[4] or nil
  if not role then if S.byPid[pid] then S.set(pid, nil) end; return end
  local at = S.seatXf(role); if not at then return end
  local l = pw:K2_GetActorLocation()
  if (l.X - at.X) ^ 2 + (l.Y - at.Y) ^ 2 > S.reach ^ 2 then return end
  for other, r in pairs(S.byPid) do if r == role and other ~= pid then return end end
  S.set(pid, role)
  log("seat: player " .. pid .. " sits in the " .. role .. " car")
end)

N.on("seat", function(m)
  local pid, role = tonumber(m[4]), (m[5] ~= "" and m[5] or nil)
  local nomove = m[6] == "nomove"
  if not N.isHost() then S.byPid[pid] = role end
  if pid == localPid() then
    if role then applyLocal(role, true)
    elseif S.mine then
      if nomove then
        local p = pc(); pcall(function() p:SetIgnoreMoveInput(false); p.Pawn:SetActorEnableCollision(true); p.Pawn.CharacterMovement:SetMovementMode(1, 0) end)
        S.mine = nil
      else applyLocal(S.mine, false) end
    end
  end
end)

local function nearestRole(pawn)
  local K = cars(); if not K then return nil end
  local l = pawn:K2_GetActorLocation()
  local best, bd
  for role, a in pairs(K.actors) do
    if K.alive(a) then
      local c = a:K2_GetActorLocation()
      local d = (c.X - l.X) ^ 2 + (c.Y - l.Y) ^ 2
      if d < S.reach ^ 2 and (not bd or d < bd) then best, bd = role, d end
    end
  end
  return best
end

if not S.loop then
  S.loop = LoopInGameThreadWithDelay(50, function()
    pcall(function()
      local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
      if not p.Pawn:IsA(StaticFindObject("/Script/Engine.Character")) then return end
      local wk = worldKey(p:GetWorld())
      if S.world ~= wk then S.world = wk; S.byPid = {}; S.mine = nil end

      local down = false
      pcall(function() down = p:IsInputKeyDown({KeyName = FName(S.key)}) end)
      if down and not S.keyWas then
        if S.mine then N.send("seatreq||0")
        else local role = nearestRole(p.Pawn); if role then N.send("seatreq|" .. role .. "|1") end end
      end
      S.keyWas = down

      if N.isHost() and (not S.lastHold or os.clock() - S.lastHold > 0.5) then
        S.lastHold = os.clock()
        for _, c in ipairs(Controllers()) do
          local pw = c:IsValid() and c.Pawn
          if pw and pw:IsValid() then
            local pid = S.pidOf(pw); local role = pid and S.byPid[pid]
            if role then
              local at = S.seatXf(role)
              if not at then S.set(pid, nil)
              else
                local l = pw:K2_GetActorLocation()
                if (l.X - at.X) ^ 2 + (l.Y - at.Y) ^ 2 + (l.Z - at.Z) ^ 2 > 40 ^ 2 then S.apply(pw, role, true) end
              end
            end
          end
        end
      end
    end)
  end)
end
log("coop_seat on (key " .. S.key .. ")")
return S

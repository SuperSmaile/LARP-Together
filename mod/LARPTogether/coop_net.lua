-- 네트워크 채널. ServerChangeName / ClientMessage 빌려서 씀 ㅋㅋ
local N = _G.CoopNet or {handlers = {}}
_G.CoopNet = N
local PREFIX = "coop|v1|"

function _G.worldKey(w)
  if not (w and w:IsValid()) then return "none" end
  local ok, addr = pcall(function() return w:GetAddress() end)
  return w:GetFullName() .. "@" .. tostring(ok and addr or "?")
end

local function split(s)
  local t = {}
  for part in (s .. "|"):gmatch("([^|]*)|") do t[#t + 1] = part end
  return t
end

-- 파괴된 액터도 GC 전엔 valid로 나옴. 주의
function _G.alive(a)
  if not (a and a:IsValid()) then return false end
  local ok, dying = pcall(function() return a:IsActorBeingDestroyed() end)
  return not (ok and dying)
end

function N.isHost()
  if N.hostFrame == _G.CoopFrame and N.hostVal ~= nil then return N.hostVal end
  local p = pc(); if not p then return false end
  N.hostVal = KSL():IsServer(p); N.hostFrame = _G.CoopFrame
  return N.hostVal
end

function N.on(cmd, fn) N.handlers[cmd] = fn end

local function dispatch(msg, from)
  if msg:sub(1, #PREFIX) ~= PREFIX then return false end
  local parts = split(msg)
  local fn = N.handlers[parts[3]]
  if not fn then log("net: no handler for " .. tostring(parts[3])); return true end
  local ok, err = xpcall(fn, debug.traceback, parts, from)
  if not ok then log("net handler " .. parts[3] .. " failed: " .. tostring(err)) end
  return true
end
N.dispatch = dispatch

function N.send(msg)
  msg = PREFIX .. msg
  local p = pc(); if not p then return end
  if N.isHost() then dispatch(msg, p) else p:ServerChangeName(msg) end
end

-- 큐로 보냄. 한 프레임에 수백개 쏘면 클라 튕김
function N.sendTo(target, msg)
  msg = PREFIX .. msg
  if not (target and target:IsValid()) then return end
  if target:IsLocalController() then dispatch(msg, nil); return end

  local key = target:GetFullName()
  local q = N.queues[key]
  if not q then q = {pc = target, n = 0, h = 1}; N.queues[key] = q end
  q.pc = target

  local mid = msg:match("^[^|]*|[^|]*|mv|([^|]*)|")
  if mid then
    local idx = q.mv and q.mv[mid]
    if idx and idx >= q.h and idx <= q.n and q[idx] and q[idx]:match("^[^|]*|[^|]*|mv|([^|]*)|") == mid then q[idx] = msg; return end
  end
  q.n = q.n + 1; q[q.n] = msg
  if mid then q.mv = q.mv or {}; q.mv[mid] = q.n end
end

function N.sendNow(target, msg)
  if not (target and target:IsValid()) then return end
  if target:IsLocalController() then dispatch(PREFIX .. msg, nil); return end
  pcall(function() target:ClientMessage(PREFIX .. msg, FName("Coop"), 0) end)
end

function N.presaveGuests(kind)
  for _, p in ipairs(Controllers()) do
    if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then N.sendNow(p, "presave|" .. (kind or "travel")) end
  end
end
N.queues = N.queues or {}
N.perTick = 30
if not N.flushLoop then
  N.flushLoop = LoopInGameThreadWithDelay(33, function() pcall(function()
    for key, q in pairs(N.queues) do
      if not (q.pc and q.pc:IsValid()) then N.queues[key] = nil
      else
        local sent = 0
        while q.h <= q.n and sent < N.perTick do
          local m = q[q.h]; q[q.h] = nil; q.h = q.h + 1; sent = sent + 1
          pcall(function() q.pc:ClientMessage(m, FName("Coop"), 0) end)
        end
        if q.h > q.n then q.h, q.n = 1, 0; q.mv = {} end
        if q.n - q.h > 2000 and not q.warned then q.warned = true; log("net: send queue " .. (q.n - q.h) .. " for " .. key) end
      end
    end
  end) end)
end

function N.broadcast(msg)
  for _, p in ipairs(Controllers()) do
    if p:IsValid() and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, msg) end
  end
end

function N.saveMyStats(why)
  if N.isHost() then return end
  local gi = FindFirstOf("OstaGameInstance_C")
  if not (gi and gi:IsValid()) then return end
  local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
  N.statsSavedAt = os.clock()
  pcall(function() N.statsWorld = worldKey(pc():GetWorld()) end)
  local ok, err = pcall(function() gi:SaveStats() end)
  log("net: guest stats saved (" .. tostring(why) .. ") ok=" .. tostring(ok) .. " " .. tostring(err or ""))
end
N.on("presave", function(m)

  if _G.CoopTravel and CoopTravel.rememberHeld then pcall(CoopTravel.rememberHeld, m[4]) end
  N.saveMyStats("host travels")
end)

if not N.statsLoop then
  N.statsLoop = LoopInGameThreadWithDelay(500, function() pcall(function()
    if N.isHost() or not N.statsSavedAt then return end
    local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
    local wk = worldKey(p:GetWorld())
    if N.statsWorld == nil then N.statsWorld = wk; return end
    if wk == N.statsWorld then return end
    N.statsArrive = N.statsArrive or os.clock()
    if os.clock() - N.statsArrive < 1.5 then return end
    N.statsWorld, N.statsArrive = wk, nil
    if os.clock() - N.statsSavedAt > 120 then N.statsSavedAt = nil; return end
    N.statsSavedAt = nil

    local gi = FindFirstOf("OstaGameInstance_C")
    local before = p.Balance
    local ok, err = pcall(function()
      local so = GS():LoadGameFromSlot("Save" .. tostring(gi.CurrentSave) .. "Stats", 0)
      if not (so and so:IsValid()) then error("no stats save") end
      p.Balance = so.BankBalance
      p.ShovelSlot = so.ShovelSlot
      p.DetectorSlot = so.DetectorSlot
    end)
    pcall(function() p:StatsChange() end)
    log("net: guest stats restored after map change ok=" .. tostring(ok) .. " balance " .. tostring(before) .. " -> " .. tostring(p.Balance) .. " " .. tostring(err or ""))
  end) end)
end

if not N.hooked then
  N.hooked = true
  RegisterHook("/Script/Engine.PlayerController:ServerChangeName", function(self, S)
    local from = self:get()
    local ok, s = pcall(function() return S:get():ToString() end)
    if ok and s and s:sub(1, #PREFIX) == PREFIX and not from:IsLocalController() then
      dispatch(s, from)

      local ps = from.PlayerState
      if ps and ps:IsValid() and N.names and N.names[from:GetFName():ToString()] then
        pcall(function() ps:SetPlayerName(N.names[from:GetFName():ToString()]) end)
      end
    end
  end)
  RegisterHook("/Script/Engine.PlayerController:ClientMessage", function(self, S, Type)
    local ok, s = pcall(function() return S:get():ToString() end)
    if ok and s then dispatch(s, nil) end
  end)
  log("coop_net hooks on")
end

if not N.failHooks then
  N.failHooks = true
  for _, f in ipairs({"/Script/Engine.GameInstance:HandleNetworkError", "/Script/Engine.GameInstance:HandleTravelError"}) do
    local ok = pcall(RegisterHook, f, function(self, a, b)
      local t = {}; pcall(function() t[1] = tostring(a:get()) end); pcall(function() t[2] = tostring(b:get()) end)
      log("NET FAILURE " .. f:match("[^:]+$") .. " " .. table.concat(t, " "))
    end)
    log("net: hook " .. f:match("[^:]+$") .. " " .. tostring(ok))
  end
  pcall(RegisterHook, "/Script/Engine.PlayerController:ClientReturnToMainMenuWithTextReason", function(self, r)
    local s = "?"; pcall(function() s = r:get():ToString() end); log("NET return to menu: " .. s)
  end)
  pcall(RegisterHook, "/Script/Engine.PlayerController:ClientWasKicked", function(self, r)
    local s = "?"; pcall(function() s = r:get():ToString() end); log("NET kicked: " .. s)
  end)
end
return N

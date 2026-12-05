-- 스팀 브릿지(LARPBridge.exe) 켜고 끄기. 소스는 따로 있음
local CS = _G.CoopSteam or {}
_G.CoopSteam = CS
CS.dir = MODDIR .. "bridge\\"
CS.exe = CS.dir .. "LARPBridge.exe"
CS.statusFile = CS.dir .. "bridge_status.txt"
CS.aliveFile = CS.dir .. "bridge_alive"
CS.guestPort = 7778

function CS.available()
  local f = io.open(CS.exe, "rb"); if f then f:close(); return true end
  return false
end

local function touch()
  local f = io.open(CS.aliveFile, "w"); if f then f:write(tostring(os.time())); f:close() end
end

function CS.readStatus()
  if CS.stCache and os.clock() - CS.stAt < 0.5 then return CS.stCache end
  local t = CS.readStatusNow(); CS.stCache, CS.stAt = t, os.clock()
  return t
end
function CS.readStatusNow()
  local t = {}
  local f = io.open(CS.statusFile, "r"); if not f then return t end
  for line in f:lines() do local k, v = line:match("^([%w_]+)=(.*)$"); if k then t[k] = v end end
  f:close()
  return t
end

CS.ownerFile = CS.dir .. "bridge_owner"
local function setOwner(id) local f = io.open(CS.ownerFile, "w"); if f then f:write(id); f:close() end end
function CS.stop()
  if not CS.mode then return end
  setOwner("none")
  log("steam: bridge stop requested (" .. CS.mode .. ")")
  CS.mode, CS.wantJoin = nil, nil
end

function CS.start(mode, arg)
  if not CS.available() then return false, "LARPBridge.exe is missing in the mod's bridge folder" end
  os.remove(CS.dir .. "bridge_stop")
  os.remove(CS.dir .. "bridge_pick")
  local id = tostring(os.time()) .. tostring(math.floor(os.clock() * 1000) % 100000)
  setOwner(id)
  os.remove(CS.statusFile)
  CS.stCache = nil
  touch()
  local cmd = string.format('start "LARP-Together Steam" /min "%s" %s %s --status "%s" --heartbeat "%s" --instance %s',
    CS.exe, mode, arg or "", CS.statusFile, CS.aliveFile, id)
  if mode ~= "host" then cmd = cmd .. " --listen " .. CS.guestPort end
  log("steam: " .. cmd)
  local ok = os.execute(cmd)
  CS.mode, CS.startedAt, CS.picked = mode, os.clock(), nil
  return ok ~= nil, nil
end

-- 브릿지가 ready 되면 127.0.0.1로 접속
function CS.join()
  local ok, err = CS.start("join", "pick")
  if not ok then return false, err end
  CS.wantJoin = true
  return true
end

function CS.hosts()
  if CS.mode ~= "join" then return {} end
  local s = CS.readStatus()
  if s.state ~= "choose" then return {} end
  local r = {}
  for i = 1, tonumber(s.hosts or "0") or 0 do
    local id, name = (s["h" .. i] or ""):match("^(%d+)|(.*)$")
    if id then r[#r + 1] = {id = id, name = name} end
  end
  return r
end

function CS.pick(id)
  local f = io.open(CS.dir .. "bridge_pick", "w"); if not f then return end
  f:write(id); f:close()
  CS.picked = id
  log("steam: picked friend " .. id)
end
function CS.host() return CS.start("host") end

function CS.statusLine()
  if not CS.mode then return nil end
  local s = CS.readStatus()
  local st = s.state or "starting"
  if st == "steam_error" then return "Steam isn't running. Start Steam and try again.", "bad" end
  if st == "error" then return (s.msg or "Steam bridge error"), "bad" end

  if st == "stopped" and CS.mode ~= "host" then return (s.msg and s.msg ~= "" and s.msg or "Steam bridge stopped") .. ". Press the button again to retry.", "bad" end
  if CS.mode == "host" then
    if st == "hosting" then
      local n = tonumber(s.peers or "0") or 0
      if n > 0 then return "Steam: " .. (s.peer_names or (n .. " friend(s)")) .. " connected", "ok" end
      return "Steam: friends can join you now (Join a Steam friend)", "ok"
    end
    return "Starting Steam...", "busy"
  end
  if st == "searching" then return "Looking for a friend who hosts LARP-Together...", "busy" end
  if st == "choose" then
    if CS.picked then return "Connecting...", "busy" end
    if (tonumber(s.hosts or "0") or 0) == 0 then
      return "None of your Steam friends is hosting LARP-Together right now. The list updates by itself.", "busy"
    end
    return "Pick a friend above. The list updates by itself.", "ok"
  end
  if st == "connecting" then return "Connecting to " .. (s.friend or "your friend") .. "...", "busy" end
  if st == "ready" then
    local ping = tonumber(s.ping or "")
    return (s.msg or "Connected") .. (ping and ping > 0 and ("  (" .. ping .. " ms)") or ""), "ok"
  end
  return "Starting Steam...", "busy"
end

if not CS.loop then
  CS.loop = LoopInGameThreadWithDelay(1000, function() pcall(function()
    if not CS.mode then return end
    touch()
    if CS.wantJoin then
      local s = CS.readStatus()
      if s.state == "ready" then
        CS.wantJoin = nil
        log("steam: bridge connected to " .. tostring(s.friend) .. " - joining through it")
        if _G.CoopMenu and CoopMenu.startJoin then CoopMenu.startJoin("127.0.0.1:" .. CS.guestPort)
        else pcall(function() KSL():ExecuteConsoleCommand(pc(), "open 127.0.0.1:" .. CS.guestPort, pc()) end) end
      elseif s.state == "error" or s.state == "steam_error" or s.state == "stopped" then
        CS.wantJoin = nil
        log("steam: bridge gave up: " .. tostring(s.msg))
      end
    end
  end) end)
end
log("coop_steam on (bridge " .. (CS.available() and "found" or "missing") .. ")")
return CS

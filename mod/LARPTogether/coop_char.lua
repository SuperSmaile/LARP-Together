-- 캐릭터 고르기 (미쿠 / 테토 / 네루)
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local CH = _G.CoopChar or {}
_G.CoopChar = CH
CH.list = {"miku", "teto", "neru"}
CH.label = {miku = "Miku", teto = "Teto", neru = "Neru"}
CH.byPid = CH.byPid or {}
CH.file = MODDIR .. "character.txt"

local function valid(name) for _, n in ipairs(CH.list) do if n == name then return true end end end

function CH.mine()
  if CH.choice == nil then
    CH.choice = false
    local f = io.open(CH.file, "r")
    if f then local s = (f:read("*l") or ""):match("^%s*(%a+)"); f:close(); if s and valid(s:lower()) then CH.choice = s:lower() end end
  end
  return CH.choice or nil
end

function CH.default(isHost) return isHost and "teto" or "miku" end
function CH.current()
  return CH.mine() or CH.default(N.isHost())
end

function CH.set(name)
  if not valid(name) then return end
  CH.choice = name
  local f = io.open(CH.file, "w"); if f then f:write(name); f:close() end
  CH.sentAt = nil
  log("char: my character is " .. name)
end

function CH.buttonText() local m = CH.mine(); return "Character: " .. (m and CH.label[m] or "Auto") end
function CH.cycle()
  if not CH.mine() then CH.set(CH.list[1]); return end
  local cur = CH.current()
  for i, n in ipairs(CH.list) do
    if n == cur then CH.set(CH.list[i % #CH.list + 1]); return end
  end
  CH.set(CH.list[1])
end

N.on("char", function(m, from)
  local pid, name = tonumber(m[4]), m[5]
  if not (pid and valid(name)) then return end
  CH.byPid[pid] = name
  if N.isHost() and from and not from:IsLocalController() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, table.concat(m, "|", 3)) end
    end
  end
end)

function CH.forPawn(pawn)
  local ok, pid = pcall(function() return pawn.PlayerState:GetPlayerId() end)
  return ok and CH.byPid[pid] or nil
end

function CH.step()
  local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
  local ok, pid = pcall(function() return p.PlayerState:GetPlayerId() end)
  if not ok then return end
  local name = CH.current()
  if name ~= CH.sent or not CH.sentAt or os.clock() - CH.sentAt > 10 then
    CH.sent, CH.sentAt = name, os.clock()
    local msg = "char|" .. pid .. "|" .. name
    if N.isHost() then
      for _, c in ipairs(Controllers()) do
        if c:IsValid() and not c:IsLocalController() and c.Pawn and c.Pawn:IsValid() then N.sendTo(c, msg) end
      end
    else N.send(msg) end
  end
end

if not CH.loop then
  CH.loop = LoopInGameThreadWithDelay(500, function()
    local ok, err = xpcall(CH.step, debug.traceback)
    if not ok and not CH.errShown then CH.errShown = true; log("coop_char error: " .. tostring(err)) end
  end)
end
log("coop_char on (" .. CH.current() .. ")")
return CH

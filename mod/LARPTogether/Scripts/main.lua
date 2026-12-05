-- 엔트리. 여기서 coop_main 불러옴
local TAG = "[LARPTogether] "
local logFile = nil
local function log(msg)
  local line = os.date("%H:%M:%S ") .. msg
  print(TAG .. line .. "\n")
  if not logFile then
    local dir = debug.getinfo(1, "S").source:match("^@(.*)Scripts") or ""
    logFile = io.open(dir .. "probe_" .. "X" .. "_" .. os.date("%H%M%S") .. ".log", "a")
  end
  if logFile then logFile:write(line .. "\n"); logFile:flush() end
end

local ksl, gs
local function KSL() if not (ksl and ksl:IsValid()) then ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end; return ksl end
local function GS() if not (gs and gs:IsValid()) then gs = StaticFindObject("/Script/Engine.Default__GameplayStatics") end; return gs end

_G.CoopFrame = _G.CoopFrame or 0
if not _G.coopFrameLoop then
  _G.coopFrameLoop = LoopInGameThreadAfterFrames(1, function() _G.CoopFrame = _G.CoopFrame + 1 end)
end

local ctlList, ctlAt
local function Controllers()
  if not ctlList or not ctlAt or os.clock() - ctlAt > 0.2 or ctlAt > os.clock() then
    ctlList = FindAllOf("PlayerController") or {}; ctlAt = os.clock()
  end
  return ctlList
end
_G.Controllers = Controllers
function _G.ControllersRefresh() ctlList = nil end

local pcCache, pcFrame, pcAt
-- 로컬 컨트롤러. 맵 바뀌면 옛날 거 남아있어서 폰 있는 놈 우선
local function pc()
  if pcFrame == _G.CoopFrame and pcCache and pcCache:IsValid() then return pcCache end
  if pcCache and pcAt and os.clock() - pcAt < 0.25 and pcCache:IsValid() then
    local ok, good = pcall(function()
      local pw = pcCache.Pawn
      return not pcCache:IsActorBeingDestroyed() and pw and pw:IsValid() and not pw:IsActorBeingDestroyed()
    end)
    if ok and good then pcFrame = _G.CoopFrame; return pcCache end
  end
  pcAt = os.clock()
  local best
  for _, p in ipairs(Controllers()) do
    if p:IsValid() and p:IsLocalController() then
      local pawn = p.Pawn
      if pawn and pawn:IsValid() then best = p; break end
      best = best or p
    end
  end
  pcCache, pcFrame = best, _G.CoopFrame
  return best
end

function _G.CoopDropCaches()
  ctlList, pcCache, pcFrame, pcAt = nil, nil, nil, nil
  if _G.CoopPuppets then CoopPuppets.pawns = nil end
  if _G.CoopNet then CoopNet.hostVal = nil end
  if _G.CoopItems then CoopItems.passes = {} end
end
pcall(RegisterLoadMapPreHook, function()
  _G.CoopMapLoadAt = os.clock(); CoopDropCaches()
  if _G.CoopItems and CoopItems.mapChange then pcall(CoopItems.mapChange) end
end)
pcall(RegisterLoadMapPostHook, function() CoopDropCaches() end)
RegisterHook("/Script/Engine.PlayerController:ClientRestart", function(self)
  CoopDropCaches()
  log("ClientRestart on " .. self:get():GetFullName())
end)

local MODDIR = debug.getinfo(1, "S").source:match("^@(.*)Scripts") or ""
_G.log, _G.pc, _G.GS, _G.KSL, _G.MODDIR = log, pc, GS, KSL, MODDIR
log("loaded")

do
  local ok, err = xpcall(function() dofile(MODDIR .. "coop_main.lua") end, debug.traceback)
  if not ok then log("coop_main load failed: " .. tostring(err)) end
end

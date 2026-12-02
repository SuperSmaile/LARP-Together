-- 렉 측정용. profile.txt 있으면 켜짐
local PF = _G.CoopProf or {}
_G.CoopProf = PF
if PF.installed then return PF end
PF.installed = true
local f = io.open(MODDIR .. "profile.txt", "r")
PF.on = os.getenv("COOP_TAG") ~= nil or f ~= nil
if f then f:close() end
if not PF.on then return PF end

PF.stat = {}
PF.frames = 0
PF.pcCalls = 0
local clock = os.clock

local function where(level)
  local info = debug.getinfo(level, "Sl")
  if not info then return "?" end
  local src = (info.short_src or "?"):match("([%w_]+)%.lua") or info.short_src
  return src .. ":" .. tostring(info.currentline)
end
local function wrap(name, fn)
  return function(...)
    local t0 = clock()
    local r = table.pack(fn(...))
    local ms = (clock() - t0) * 1000
    local s = PF.stat[name]; if not s then s = {ms = 0, n = 0, max = 0}; PF.stat[name] = s end
    s.ms = s.ms + ms; s.n = s.n + 1; if ms > s.max then s.max = ms end
    return table.unpack(r, 1, r.n)
  end
end
PF.wrap = wrap

local LD, LF, RH = LoopInGameThreadWithDelay, LoopInGameThreadAfterFrames, RegisterHook
_G.LoopInGameThreadWithDelay = function(ms, fn) return LD(ms, wrap("loop " .. where(3), fn)) end
_G.LoopInGameThreadAfterFrames = function(n, fn) return LF(n, wrap("frame " .. where(3), fn)) end
_G.RegisterHook = function(path, fn, ...)
  return RH(path, wrap("hook " .. (path:match("[^%.:]+:[%w_]+$") or path), fn), ...)
end

local pc0 = _G.pc
_G.pc = function() PF.pcCalls = PF.pcCalls + 1; return pc0() end

PF.t0 = clock()
LF(1, function() PF.frames = PF.frames + 1 end)
LD(10000, function()
  local dt = clock() - PF.t0; PF.t0 = clock()
  local rows = {}
  for k, s in pairs(PF.stat) do rows[#rows + 1] = {k, s} end
  table.sort(rows, function(a, b) return a[2].ms > b[2].ms end)
  local total = 0; for _, r in ipairs(rows) do total = total + r[2].ms end
  log(string.format("prof: %.0f fps, mod %.1f ms/s (%.1f%%), pc() %d/s", PF.frames / dt, total / dt, total / dt / 10, math.floor(PF.pcCalls / dt)))
  for i = 1, math.min(8, #rows) do
    local s = rows[i][2]
    log(string.format("prof:   %-40s %7.1f ms/s  n=%-5d max %.1f ms", rows[i][1], s.ms / dt, s.n, s.max))
  end
  PF.stat = {}; PF.frames = 0; PF.pcCalls = 0
end)
log("coop_prof on")
return PF

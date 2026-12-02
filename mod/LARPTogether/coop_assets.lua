-- 우리 pak 아이템 로드. GC가 클래스 날리면 게임 멈춤 주의
local A = _G.CoopAssets or {}
_G.CoopAssets = A

A.items = A.items or {
  [990001] = "/Game/Mods/LARPTogetherAssets/Items/Shlemofon.Shlemofon_C",
}

A.extra = A.extra or {}
A.vehicles = A.vehicles or {}

A.carBox = A.carBox or {}
A.byPath = {}
for id, p in pairs(A.items) do A.byPath[p] = id end
A.vehByPath = {}
for id, p in pairs(A.vehicles) do A.vehByPath[p] = id end

local ARH
function A.load(path)
  local o = StaticFindObject(path)
  if o and o:IsValid() then return o end
  ARH = ARH or StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers")
  local pkg, name = path:match("^(.-)%.([^%.]+)$")
  if not (ARH and pkg) then return nil end
  local ok, r = pcall(function() return ARH:GetAsset({PackageName = FName(pkg), AssetName = FName(name)}) end)
  if ok and r and r:IsValid() then return r end
  return nil
end

function _G.LoadAny(path)
  local o = StaticFindObject(path)
  if o and o:IsValid() then return o end
  if path:find("/Game/Mods/", 1, true) == 1 then return A.load(path) end
  return LoadAsset(path)
end

A.wear = A.wear or {
  ["/Game/Mods/LARPTogetherAssets/Items/Shlemofon.Shlemofon_C"] = "head",
}

A.fit = A.fit or {
  ["/Game/Mods/LARPTogetherAssets/Items/Shlemofon.Shlemofon_C"] = {brow = 1.5},
}

local function classPath(c) return (c:GetFullName():gsub("^%S+%s+", "")) end

function A.idOf(cls)
  if not (cls and cls.IsValid and cls:IsValid()) then return nil end
  local ok, p = pcall(classPath, cls)
  return ok and A.byPath[p] or nil
end

local LIB = "/Game/OstaFunctionLibrary.OstaFunctionLibrary_C"
local function hook()
  if A.hooked then return true end
  if not (StaticFindObject(LIB) and StaticFindObject(LIB):IsValid()) then return false end

  local ok1 = pcall(RegisterHook, LIB .. ":ItemToID", function(ctx, item, wc, wc2, out)
    local c = item:get()
    local id = A.idOf(c)
    if id then out:set(id); A.lastOut = id end
  end)

  local ok2 = pcall(RegisterHook, LIB .. ":IDToItem", function(ctx, idp, wc, wc2, out)
    local id = idp:get()
    local p = A.items[id]
    if p then
      local c = StaticFindObject(p)
      if c and c:IsValid() then out:set(c) else log("assets: class not loaded for save id " .. tostring(id) .. " (" .. p .. ")") end
    end
  end)

  local ok3 = pcall(RegisterHook, LIB .. ":GetVehicles", function(ctx, idp, vp, wc, vout, idout)
    local id = idp:get()
    local p = A.vehicles[id]
    if p then
      local c = StaticFindObject(p)
      if c and c:IsValid() then vout:set(c) else log("assets: vehicle class not loaded for id " .. tostring(id)) end
    end
    local v = vp:get()
    if v and v.IsValid and v:IsValid() then
      local ok, cp = pcall(classPath, v)
      local vid = ok and A.vehByPath[cp]
      if vid then idout:set(vid) end
    end
  end)
  A.hooked = ok1 and ok2 and ok3
  log("assets: save id hooks " .. tostring(ok1) .. "/" .. tostring(ok2) .. "/" .. tostring(ok3))
  return true
end

local function keepAlive(o)
  local gi = FindFirstOf("GameInstance")
  if not (gi and gi:IsValid()) then return false end
  local arr = gi.ReferencedObjects
  for i = 1, #arr do local e = arr[i]; if e and e:IsValid() and e:GetFullName() == o:GetFullName() then return true end end
  arr[#arr + 1] = o
  return true
end

function A.preload()
  local n = 0
  local all = {}
  for _, p in pairs(A.items) do all[#all + 1] = p end
  for _, p in pairs(A.vehicles) do all[#all + 1] = p end
  for _, p in ipairs(A.extra or {}) do all[#all + 1] = p end
  for _, p in ipairs(all) do
    local c = A.load(p)
    if c then
      n = n + 1
      local ok, r = pcall(keepAlive, c)
      if not (ok and r) then log("assets: keepAlive failed for " .. p .. " " .. tostring(r)) end
    end
  end
  return n
end

if not A.loop then
  A.loop = LoopInGameThreadWithDelay(1000, function()
    if A.ready then return end
    local ok, done = pcall(hook)
    if ok and done then
      A.ready = true
      local n = A.preload()
      local gi = FindFirstOf("GameInstance"); local k = gi and gi:IsValid() and #gi.ReferencedObjects or -1
      log("assets: " .. n .. " mod item class(es) loaded from pak, GameInstance keeps " .. tostring(k))
    end
  end)
end

log("coop_assets on")

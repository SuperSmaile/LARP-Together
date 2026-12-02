-- 랜덤 퀘스트 게시판
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local Q = _G.CoopQuests or {}
_G.CoopQuests = Q

local F = {
  id = "ID_41_07EA8847490873CC8B39DBB5DAE51080", cls = "WantedItem_38_45EA67F3443C554A332EB984C7911739",
  reward = "RewardPrice_45_48CF8A7B47E4F388A4EF54AB4B4D1CF0", mc = "MustBeComplete_54_E982C74245897E50B01780B9E23BB358",
  mo = "MustBeOriginal_55_5909BE374272AB1ADA713EA81A875E30", tog = "Toggled_51_86A414FA4025FC986E6E1AABA3B4FD19",
  bor = "Borrowing_56_9FB80DA44F4FBD54F92F5E9EF5B3883A", comp = "Completed_58_2CFA4EC34E5ABC079EFF019183E38012",
}
local function gi() return FindFirstOf("OstaGameInstance_C") end
local function b(v) return v and "1" or "0" end
local function out(msg)
  if N.isHost() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, msg) end
    end
  else N.send(msg) end
end

function Q.read()
  local t, order = {}, {}
  local g = gi(); if not g then return t, order end
  pcall(function()
    g.RandomQuests:ForEach(function(i, e)
      local d = e:get()
      local id = d[F.id]:ToString()
      local c = d[F.cls]; local cp = (c and c:IsValid()) and (c:GetFullName():gsub("^%S+%s+", "")) or ""
      t[id] = table.concat({id, cp, tostring(d[F.reward]), b(d[F.mc]), b(d[F.mo]), b(d[F.tog]), b(d[F.bor]), b(d[F.comp])}, "|")
      order[#order + 1] = id
    end)
  end)
  return t, order
end

local function refreshBoards()
  for _, cls in ipairs({"RandomQuestPoster_C", "QuestlinePoster_C"}) do
    for _, q in ipairs(FindAllOf(cls) or {}) do if alive(q) then pcall(function() q:Refresh() end) end end
  end
end

function Q.upsert(parts)
  local g = gi(); if not g then return end
  local arr = g.RandomQuests
  local idx
  pcall(function() arr:ForEach(function(i, e) if e:get()[F.id]:ToString() == parts[1] then idx = i end end) end)
  local cls = nil
  if parts[2] ~= "" then cls = StaticFindObject(parts[2]); if not (cls and cls:IsValid()) then cls = (LoadAny or LoadAsset)(parts[2]) end end
  local rec = {[F.id] = parts[1], [F.cls] = cls, [F.reward] = tonumber(parts[3]) or 0, [F.mc] = parts[4] == "1",
    [F.mo] = parts[5] == "1", [F.tog] = parts[6] == "1", [F.bor] = parts[7] == "1", [F.comp] = parts[8] == "1"}
  local ok, err = pcall(function()
    if idx then
      local d = arr[idx]
      for k, v in pairs(rec) do d[k] = v end
    else
      arr[arr:GetArrayNum() + 1] = rec
    end
  end)
  if not ok then log("quests: write failed " .. tostring(err)) end
end

function Q.remove(id)
  local g = gi(); if not g then return end
  local keep = {}
  local cur = Q.read()
  for k, v in pairs(cur) do if k ~= id then keep[#keep + 1] = v end end
  pcall(function() g.RandomQuests:Empty() end)
  for _, v in ipairs(keep) do local p = {}; for x in (v .. "|"):gmatch("([^|]*)|") do p[#p + 1] = x end; Q.upsert(p) end
end

N.on("rqall", function(m)
  if N.isHost() then return end
  local g = gi(); if g then pcall(function() g.RandomQuests:Empty() end) end
  Q.cache = {}
end)
N.on("rq", function(m, from)
  if N.isHost() and from and not from:IsLocalController() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, table.concat(m, "|", 3)) end
    end
  end
  local parts = {m[4], m[5], m[6], m[7], m[8], m[9], m[10], m[11]}
  Q.upsert(parts)
  Q.cache = Q.cache or {}; Q.cache[parts[1]] = table.concat(parts, "|")
  Q.dirty = true
end)
N.on("rqdel", function(m, from)
  Q.remove(m[4]); if Q.cache then Q.cache[m[4]] = nil end; Q.dirty = true
end)

function Q.sendAll(to)
  local cur, order = Q.read()
  N.sendTo(to, "rqall|" .. #order)
  for _, id in ipairs(order) do N.sendTo(to, "rq|" .. cur[id]) end
end

if not Q.loop then
  Q.loop = LoopInGameThreadWithDelay(2000, function()
    pcall(function()
      local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
      if not N.isHost() and not (_G.CoopState and CoopState.synced) then return end
      local cur = Q.read()
      if not Q.cache then Q.cache = cur; return end
      for id, v in pairs(cur) do if Q.cache[id] ~= v then out("rq|" .. v) end end
      for id in pairs(Q.cache) do if not cur[id] then out("rqdel|" .. id) end end
      Q.cache = cur
      if Q.dirty then Q.dirty = nil; refreshBoards() end
    end)
  end)
end
log("coop_quests on")
return Q

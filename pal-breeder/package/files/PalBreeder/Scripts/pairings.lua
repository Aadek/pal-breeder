-- Which Pals make which Pal: the game's own two tables, written once per start to breeding/pairings.tsv for the breeding helper. Only reads the game.
-- pal, id, tribe, breeding rank, priority, 1 = never made by rank, 1 = has a Palpedia page, males in % | pair, tribe, gender, tribe, gender, child   (gender: 0 any, 1 male, 2 female) | wild, id | raid, id, name of its slab
local M = {}
local TITLE, TABLES = "/Game/Pal/Blueprint/UI/Title/WBP_TItle.WBP_TItle_C", "/Game/Pal/DataTable/"
local function say(t) print("[PalBreeder] pairings: " .. t .. "\n") end
local function ok(o) return o ~= nil and o:IsValid() end
local function text(v) return type(v) == "string" and v or v:ToString() end
local function open(name) local p = (name:sub(1, 1) == "/" and "" or TABLES) .. name .. "." .. name:match("[^/]+$"); local o = StaticFindObject(p); if not ok(o) then LoadAsset(p); o = StaticFindObject(p) end; if not ok(o) then error("no table " .. name) end; return o end
local function number(v) return string.format("%d", v) end   -- also an error when the game's table has changed and the column is gone
local jobs, job, at, lines, count, done
-- which Pals are in the wild (also in dungeons, cages and as bosses on the map) and which have a raid; without these tables the pairs still work
local function extras()
  local seen = {}; local function wild(v) local id = text(v):gsub("^[Bb][Oo][Ss][Ss]_", ""); local low = id:lower(); if low ~= "none" and low ~= "" and not seen[low] then seen[low] = true; return "wild\t" .. id end end
  local function add(path, columns, f) local good, o = pcall(open, path); if not good then say(tostring(o)); return end
    jobs[#jobs + 1] = { o:GetRowNames(), function(row) local d, l = o:FindRow(row), {}; if d and f then l[1] = f(row) end; for _, c in ipairs(d and columns or {}) do local g, x = pcall(function() return wild(d[c]) end); if g and x then l[#l + 1] = x end end; return #l > 0 and table.concat(l, "\n") or nil end } end
  add("Spawner/DT_PalWildSpawner", { "Pal_1", "Pal_2", "Pal_3" }); add("Character/DT_CapturedCagePal", { "PalID" }); add("UI/DT_BossSpawnerLoactionData", { "CharacterID" })
  local good, names = pcall(open, "Text/DT_ItemNameText"); if not good then return end
  add("/Game/Pal/Blueprint/RaidBoss/DT_PalRaidBoss", {}, function(row) local id = row:match("^PalSummon_(.-)$"); local n = id and not id:find("_%d$") and names:FindRow("ITEM_NAME_" .. row); return n and "raid\t" .. id .. "\t" .. text(n.TextData):gsub("[\t\r\n]+", " ") or nil end)
end
local function start()
  local pals, special = open("Character/DT_PalMonsterParameter"), open("Character/DT_PalCombiUnique"); job, at, lines, count = 1, 0, {}, { 0, 0 }
  jobs = { { pals:GetRowNames(), function(row) local d, low = pals:FindRow(row), row:lower()
    if d and d.IsPal and not d.IsBoss and d.CombiRank > 0 and not low:find("_oilrig") and not low:find("quest") and not low:find("^summon_") then
      return table.concat({ "pal", row, number(d.Tribe), number(d.CombiRank), number(d.CombiDuplicatePriority), d.IgnoreCombi and 1 or 0, d.ZukanIndex > 0 and 1 or 0, number(d.MaleProbability) }, "\t") end end },
    { special:GetRowNames(), function(row) local d = special:FindRow(row)
      return d and table.concat({ "pair", number(d.ParentTribeA), number(d.ParentGenderA), number(d.ParentTribeB), number(d.ParentGenderB), text(d.ChildCharacterID) }, "\t") end } }; extras()
end
local function save(path)
  if count[1] < 100 or count[2] == 0 then error("only " .. count[1] .. " Pals and " .. count[2] .. " special pairs") end
  local f = assert(io.open(path .. ".part", "wb")); f:write(table.concat(lines, "\n"), "\n"); f:close(); os.remove(path); assert(os.rename(path .. ".part", path))   -- the helper never sees half a file
end
local function step(path)
  if not jobs then if not ok(StaticFindObject(TITLE)) then return end; start() end
  local till = os.clock() + 0.008
  repeat local j = jobs[job]; if not j then save(path); done = true; jobs, lines = nil, nil; say("read from the game: " .. count[1] .. " Pals, " .. count[2] .. " special pairs"); return end
    at = at + 1; local row = j[1][at]; if row == nil then job = job + 1; at = 0 else local l = j[2](text(row)); if l then lines[#lines + 1] = l; count[job] = (count[job] or 0) + 1 end end
  until os.clock() > till
end
function M.tick(path)   -- a little at each look, from the title screen on
  if done then return end; local good, e = pcall(step, path); if not good then done = true; jobs, lines = nil, nil; say("not read, the last ones stay in use: " .. tostring(e)) end
end
return M

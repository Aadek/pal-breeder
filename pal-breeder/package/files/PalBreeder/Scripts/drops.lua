-- What each Pal drops and makes at the ranch, read from the game's own tables, so it fits the game's version and language. Only reads.
-- reader() gives a function that does one small step each time it is called, so the work can be spread out (UE4SS allows no coroutines here), and at the end returns lines: id, name, ranch items (a|b), drops (item~amount~chance~level|...), with tabs between
local M = {}
local TABLES, RANCH = "/Game/Pal/DataTable/", "CharacterSpawnItem_"
local function ok(o) return o ~= nil and o:IsValid() end
local function text(v) return type(v) == "string" and v or v:ToString() end
local function clean(t) return (t:gsub("[\t\r\n|~]+", " "):match("^%s*(.-)%s*$")) end
local function get(path) local o = StaticFindObject(path); if not ok(o) then LoadAsset((path:gsub("_C$", ""))); o = StaticFindObject(path) end; return ok(o) and o or nil end
local function open(name) local o = get(TABLES .. name .. "." .. name:match("[^/]+$")); if not o then error("no table " .. name) end; return o end
function M.reader()
  local pals, files, drops, lots = open("Character/DT_PalMonsterParameter"), open("Character/DT_PalBPClass"), open("Character/DT_PalDropItem"), open("Item/DT_ItemLotteryDataTable")
  local itemNames, palNames, soft = open("Text/DT_ItemNameText"), open("Text/DT_PalNameText"), StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
  local known = {}; local function item(id) local k = id:lower(); if known[k] == nil then local r = itemNames:FindRow("ITEM_NAME_" .. id); known[k] = r and clean(text(r.TextData)) or false end; return known[k] end
  local list, byId, wanted = {}, {}, {}
  local function pal(row) local d = pals:FindRow(row)
    if d and d.IsPal and not d.IsBoss and d.ZukanIndex > 0 and not byId[row:lower()] and not row:lower():find("_oilrig") and not row:lower():find("quest") and not row:lower():find("^summon_") then   -- those three are copies of Pals that have a page
      local over = text(d.OverrideNameTextID); local n = palNames:FindRow(over ~= "None" and over ~= "" and over or "PAL_NAME_" .. row); local p = { id = row, name = n and clean(text(n.TextData)) or row, lots = {}, ranch = {}, drops = {} }; list[#list + 1] = p; byId[row:lower()] = p
      if d.WorkSuitability_MonsterFarm > 0 then   -- the Pal's own file names its ranch lottery, one for each rank
        local good, e = pcall(function() local f = files:FindRow(text(d.BPClass)); local c = f and get(text(soft:Conv_SoftClassReferenceToString(f.BPClass))); if not c then return end
          c:GetCDO().StaticCharacterParameterComponent.SpawnItem.FieldLotteryNameByRank:ForEach(function(_, v) local k = text(v:get().Key):lower(); if not wanted[k] then wanted[k] = {} end; if not p.lots[k] then p.lots[k] = true; wanted[k][#wanted[k] + 1] = p end end) end)
        if not good then print("[PalBreeder] search: no ranch items of " .. row .. ": " .. tostring(e) .. "\n") end
      end
    end end
  local function lottery(row) local d = lots:FindRow(row); local to = d and wanted[text(d.FieldName):lower()]
    if to then local n = item(text(d.StaticItemId)); if n then for _, p in ipairs(to) do if not p.ranch[n] then p.ranch[n] = true; p.ranch[#p.ranch + 1] = n end end end end end
  local function drop(row) local d = drops:FindRow(row); local p = d and byId[text(d.CharacterID):lower()]
    if p then local level = d.Level; for i = 1, 10 do local id = text(d["ItemId" .. i]); local rate = d["Rate" .. i]; if id ~= "None" and id ~= "" and rate > 0 then local n = item(id); if n then
      local a, b = d["min" .. i], d["Max" .. i]; p.drops[#p.drops + 1] = { level, #p.drops, string.format("%s~%s~%s%%%s", n, a == b and tostring(a) or a .. "-" .. b, (string.format("%.2f", rate):gsub("%.?0+$", "")), level > 0 and "~" .. level or "") } end end end end end
  local function finish() local lines = {}; for _, p in ipairs(list) do table.sort(p.drops, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end; return a[2] < b[2] end); local l = {}; for i, x in ipairs(p.drops) do l[i] = x[3] end
    lines[#lines + 1] = table.concat({ p.id, p.name, table.concat(p.ranch, "|"), table.concat(l, "|") }, "\t") end
  return lines end
  local parts, part, i = { { pals:GetRowNames(), pal }, { lots:GetRowNames(), lottery }, { drops:GetRowNames(), drop } }, 1, 0
  return function() local p = parts[part]; if not p then return finish() end; i = i + 1; local row = p[1][i]; if row == nil then part = part + 1; i = 0 else p[2](text(row)) end end
end
return M

-- The Calculator page of the Breeding tab: pick a Pal (left), breeding tree (middle, a pop-up tells about each Pal), the possible paths (right).
-- The math is PalCalc (MIT, Copyright 2024 Tyler Camp), run unseen by breeding/BreedingHelper.exe: request.txt goes in, answer.tsv comes out.
-- Positions are counted from the middle of the window (1664 x 874). Check every object with ok() before calling it: an empty one crashes the game.
local C = {}
local say, ok, dir, pals_file, owns, stale   -- given by main.lua
local CENTER = { Minimum = { X = 0.5, Y = 0.5 }, Maximum = { X = 0.5, Y = 0.5 } }
local TEAL, WHITE, GREY = { 0.45, 0.85, 0.95 }, { 1, 1, 1 }, { 0.45, 0.5, 0.52 }
local PANEL, CELL, HOVER, BLUE = { 0.028, 0.034, 0.038, 0.28 }, { 0.06, 0.1, 0.12, 0.7 }, { 0.12, 0.25, 0.3, 0.9 }, { 0, 0.3, 1, 1 }
local EDGE, PLUS, EMPTY, EMPTY_OVER, RED = { 0.3, 0.38, 0.4, 0.9 }, { 0.3, 0.36, 0.38, 1 }, { 0.01, 0.025, 0.03, 0.45 }, { 0.03, 0.12, 0.14, 0.7 }, { 1, 0.12, 0.1, 1 }
local COLS, ROWS, MOST = 6, 5, 4
local pals, passives, byId, byName = nil, {}, {}, {}   -- byName: passives only
local found, sought = {}, ""   -- the Pals that match the search box
local WORKS = { { "Kindling", "Kindling", 0 }, { "Watering", "Watering", 1 }, { "Planting", "Planting", 2 }, { "GenerateElectricity", "Generating Electricity", 3 }, { "Handiwork", "Handiwork", 4 }, { "Gathering", "Gathering", 5 }, { "Lumbering", "Lumbering", 6 }, { "Mining", "Mining", 7 }, { "MedicineProduction", "Medicine Production", 8 }, { "Cooling", "Cooling", 10 }, { "Transporting", "Transporting", 11 }, { "Farming", "Farming", 12 } }   -- PalCalc's name, the game's, the number of the game's icon
for _, w in ipairs(WORKS) do local n = string.format("T_icon_palwork_%02d", w[3]); w.icon = "/Game/Pal/Texture/UI/InGame/" .. n .. "." .. n end
local work   -- the one the Pals are sorted by
local want = { gender = "any", slots = {}, surgery = true, wild = true }   -- kept when the menu closes, like the answer
local first, plans, plan, owned, waiting, note = 1, nil, nil, {}, nil, "Pick a Pal, then press Calculate"
local askedWith = {}   -- Wild and Surgery Table of the last question
local waitingFor   -- the saved path that is being calculated again
local ui   -- the widgets of the menu that is open now

local palpedia   -- opens the Palpedia at a Pal
local known, dex   -- reads which Pals are in the Palpedia; the last answer
function C.setup(t) palpedia, known = t.palpedia, t.known; say, ok, dir, pals_file, owns, stale = t.say, t.ok, t.dir, t.pals_file, t.owns, t.stale end
local CHIP = "/Game/Others/InventoryItemIcon/Texture/T_itemicon_Material_PalPassiveSkillChange.T_itemicon_Material_PalPassiveSkillChange"   -- the implant for the surgery table, shown when it is in the Key Items

local noPage = { PlantSlime_Flower = true }   -- Pals without a Palpedia page; main.lua adds the ones the game's own list does not have
local function readList()
  if pals then return end; local f = io.open(dir .. "breeding/pals.txt", "r"); if not f then error("no list of Pals") end
  pals = {}; for l in f:lines() do
    local kind, id, called, more = l:match("^(%a+)\t([^\t]*)\t([^\t]*)\t([^\r]*)"); local x = { id = id, name = called, icon = more }
    if kind == "pal" then local work; x.icon, x.no, work = more:match("^([^\t]*)\t?([^\t]*)\t?(.*)$"); if x.no == "" then x.no = nil end; x.work = {}; for k, n in work:gmatch("(%a+):(%d+)") do x.work[k] = tonumber(n) end; if id == "ChickenPal_Gold" then x.name, x.no = "Golden Chikipi", "3" elseif id == "PlantSlime_Flower" then x.name = "Flower Gumoss" end; x.order = #pals + 1; pals[#pals + 1] = x; byId[id] = x elseif kind == "passive" then x.icon, x.does, x.item = more:match("^([^\t]*)\t([^\t]*)\t?(.*)$"); passives[#passives + 1] = x; byId[id] = x; byName[called] = x end
  end; f:close()
end

-- drawing
local function color(c) return { R = c[1], G = c[2], B = c[3], A = c[4] or 1 } end
local function make(kind) local w = StaticConstructObject(StaticFindObject("/Script/UMG." .. kind), ui.tree); if not ok(w) then error("no " .. kind .. " made") end; return w end
local function put(panel, w, x, y, wide, high, left) local at = panel:AddChildToCanvas(w); at:SetAnchors(CENTER); at:SetAlignment({ X = left and 0 or 0.5, Y = 0.5 }); at:SetPosition({ X = x, Y = y }); if wide then at:SetAutoSize(false); at:SetSize({ X = wide, Y = high }) else at:SetAutoSize(true) end; return w end
local function box(panel, x, y, wide, high, c) local i = make("Image"); i:SetColorAndOpacity(color(c)); i:SetVisibility(3); return put(panel, i, x, y, wide, high) end
-- The Golden Chikipi comes from no pair, only from a special mutation. Chance per egg = mutation chance x 0.6 x 5 of 265 candidates, and the mutated child's rank must be 140 or lower, which two parents of rank 250 or lower always give.
-- The mutation chance is 1%, +2% from the cake (Cake04), +2% from DNA Modification. Numbers read from game 1.1; the rules are from PalCalc's research (docres/research/palworld-breeding).
-- shortcut: the numbers are written here, not read each time; look again when a game update changes breeding
local GOLDEN = "No pair makes the Golden Chikipi. It can only hatch from a mutated egg.\n\nWhere: put both parents in the Ancient Hatchery. The Breeding Farm cannot make it.\n\nParents: two of the strongest Pals, breeding rank 250 or lower, such as Jetragon, Frostallion, Necromus, Paladius or Lyleen.\n\nChance: about 1 in 8,800 eggs. With Extravagant Vegetable Cake and a Pal with DNA Modification at the base: about 1 in 1,800."
local function text(panel, words, x, y, size, c, left, wide, high)
  local t = make("TextBlock"); t:SetFont({ FontObject = ui.font.FontObject, TypefaceFontName = ui.font.TypefaceFontName, Size = size }); t:SetColorAndOpacity({ SpecifiedColor = color(c), ColorUseRule = 0 })
  t:SetJustification(left and 0 or 1); t:SetText(FText(words)); t:SetVisibility(3); if wide then t:SetAutoWrapText(true) end; return put(panel, t, x, y, wide, high, left)
end
local function picture(panel, x, y, size) local i = make("Image"); i:SetVisibility(3); return put(panel, i, x, y, size, size) end
local function show(i, pal)
  local path = pal and pal.icon; if not path then i:SetVisibility(1); return end
  local t = StaticFindObject(path); if not ok(t) then LoadAsset(path); t = StaticFindObject(path) end
  if ok(t) then i:SetBrushFromTexture(t, false); i:SetVisibility(3) else i:SetVisibility(1) end
end
local function button(x, y, wide, high, words, size, f, chosen)   -- a tile that notices the mouse; the click itself comes from C.click
  local b = { back = box(ui.panel, x, y, wide, high, CELL), f = f, chosen = chosen, x = x, y = y }; b.back:SetVisibility(0); if words then b.words = text(ui.panel, words, x, y, size, WHITE) end
  ui.buttons[#ui.buttons + 1] = b; return b
end
-- the grey triangles of the game's tabs (mission-sub-tabs-look.png), laid over a tile: its color shines through, so a chosen one is blue with triangles
local DARK, DARK_OVER, SHADES, NARROW = { 0.01, 0.015, 0.018, 0.8 }, { 0.16, 0.29, 0.31, 0.9 }, { 0.05, 0.1, 0.03, 0.075, 0.02, 0.085, 0.04 }, 0.6
local function triangles(panel, x, y, wide, high)   -- each row is a clipped panel, squeezed sideways, with turned squares sticking up from its lower edge
  local all, rows = {}, math.max(1, math.floor(high / 60 + 0.5)); local tall, w = high / rows, wide / NARROW
  for row = 1, rows do
    local c = make("CanvasPanel"); c:SetVisibility(3); c:SetClipping(1); put(panel, c, x, y - high / 2 + (row - 0.5) * tall, w, tall); c:SetRenderScale({ X = NARROW, Y = 1 }); all[row] = c
    for i = 0, math.ceil(w / tall / 2) do local a = SHADES[(i * 3 + row * 2) % #SHADES + 1]; box(c, -w / 2 + (i * 2 + row % 2) * tall, tall / 2, tall * 1.414, tall * 1.414, { 0.75, 0.88, 0.95, a }):SetRenderTransformAngle(45) end
  end
  return all
end
local function triButton(x, y, wide, high, words, size, f, chosen)
  local b = button(x, y, wide, high, nil, 0, f, chosen); b.cell, b.hover = DARK, DARK_OVER; b.tri = triangles(ui.panel, x, y, wide, high); if words then b.words = text(ui.panel, words, x, y, size, WHITE) end; return b
end
local CUT = 0.375   -- how much of the height the cut upper right corner of the game's tabs takes
local function cutTile(x, y, wide, high, c)   -- a tile without that corner: a big turned square whose edge runs along the cut, clipped to the tile
  local p, cut = make("CanvasPanel"), high * CUT; p:SetVisibility(3); p:SetClipping(1); put(ui.panel, p, x, y, wide, high)
  local fill = box(p, wide / 2 - cut / 2 - 318.2, cut / 2 - high / 2 + 318.2, 900, 900, c); fill:SetRenderTransformAngle(45); return p, fill
end
local function marks(b, x, y, wide, high, c)   -- the corner marks that come up around a tile under the mouse
  b.marks, b.out = b.marks or {}, {}; local long, thick = 13, 3; if high < 28 then long, thick = 6, 2 end; local back = (long - thick) / 2   -- short ones on a small button, or they touch
  for _, h in ipairs({ -1, 1 }) do for _, v in ipairs({ -1, 1 }) do local cx, cy = x + h * (wide / 2 + 3), y + v * (high / 2 + 3)
    for _, m in ipairs({ box(ui.panel, cx - h * back, cy, long, thick, c), box(ui.panel, cx, cy - v * back, thick, long, c) }) do m:SetVisibility(1); b.marks[#b.marks + 1] = m; b.out[#b.out + 1] = { m, h, v } end end end
end
-- like Drop and Discard in the game's inventory (new-look-1.png, new-look-2.png): see-through black, a light outline that turns blue under the mouse
local RIM, RIM_OVER = { 0.35, 0.45, 0.47, 0.6 }, { 0, 0.45, 1, 1 }
local function rimButton(x, y, wide, high, words, size, f, chosen, cut)   -- a chosen one keeps its blue outline; cut: without the upper right corner, like a tab
  local b = button(x, y, wide, high, nil, 0, f, chosen); b.cell, b.hover, b.rim = { 0.01, 0.015, 0.02, 0.45 }, { 0.02, 0.04, 0.06, 0.55 }, {}; b.open = b.hover; b.back:SetColorAndOpacity(color(b.cell))
  local function edge(...) b.rim[#b.rim + 1] = box(ui.panel, ...); return b.rim[#b.rim] end
  local c = cut and high * CUT or 0; if cut then b.back:SetRenderOpacity(0); local _, fill = cutTile(x, y, wide, high, b.cell); b.fill = fill; edge(x + wide / 2 - c / 2, y - high / 2 + c / 2, c * 1.414, 2, RIM):SetRenderTransformAngle(45) end
  edge(x - c / 2, y - high / 2, wide - c, 2, RIM); edge(x, y + high / 2, wide, 2, RIM); edge(x - wide / 2, y, 2, high, RIM); edge(x + wide / 2, y + c / 2, 2, high - c, RIM)
  b.words = text(ui.panel, words, x, y, size, WHITE); marks(b, x, y, wide, high, RIM_OVER); return b
end
local function present(b, on)   -- shows or hides a whole rim button
  if b.shown == on then return end; b.shown = on; b.back:SetVisibility(on and 0 or 1); b.words:SetVisibility(on and 3 or 1); for _, w in ipairs(b.rim) do w:SetVisibility(on and 3 or 1) end
  if on then b.marked = nil else for _, w in ipairs(b.marks) do w:SetVisibility(1) end end
end
-- the slanted lines of the name bar in the game's inventory (new-look-3.png), with its thin outline
local CARBON, CARBON_OVER = { 0.045, 0.062, 0.06, 0.85 }, { 0.09, 0.17, 0.19, 0.95 }
local function carbon(x, y, wide, high)
  local c = make("CanvasPanel"); c:SetVisibility(3); c:SetClipping(1); put(ui.panel, c, x, y, wide, high)
  for at = -(wide + high) / 2, (wide + high) / 2, 8 do box(c, at, 0, 2.5, high * 1.5, { 0.015, 0.022, 0.022, 0.55 }):SetRenderTransformAngle(45) end
  for _, v in ipairs({ -1, 1 }) do box(ui.panel, x, y + v * high / 2, wide, 1, { 0.4, 0.52, 0.52, 0.7 }); box(ui.panel, x + v * wide / 2, y, 1, high, { 0.4, 0.52, 0.52, 0.7 }) end
end
local function header(words, x, y, wide) box(ui.panel, x, y, wide, 32, CARBON); carbon(x, y, wide, 32); box(ui.panel, x - wide / 2 + 2, y, 4, 32, TEAL); return text(ui.panel, words, x - wide / 2 + 16, y, 17, TEAL, true) end
local function corners(x, y, wide, high) box(ui.panel, x, y, wide, high, PANEL); for _, b in ipairs({ -1, 1 }) do box(ui.panel, x, y + b * high / 2, wide, 1, { 0.35, 0.45, 0.47, 0.6 }) end; for _, a in ipairs({ -1, 1 }) do for _, b in ipairs({ -1, 1 }) do box(ui.panel, x + a * (wide / 2 - 8), y + b * high / 2, 16, 3, { 0.8, 0.9, 0.9 }) end end end

local function check(x, y, words, key)   -- a tile with a checkbox that turns want[key] on and off
  local ticks, b = {}, nil; local function set() for _, t in ipairs(ticks) do t:SetVisibility(want[key] and 3 or 1) end end
  b = button(x, y, 232, 30, nil, 0, function() want[key] = not want[key]; set() end); b.cell, b.hover = CARBON, CARBON_OVER; b.back:SetColorAndOpacity(color(CARBON)); carbon(x, y, 232, 30); text(ui.panel, words, x - 104, y, 14, WHITE, true)
  box(ui.panel, x + 96, y, 20, 20, { 0, 0.45, 1, 1 }); box(ui.panel, x + 96, y, 16, 16, { 0.01, 0.025, 0.035, 1 })
  for i, t in ipairs({ { -4, 2, 3, 7, -45 }, { 2, -1, 3, 13, 40 } }) do ticks[i] = box(ui.panel, x + 96 + t[1], y + t[2], t[3], t[4], { 0.2, 0.85, 1, 1 }); ticks[i]:SetRenderTransformAngle(t[5]) end; set()
end
-- the game's own passive tile: pattern, arrows, sparkles and shine. If it cannot be used, the drawn one stays
local TILE, gameLook = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/Pal/WBP_MainMenu_Pal_Skill_Passive", true
local TILE_WIDE = 250   -- as in the Palbox: its triangle picture ends there, a wider tile is plain color after it
local function gameTile(p, old, add)   -- old: the tile to use again; add puts a new one in its place. Gives back nothing when it did not work
  if not gameLook then return end; local w = old
  local good, e = pcall(function()
    if not ok(w) then
      local name = TILE .. ".WBP_MainMenu_Pal_Skill_Passive_C"; local class = StaticFindObject(name); if not ok(class) then LoadAsset(TILE); class = StaticFindObject(name) end
      local pc = (FindAllOf("PalPlayerController") or {})[1]; if not ok(class) or not ok(pc) then error("not found") end
      w = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(pc, class, pc); if not ok(w) then error("not made") end; add(w)
    end
    w:SetPassiveSkill(FName(p.id)); w:SetVisibility(3)
  end)
  if good then return w end; gameLook = false; if ok(w) then w:SetVisibility(1) end; say("calc: the game's passive tile cannot be used: " .. tostring(e))
end

-- left: what to breed
local function has(id) for i = 1, MOST do if want.slots[i] == id then return i end end end
local function chosen() local l = {}; for i = 1, MOST do if want.slots[i] then l[#l + 1] = want.slots[i] end end; return l end
local function rankLook(p)   -- bar, words, tile, tile under the mouse: like the game's own passives (surgery table)
  local rank = p and tonumber(p.icon) or 0
  if rank < 0 then return { 0.8, 0.08, 0.06 }, { 1, 0.35, 0.3 }, { 0.1, 0.015, 0.015, 0.9 }, { 0.25, 0.04, 0.04, 1 }
  elseif rank >= 4 then return { 0.1, 0.85, 0.7 }, { 0.45, 1, 0.88 }, { 0.01, 0.09, 0.085, 0.9 }, { 0.02, 0.22, 0.2, 1 }
  elseif rank >= 2 then return { 0.8, 0.65, 0 }, { 1, 0.65, 0.08 }, { 0.07, 0.055, 0.003, 0.9 }, { 0.2, 0.16, 0.01, 1 } end
  return { 0.6, 0.88, 0.92 }, WHITE, { 0.012, 0.02, 0.025, 0.9 }, { 0.05, 0.11, 0.13, 1 }
end
local function refresh()
  for i, t in ipairs(ui.slots) do local p = want.slots[i] and byId[want.slots[i]]; local bar, words, cell, over = rankLook(p)
    local game = p and gameTile(p, t.game, function(w) put(ui.panel, w, t.x, t.y, 230, 36) end); if game then t.game = game elseif ok(t.game) then t.game:SetVisibility(1) end
    t.words:SetText(FText(p and p.name or "")); t.words:SetColorAndOpacity({ SpecifiedColor = color(words), ColorUseRule = 0 }); t.bar:SetColorAndOpacity(color(bar)); for _, w in ipairs({ t.words, t.bar }) do w:SetVisibility(p and not game and 3 or 1) end
    for _, w in ipairs(t.plus) do w:SetVisibility(p and 1 or 3) end; for _, w in ipairs(t.edge) do w:SetVisibility(game and 1 or 3) end
    t.cell = p and cell or EMPTY; t.hover = p and over or EMPTY_OVER; t.look = nil end
  ui.count:SetText(FText(#chosen() .. " of " .. MOST)); if not ui.cells then return end
  for i, c in ipairs(ui.cells) do local p = found[first + i - 1]; c.pal = p; show(c.icon, p); present(c, p ~= nil); c.level:SetText(FText(p and work and "Lv " .. p.work[work[1]] or "")); if p then c.icon:SetColorAndOpacity(color((not dex or dex[p.id:lower()]) and WHITE or { 0.09, 0.1, 0.11, 0.85 })) end end   -- dark: not in the Palpedia yet
  local from, to; for i = first, math.min(#found, first + COLS * ROWS - 1) do local no = found[i].no; from = from or no; to = no or to end
  ui.range:SetText(FText((work or sought:find("%S")) and (#found == 0 and "None" or #found) .. " found" or from and "No. " .. from .. " to No. " .. to or "No number"))
  ui.target:SetText(FText(want.pal and byId[want.pal].name or "none yet"))
end
local function turn(by) first = first + by; if first > #found then first = 1 elseif first < 1 then first = math.floor(math.max(0, #found - 1) / (COLS * ROWS)) * COLS * ROWS + 1 end; refresh() end
local function search(words)   -- by Palpedia number (34, 034, #34, 12b), or by name: what begins with it comes first, then the rest
  sought = words; words = words:lower():match("^%s*(.-)%s*$"); found = {}; local rest = {}; local no, b = words:match("^#?0*(%d+)(b?)$")
  for _, p in ipairs(pals) do
    if no then local n = p.no and p.no:lower() or ""; if n == no .. b or n == no .. "b" then found[#found + 1] = p elseif b == "" and n:sub(1, #no) == no then rest[#rest + 1] = p end
    else local at = p.name:lower():find(words, 1, true); if at == 1 then found[#found + 1] = p elseif at then rest[#rest + 1] = p end end
  end
  for _, p in ipairs(rest) do found[#found + 1] = p end; first = 1
  if work then local able, k = {}, work[1]; for _, p in ipairs(found) do if p.work[k] then able[#able + 1] = p end end; table.sort(able, function(a, b) if a.work[k] ~= b.work[k] then return a.work[k] > b.work[k] end; return a.order < b.order end); found = able end   -- the highest level first
end
local function searchBox(panel, hint, start, x, y, wide, high)
  box(panel, x, y, wide, high, { 0.01, 0.025, 0.035, 0.9 }); box(panel, x, y + high / 2, wide, 2, { 0.35, 0.6, 0.68, 0.8 })
  local font, white, t = { FontObject = ui.font.FontObject, TypefaceFontName = ui.font.TypefaceFontName, Size = 16 }, { SpecifiedColor = color(WHITE), ColorUseRule = 0 }, nil
  local good, e = pcall(function()   -- the game's own text box: in the engine's plain one, Backspace also closed the menu (2026-12-26). The style is set before it is drawn
    t = StaticConstructObject(StaticFindObject("/Script/Pal.PalEditableTextBox"), ui.tree); if not ok(t) then error("not made") end
    local s = t.WidgetStyle; s.TextStyle.Font = font; s.TextStyle.ColorAndOpacity = white; s.ForegroundColor = white; s.FocusedForegroundColor = white; s.BackgroundColor = { SpecifiedColor = color({ 0, 0, 0, 0 }), ColorUseRule = 0 }
  end)
  if not good then say("calc: plain text box used: " .. tostring(e)); t = make("EditableText"); local s = t.WidgetStyle; s.Font = font; s.ColorAndOpacity = white end
  t:SetHintText(FText(hint)); t:SetText(FText(start)); t:SetVisibility(0); return put(panel, t, x - 18, y, wide - 60, high + 4)   -- less height cuts the tails off p, g and y
end
local function showClear() present(ui.clear, sought ~= "") end   -- the X is there only when there is something to clear

-- the drop-down list of passives, over the Pal pictures and right above the slots
local DROP_Y, DROP_HIGH, ROW = -56, 520, 38
local function corner(panel, w, x, y, wide, high) local at = panel:AddChildToCanvas(w); at:SetAutoSize(false); at:SetPosition({ X = x, Y = y }); at:SetSize({ X = wide, Y = high }); return w end   -- counted from the top left
local function filter(words)
  local d = ui.drop; d.sought = words; words = words:lower():match("^%s*(.-)%s*$"); local n = 0
  for _, t in ipairs(d.rows) do
    if t.chip then t.chip:SetVisibility(1) end; local fits; if t.passive then fits = t.passive.name:lower():find(words, 1, true) and not has(t.passive.id) else fits = want.slots[d.slot] and words == "" end; t.shown = fits
    for _, w in ipairs(t.parts) do w:SetVisibility(fits and (w == t.back and 0 or t.game and 1 or 3) or 1) end; if t.game then t.game:SetVisibility(fits and 3 or 1) end
    if fits then for _, w in ipairs(t.parts) do local p = t.at[w]; w.Slot:SetPosition({ X = p[1], Y = p[2] + n * ROW }) end; t.y = n * ROW; n = n + 1; if t.game then t.game.Slot:SetPosition({ X = 0, Y = t.y }) end
      if t.passive and (t.passive.owned or t.passive.item == "table") then if not t.chip then local i = make("Image"); show(i, { icon = CHIP }); t.chip = corner(d.inner, i, TILE_WIDE + 6, 0, 32, 32) end; t.chip.Slot:SetPosition({ X = TILE_WIDE + 6, Y = t.y + 1 }); t.chip:SetVisibility(3) end end
  end
  d.none:SetVisibility(n == 0 and 3 or 1)
end
local function dressRows()   -- the game's tiles come a few at a time: making one is slow
  local n = 0; for _, t in ipairs(ui.drop.rows) do if n == 4 or not gameLook then return end
    if t.shown and t.passive and not t.game then n = n + 1; t.game = gameTile(t.passive, nil, function(w) corner(ui.drop.inner, w, 0, t.y, TILE_WIDE, 34) end); if t.game then for _, w in ipairs(t.parts) do if w ~= t.back then w:SetVisibility(1) end end end end end
end
local function info(p, x, y)   -- what a passive does, beside it: x is the left edge, y the middle of the passive
  if ui.told == p and (not p or ui.toldY == y) then return end; ui.told, ui.toldY = p, y; local d = ui.info
  if not p then if d then d.panel:SetVisibility(1) end; return end
  if not d then
    d = { panel = make("CanvasPanel") }; local at = ui.panel:AddChildToCanvas(d.panel); at:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); at:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 }); at:SetZOrder(100)
    d.back = box(d.panel, 0, 0, 10, 10, { 0.006, 0.016, 0.02, 0.97 }); d.head = box(d.panel, 0, 0, 10, 10, { 0.09, 0.11, 0.12, 1 }); d.bar = box(d.panel, 0, 0, 5, 34, { 0.6, 0.88, 0.92 }); d.name = text(d.panel, "", 0, 0, 17, WHITE, true); d.words = text(d.panel, "", 0, 0, 15, { 0.75, 0.85, 0.88 }, true, 400, 20); ui.info = d
  end
  local does = p.does .. (p.owned and " | Surgery table: you have the implant" or p.item == "table" and " | Surgery table: no implant needed" or p.item ~= "" and " | Surgery table: implant not bought yet" or ""); local lines = 0; for l in (does .. " | "):gmatch("(.-) | ") do lines = lines + math.max(1, math.ceil(#l / 44)) end
  local high = 34 + 20 + lines * 25; local top = math.min(y - 17, 400 - high)
  local function to(w, wx, wy, wide, tall) w.Slot:SetPosition({ X = wx, Y = wy }); if wide then w.Slot:SetSize({ X = wide, Y = tall }) end end
  to(d.back, x + 220, top + high / 2, 440, high); to(d.head, x + 220, top + 17, 440, 34); to(d.bar, x + 2, top + 17, 5, 34); to(d.name, x + 18, top + 17); to(d.words, x + 18, top + 44 + lines * 12.5, 410, lines * 25)
  d.name:SetText(FText(p.name)); d.words:SetText(FText((does:gsub(" | ", "\n")))); d.panel:SetVisibility(4)
end
local function readImplants()   -- bought ones are in the Key Items; "table" comes with the surgery table
  local good, e = pcall(function() local n = 0; for _, p in ipairs(passives) do p.owned = p.item ~= "" and p.item ~= "table" and owns(p.item); if p.owned then n = n + 1 end end; if ui.implants ~= n then ui.implants = n; say("calc: implants in the Key Items: " .. n) end end); if not good then say("calc: implants not read: " .. tostring(e)) end
end
local function closeDrop() if ui.drop and ui.drop.slot then ui.drop.slot = nil; ui.drop.panel:SetVisibility(1) end end
local function makeDrop()
  local d = { panel = make("CanvasPanel"), rows = {}, sought = "" }; d.panel:SetVisibility(4)
  local at = ui.panel:AddChildToCanvas(d.panel); at:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); at:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 })
  box(d.panel, -565, DROP_Y, 328, DROP_HIGH + 4, { 0.12, 0.55, 0.62, 1 }); d.back = box(d.panel, -565, DROP_Y, 324, DROP_HIGH, { 0.006, 0.02, 0.026, 1 }); d.back:SetVisibility(0)
  d.search = searchBox(d.panel, "Search for a passive", "", -565, DROP_Y - DROP_HIGH / 2 + 24, 304, 36); d.none = text(d.panel, "No passive with that name", -565, DROP_Y, 16, GREY)
  local list, inner = make("ScrollBox"), make("CanvasPanel"); list:SetVisibility(0); inner:SetVisibility(4); put(d.panel, list, -565, DROP_Y + 22, 304, DROP_HIGH - 60); list:AddChild(inner); d.list = list; d.inner = inner
  local function row(p, words)
    local bar, shade, cell, over = rankLook(p); local t = { passive = p, parts = {}, at = {}, cell = cell, hover = over }
    local function part(w, x, y, wide, high) corner(inner, w, x, y, wide, high); t.parts[#t.parts + 1] = w; t.at[w] = { x, y }; return w end
    local function plain(x, y, wide, high, c) local i = make("Image"); i:SetColorAndOpacity(color(c)); return part(i, x, y, wide, high) end
    plain(0, 0, TILE_WIDE, 34, { bar[1] * 0.4, bar[2] * 0.4, bar[3] * 0.4, 0.8 }); t.back = plain(1, 1, TILE_WIDE - 2, 32, cell); plain(0, 0, 5, 34, bar)
    local l = make("TextBlock"); l:SetFont({ FontObject = ui.font.FontObject, TypefaceFontName = ui.font.TypefaceFontName, Size = 15 }); l:SetColorAndOpacity({ SpecifiedColor = color(shade), ColorUseRule = 0 }); l:SetText(FText(words)); part(l, 16, 5, TILE_WIDE - 20, 26)
    t.f = function() want.slots[d.slot] = p and p.id or nil; closeDrop(); refresh() end; d.rows[#d.rows + 1] = t
  end
  row(nil, "Remove this passive"); for _, p in ipairs(passives) do row(p, p.name) end; ui.drop = d
end
local function openDrop(slot)
  if not ui.drop then makeDrop() end; local d = ui.drop; if d.slot == slot then closeDrop(); return end
  readImplants(); d.slot = slot; d.search:SetText(FText("")); filter(""); d.panel:SetVisibility(4); pcall(function() d.search:SetKeyboardFocus() end)
end

-- the answer
local function place(s) local pg, slot = tostring(s):match("^(%d+),(%d+)$"); if not pg then return "Palbox" end; slot = tonumber(slot); pg = tonumber(pg); if pg >= 1000 then return (pg >= 2000 and "Base" or "Party") .. ", spot " .. slot + 1 end; return string.format("Box %d, row %d, spot %d", pg + 1, slot // 6 + 1, slot % 6 + 1) end
local function cells(l) local c = {}; for x in (l:gsub("\r", "") .. "\t"):gmatch("([^\t]*)\t") do c[#c + 1] = x end; return c end
local function read(f)   -- each "plan" line starts a path, its nodes follow
  local got = { plans = {} }
  for l in f:lines() do
    local c = cells(l); local p = got.plans[#got.plans]
    if c[1] == "error" then got.error = c[2] elseif c[1] == "note" then got.note = c[2] elseif c[1] == "pairings" then got.from = c[2] elseif c[1] == "none" then got.none = true elseif c[1] == "plan" then got.plans[#got.plans + 1] = { minutes = tonumber(c[2]), nodes = {} }
    elseif c[1] == "node" and p then local n = { child = tonumber(c[3]), kind = c[4], id = c[5], name = c[6], gender = c[7], at = c[8], passives = c[9], eggs = tonumber(c[10]), nick = c[11], other = c[12], parents = {} }
      p.nodes[tonumber(c[2])] = n; if n.child > 0 then local k = p.nodes[n.child]; k.parents[#k.parents + 1] = n end end
  end
  f:close(); return got
end
local function readOwned()   -- the details of the player's own Pals, by "page,slot"
  owned = {}; local path = pals_file(); local f = path and io.open(path, "r"); if not f then return end; for l in f:lines() do local c = cells(l); if c[3] then owned[c[2] .. "," .. c[3]] = c end end; f:close()
end
local function gold(n) return (tostring(n or 0):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")) .. " gold" end
local function many(n, one, more) return n .. " " .. (n == 1 and one or more) end
local function time(m) if m < 60 then return m .. " min" end; return m // 60 .. " h " .. m % 60 .. " min" end
local function wire(x, y, wide, high) box(ui.drawn, x, y, wide, high, { 0.35, 0.6, 0.68, 0.8 }) end
local ORANGE = { 1, 0.65, 0.08 }
local function offset(w) return tonumber((w:GetScrollOffset())) or 0 end
local function drawTree(root, room)   -- room: kept free below it. A tree with too many steps for the page scrolls
  local deepest, leaves = 0, 0
  local function measure(n, d) n.d = d; deepest = math.max(deepest, d); if #n.parents == 0 then leaves = leaves + 1; n.x = leaves else for _, p in ipairs(n.parents) do measure(p, d + 1) end; n.x = (n.parents[1].x + n.parents[#n.parents].x) / 2 end end
  measure(root, 0)
  local view = 660 - (room or 0); local high = deepest == 0 and 0 or math.min(150, (view - 205) / deepest); local from, page, scroll = -205, ui.drawn, nil; ui.treeBox = nil
  if deepest > 0 and high < 125 then
    high = 150; local tall = 205 + deepest * high; scroll = make("ScrollBox"); scroll:SetVisibility(0); put(page, scroll, 0, view / 2 - 315, 604, view)
    local size, inner = make("SizeBox"), make("CanvasPanel"); size:SetVisibility(4); inner:SetVisibility(4); size:SetHeightOverride(tall); scroll:AddChild(size); size:AddChild(inner); ui.drawn = inner; ui.treeBox = scroll; from = 110 - tall / 2
  end
  local wide = math.min(190, (scroll and 580 or 620) / leaves); local size = math.max(26, math.min(68, wide - 12, high == 0 and 68 or high - 44))
  local function at(n) return (n.x - (leaves + 1) / 2) * wide, from + n.d * high end
  local words = math.max(9, math.min(14, math.floor(wide / 9)))
  local function lines(n) local x, y = at(n); if n ~= root then y = y + size / 2 + 15 + words * 2.4 end   -- starts below the words under the picture
    for _, p in ipairs(n.parents) do local px, py = at(p); local mid = n == root and (y + py) / 2 - 4 or math.min(y + 8, (y + py - size / 2) / 2); wire(x, (y + mid) / 2, 3, mid - y); wire((x + px) / 2, mid, math.abs(px - x) + 3, 3); wire(px, (mid + py) / 2, 3, py - mid); lines(p) end end
  local good, e = pcall(lines, root); if not good then ui.drawn = page; error(e) end
  local function node(n)
    local x, y = at(n); local back; local top = n == root; local s = top and math.max(size, 72) or size
    if top then local d = box(ui.drawn, x, y, 118, 118, { 0.35, 0.6, 0.68, 1 }); d:SetRenderTransformAngle(45); d = box(ui.drawn, x, y, 112, 112, { 0.02, 0.05, 0.065, 1 }); d:SetRenderTransformAngle(45); back = d
    else local own = n.kind == "owned" or n.kind == "either"; box(ui.drawn, x, y, s + 6, s + 6, own and BLUE or { 0.25, 0.33, 0.36, 1 }); back = box(ui.drawn, x, y, s, s, { 0.03, 0.07, 0.09, 1 }) end; back:SetVisibility(0); ui.nodes[#ui.nodes + 1] = { back = back, n = n, x = x, y = y - from - 205, s = s, scroll = scroll }
    show(picture(ui.drawn, x, y, s), byId[n.id])
    if not top then text(ui.drawn, n.name, x, y + s / 2 + 13, words, WHITE); text(ui.drawn, n.kind == "wild" and "Wild" or n.kind == "bred" and "Bred" or n.kind == "surgery" and "Surgery" or n.kind == "gone" and "Gone" or place(n.at):match("^[^,]+"), x, y + s / 2 + 15 + words * 1.4, math.max(8, words - 2), n.kind == "wild" and { 0.5, 0.85, 0.45 } or (n.kind == "bred" or n.kind == "surgery") and GREY or n.kind == "gone" and ORANGE or { 0.35, 0.65, 1 }) end
    for _, p in ipairs(n.parents) do node(p) end
  end
  local good, e = pcall(node, root); ui.drawn = page; if not good then error(e) end
end
local function fit(words, size, room) return math.max(8, math.min(size, math.floor(room / (#words * 0.65)))) end   -- a letter is about 0.65 of the font size wide: longer words get a smaller font
local function surgeryWords(t)   -- "A in place of B, C in place of D": the first line of the step, and the second
  local new, old = {}, {}; for x in (t.passives .. ", "):gmatch("(.-), ") do local a, b = x:match("^(.-) in place of (.+)$"); new[#new + 1] = a or x; old[#old + 1] = b end
  if #new == 1 then return "Surgery Table: " .. new[1], old[1] and "replaces " .. old[1] or "" end
  return "Surgery Table: " .. #new .. " passives", table.concat(new, ", ")
end
-- what pairings.lua wrote about the Pals: rank, males in %, whether they are in the wild, the slab of their raid
local facts; local function fact(id)
  if not facts then local l, wild = {}, 0; local f = io.open(dir .. "breeding/pairings.tsv", "r"); if not f then return {} end
    local function at(x) x = x:lower(); if not l[x] then l[x] = {} end; return l[x] end
    for s in f:lines() do local c = {}; for x in (s:gsub("\r", "") .. "\t"):gmatch("([^\t]*)\t") do c[#c + 1] = x end
      if c[1] == "pal" then local p = at(c[2]); p.rank, p.male, p.never = tonumber(c[4]), tonumber(c[8]), c[6] == "1" elseif c[1] == "pair" then at(c[6]).pair = true elseif c[1] == "wild" then at(c[2]).wild = true; wild = wild + 1 elseif c[1] == "raid" then at(c[2]).raid = c[3] end end
    f:close(); facts = l; if wild < 100 then for _, p in pairs(l) do p.wild = true end end end   -- without that part of the list nothing is said about it
  return facts[id:lower()] or {}
end
local ONLY = {   -- neither wild nor from a raid; from the Palworld wiki (game 1.1)
  WorldTreeDragon = "No pair makes Astralym. It hatches from the Astralym Egg, the reward of the side mission The End of the World.",
  KingWhale = "No pair makes Panthalus. Catch it in its boss fight on the Deserted Islet; the Echoing Flute opens the way in." }
local function noWay(p)   -- why there is no path
  if p.id == "ChickenPal_Gold" then return GOLDEN end; if ONLY[p.id] then return ONLY[p.id] end; local f = fact(p.id); if f.wild or not f.rank then return "No way to breed this one from your Pals" end
  if f.raid then return p.name .. " is not in the wild. Summon it with " .. f.raid .. " and beat it: it drops its egg" end
  return p.name .. " is not in the game's list of wild Pals, and " .. (f.never and not f.pair and "no pair makes it" or "your Pals cannot breed it yet")
end
local function card(k)   -- the pop-up beside a Pal of the tree: everything needed to find it, or to get it
  if ui.carded == k then return end; ui.carded = k; ui.card:ClearChildren(); if not k then return end
  local n, items, high = k.n, {}, 8
  local function add(tall, f) items[#items + 1] = { high, f }; high = high + tall end
  local function line(words, size, c) add(24, function(x, y) text(ui.card, words, x + 15, y + 12, size, c, true) end) end
  local function tile(words, p) add(33, function(x, y)
    if p and words == p.name and gameTile(p, nil, function(w) put(ui.card, w, x + 15 + TILE_WIDE / 2, y + 16, TILE_WIDE, 30) end) then return end
    local bar, shade, cell = rankLook(p); box(ui.card, x + 15 + TILE_WIDE / 2, y + 16, TILE_WIDE, 30, { cell[1], cell[2], cell[3], 1 }); box(ui.card, x + 17, y + 16, 5, 30, bar); text(ui.card, words, x + 28, y + 16, 14, shade, true)
  end) end
  local function mine(at)
    local c = owned[at]; if not c then line(place(at), 14, GREY); return end
    line("Level " .. c[6] .. ", " .. (c[5] == "1" and "male" or "female") .. ((c[15] or "") ~= "" and ', "' .. c[15] .. '"' or ""), 14, WHITE); line(place(at), 14, { 0.35, 0.65, 1 }); add(24, function(x, y) for i, v in ipairs({ { "HP ", c[8] }, { "Attack ", c[10] }, { "Defense ", c[11] } }) do local iv = tonumber(v[2]) or 0; text(ui.card, v[1] .. v[2], x + ({ 15, 92, 192 })[i], y + 12, 14, iv >= 100 and { 1, 0.72, 0.1 } or iv >= 70 and { 0.35, 0.85, 0.4 } or GREY, true) end end)
    local some; for id in c[12]:gmatch("[^,]+") do some = true; tile(byId[id] and byId[id].name or id, byId[id]) end; if not some then line("No passives", 14, GREY) end
  end
  add(30, function(x, y) text(ui.card, n.name, x + 15, y + 14, 17, WHITE, true) end)
  if n.kind == "owned" then mine(n.at) elseif n.kind == "either" then line("Either one will do", 14, GREY); mine(n.at); add(8, function() end); mine(n.other)
  else
    if n.kind == "wild" then line("Catch a wild one", 14, { 0.5, 0.85, 0.45 }) elseif n.kind == "gone" then line("No longer in your Palbox", 14, ORANGE) elseif n.kind == "surgery" then line("At the surgery table, " .. gold(n.eggs), 14, GREY)
    else line("Bred from " .. n.parents[1].name, 14, GREY); line("and " .. n.parents[2].name, 14, GREY); line("About " .. many(n.eggs or 1, "egg", "eggs"), 14, TEAL)
      local m = fact(n.id).male; if m and m ~= 50 then line("Male " .. m .. "%, female " .. 100 - m .. "%", 14, GREY) end; line("1 in 20 eggs is an Alpha", 14, GREY)   -- Combi_BossPalRate 0.05
      local a, b = fact(n.parents[1].id).rank, fact(n.parents[2].id).rank; if a and b and a <= 250 and b <= 250 then line("Ancient Hatchery: a random Alpha in", 14, { 1, 0.72, 0.1 }); line("1 of 170 eggs, with bonuses 1 of 33", 14, { 1, 0.72, 0.1 }) end end   -- the special mutation, see GOLDEN
    if n.passives == "" then line("No passives needed", 14, GREY) else for words in (n.passives .. ", "):gmatch("(.-), ") do local new, old = words:match("^(.-) in place of (.+)$"); tile(new or words, byName[new or words]); if old then line("replaces " .. old, 13, GREY) end end end
  end
  high = high + 6; local x, top = k.x + k.s / 2 + 16, math.max(-370, math.min(k.y - (k.scroll and ok(k.scroll) and offset(k.scroll) or 0) - 40, 400 - high))
  box(ui.card, x + 165, top + high / 2, 332, high + 2, { 0.12, 0.3, 0.34, 1 }); box(ui.card, x + 165, top + high / 2, 330, high, { 0.006, 0.016, 0.02, 1 }); box(ui.card, x + 165, top, 330, 2, TEAL); for _, i in ipairs(items) do i[2](x, top + i[1]) end
end
local asked = {}   -- asked: the names of the passives of the last Calculate
local function showWork() show(ui.work.icon, work); ui.work.words:SetText(FText(work and "" or "Sort")) end   -- only the icon of the skill they are sorted by
local function openWork()   -- the list of work skills, below its button
  if not ui.works then
    local d = { panel = make("CanvasPanel"), items = {} }; local at = ui.panel:AddChildToCanvas(d.panel); at:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); at:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 }); at:SetZOrder(100)
    local panel, buttons, high = ui.panel, ui.buttons, (#WORKS + 1) * 31 + 8; ui.panel, ui.buttons = d.panel, d.items
    local good, e = pcall(function()
      box(ui.panel, -465, -270 + high / 2, 274, high + 4, { 0.12, 0.55, 0.62, 1 }); d.back = box(ui.panel, -465, -270 + high / 2, 270, high, { 0.006, 0.02, 0.026, 1 }); d.back:SetVisibility(0)
      for i = 0, #WORKS do local w, y = WORKS[i], -250.5 + i * 31; local t = button(-465, y, 262, 29, nil, 0, function() work = w; showWork(); search(sought); refresh() end, function() return work == w end); t.cell = { 0, 0, 0, 0 }; t.back:SetColorAndOpacity(color(t.cell))
        if w then show(picture(ui.panel, -578, y, 24), w) else for _, v in ipairs({ -1, 1 }) do box(ui.panel, -578 + v * 3.5, y, 3, 19, TEAL):SetRenderTransformAngle(12); box(ui.panel, -578 - v * 0.8, y + v * 3.5, 18, 3, TEAL) end end;   -- a thick, leaning #
        text(ui.panel, w and w[2] or "Pal No.", -556, y, 14, WHITE, true) end end)
    ui.panel, ui.buttons = panel, buttons; if not good then error(e) end; ui.works = d
  end
  ui.works.open = true; ui.works.panel:SetVisibility(4)
end
local function wishes()   -- gender, passives, Surgery Table and Wild: in the calculator, and in the window that edits a saved path
  ui.slots = {}
  for i, g in ipairs({ "any", "male", "female" }) do rimButton(-565 + (i - 2) * 156, 152, 150, 30, ({ "Any gender", "Male", "Female" })[i], 14, function() want.gender = g end, function() return want.gender == g end, true) end
  header("Passives", -565, 194, 470); ui.count = text(ui.panel, "", -340, 194, 14, GREY); ui.count.Slot:SetAlignment({ X = 1, Y = 0.5 })
  for i = 1, MOST do   -- blank with a + until a passive is chosen
    local x, y = -565 + ((i - 1) % 2 * 2 - 1) * 119, 236 + (i - 1) // 2 * 44; local t = button(x, y, 230, 36, "", 14, function() openDrop(i) end)
    t.bar = box(ui.panel, x - 113, y, 5, 36, WHITE); t.plus = { box(ui.panel, x, y, 14, 3, PLUS), box(ui.panel, x, y, 3, 14, PLUS) }
    t.edge = { box(ui.panel, x, y - 18, 231, 1, EDGE), box(ui.panel, x, y + 18, 231, 1, EDGE), box(ui.panel, x - 115, y, 1, 36, EDGE), box(ui.panel, x + 115, y, 1, 36, EDGE) }; marks(t, x, y, 230, 36, RIM_OVER); ui.slots[i] = t
  end
  check(-684, 328, "Surgery Table", "surgery"); check(-446, 328, "Wild", "wild")
end
local function gives(n, name)   -- a surgery step only names what it adds
  for x in ((n.passives or "") .. ", "):gmatch("(.-), ") do if x == name or x:find(name .. " in place of ", 1, true) == 1 then return true end end
  return n.kind == "surgery" and n.parents[1] ~= nil and gives(n.parents[1], name)
end
local function missing(p) local l = {}; if plans.note and p.nodes[1] then for _, name in ipairs(asked) do if not gives(p.nodes[1], name) then l[#l + 1] = name end end end; return l end
local function drawPaths()
  for i, b in ipairs(ui.picks) do local p = plans and not waiting and plans[i]; b.back:SetVisibility(p and 0 or 1); for _, t in ipairs(b.tri) do t:SetVisibility(p and 3 or 1) end
    if p then
      local bred, wild, cost, starts = 0, 0, 0, 0; local left, right, top = b.x - 232, b.x + 232, b.y - 20
      for _, n in ipairs(p.nodes) do if n.kind == "wild" then wild = wild + 1 elseif n.kind == "bred" then bred = bred + 1 elseif n.kind == "surgery" then cost = cost + (n.eggs or 0) end
        if #n.parents == 0 then starts = starts + 1; if starts <= 9 then show(picture(ui.drawn, left + 19 + (starts - 1) * 42, b.y + 11, 38), byId[n.id]) end end end
      if wild > 0 then local w = text(ui.drawn, "WILD", right, b.y + 10, 22, { 0.5, 0.85, 0.45 }); w.Slot:SetAlignment({ X = 1, Y = 0.5 }) end
      local says = {}; if bred > 0 then says[1] = many(bred, "breeding", "breedings") end; if wild > 0 then says[#says + 1] = many(wild, "wild Pal", "wild Pals") end; if cost > 0 then says[#says + 1] = gold(cost) end; local lost = missing(p)
      text(ui.drawn, "Path " .. i, left, top, 15, TEAL, true); local t = text(ui.drawn, time(p.minutes), right, top, 15, WHITE); t.Slot:SetAlignment({ X = 1, Y = 0.5 })
      local under = #lost > 2 and "Missing " .. #lost .. " passives" or #lost > 0 and "Missing " .. table.concat(lost, ", ") or #says == 0 and "You already have this one" or table.concat(says, ", "); text(ui.drawn, under, left + (i > 9 and 88 or 72), top, fit(under, 13, 285), #lost > 0 and ORANGE or { 0.65, 0.72, 0.75 }, true)
    end end
end
local function ask(pal, gender, ids, wild, surgery, s)   -- s: the saved path the answer is for, none for the calculator itself
  local adds = {}; if surgery then readImplants(); for _, id in ipairs(ids) do local p = byId[id]; if p.owned or p.item == "table" then adds[#adds + 1] = id end end end
  local here = dir .. "breeding/"; os.remove(here .. "answer.tsv")
  local f = io.open(here .. "request.txt", "w"); if not f then error("cannot write the request") end
  f:write(table.concat({ "solve", pals_file(), here .. "answer.tsv", pal, gender, table.concat(ids, ","), table.concat(adds, ","), wild and "wild" or "nowild" }, "\n"), "\n"); f:close()
  local start, why = package.loadlib(here .. "starter.dll", "start"); if not start then say("calc: " .. tostring(why)); return false end
  start(); waiting = 0; waitingFor = s; say("calc: asked for " .. pal .. " " .. gender .. " " .. table.concat(ids, ",")); return true
end
-- saved paths: a tree the player keeps. Each time it is shown, it is compared with the list of Pals: what is owned by now needs no more breeding or catching
local saved, savedUi, picked, listText
local ROWCOLS = { "kind", "id", "name", "gender", "at", "passives", "eggs", "nick", "other", "mine", "mine2" }
local function world() return (pals_file() or ""):match("([^/\\]+)%.tsv$") or "" end
local function readSaved()
  saved = {}; local f = io.open(dir .. "data/saved-paths.tsv", "r"); if not f then return end
  for l in f:lines() do local c = cells(l); local s = saved[#saved]
    if c[1] == "path" then s = { when = tonumber(c[2]) or 0, world = c[3], minutes = tonumber(c[4]) or 0, asked = {}, had = {}, nodes = {}, title = c[7] or "", wild = c[8] == "1", surgery = c[9] ~= "0" }; for x in c[5]:gmatch("[^|]+") do s.asked[#s.asked + 1] = x end; for x in c[6]:gmatch("[^,]+") do s.had[x] = true end; saved[#saved + 1] = s
    elseif c[1] == "node" and s then local n = { child = tonumber(c[3]), parents = {} }; for i, k in ipairs(ROWCOLS) do n[k] = c[i + 3] or "" end; n.eggs = tonumber(n.eggs); s.nodes[tonumber(c[2])] = n; if n.child > 0 then local k = s.nodes[n.child]; k.parents[#k.parents + 1] = n end end end
  f:close(); for _, s in ipairs(saved) do for _, n in ipairs(s.nodes) do s.wild = s.wild or n.kind == "wild" end end
end
local function row(i, n) local l = { "node", i, n.child }; for _, k in ipairs(ROWCOLS) do l[#l + 1] = tostring(n[k] or "") end; return table.concat(l, "\t") end
local function writeSaved()
  local l = {}; for _, s in ipairs(saved) do local had = {}; for id in pairs(s.had) do had[#had + 1] = id end; l[#l + 1] = table.concat({ "path", s.when, s.world, s.minutes, table.concat(s.asked, "|"), table.concat(had, ","), s.title, s.wild and 1 or 0, s.surgery and 1 or 0 }, "\t"); for i, n in ipairs(s.nodes) do l[#l + 1] = row(i, n) end end
  local path = dir .. "data/saved-paths.tsv"; local f, e = io.open(path .. ".new", "w"); if not f then error("cannot write the saved paths: " .. tostring(e)) end
  f:write(table.concat(l, "\n"), "\n"); f:close(); os.remove(path); assert(os.rename(path .. ".new", path))
end
local function sign(nodes, names) local l = { table.concat(names, "|") }; for _, n in ipairs(nodes) do l[#l + 1] = n.child .. n.kind .. n.id .. n.gender .. n.at end; return table.concat(l, ";") end
local function isSaved(p) if not saved then readSaved() end; local k = sign(p.nodes, asked); for _, s in ipairs(saved) do if s.world == world() and sign(s.nodes, s.asked) == k then return true end end; return false end
local function species(id) return (id:lower():gsub("^boss_", "")) end
local function had(s, nodes, root)   -- Pals the player has already do not stand in for a step: the calculator knew them and chose to breed or catch. Only one that comes later does
  local steps = {}; for i, n in ipairs(nodes) do if (i > 1 or root) and n.kind ~= "owned" and n.kind ~= "either" then steps[species(n.id)] = true end end; if root then steps[species(nodes[1].id)] = true else steps[species(nodes[1].id)] = nil end
  for _, c in pairs(owned) do if steps[species(c[4])] then s.had[c[1]] = true end end
end
local function savePath()
  if not plan or waiting or isSaved(plan) then return end; readOwned()
  local s = { when = os.time(), world = world(), minutes = plan.minutes, asked = asked, had = {}, nodes = {}, title = "", wild = askedWith.wild, surgery = askedWith.surgery }
  had(s, plan.nodes, true)
  for i, n in ipairs(plan.nodes) do local a, b = owned[n.at], owned[n.other]; n.mine, n.mine2 = a and a[1] or "", b and b[1] or ""; s.nodes[i] = n end
  table.insert(saved, 1, s); writeSaved(); readSaved(); picked = 1; if savedUi and ok(savedUi.scroll) then savedUi.scroll:SetScrollOffset(0) end; say("calc: path saved, " .. #saved .. " in all")
end
local function sexOf(c) return c[5] == "1" and "male" or "female" end
local function fresh(s)   -- the tree as it stands now: a Pal the player has takes the place of everything that led to it
  local used, by = {}, {}; for _, c in pairs(owned) do local k = species(c[4]); by[k] = by[k] or {}; by[k][#by[k] + 1] = c end
  local function free(c, n, sex) local g = sexOf(c); return not used[c[1]] and not (sex and g ~= sex) and not ((n.gender == "male" or n.gender == "female") and g ~= n.gender) end
  local function find(n, sex)
    local best, least; for _, c in ipairs(by[species(n.id)] or {}) do
      if free(c, n, sex) and not (s.had[c[1]] and (n == s.nodes[1] or n.kind ~= "owned" and n.kind ~= "either")) then local has, some = "," .. (c[12] or "") .. ",", 0; for _ in has:gmatch("[^,]+") do some = some + 1 end
        local extra = 0; for _, name in ipairs(s.asked) do local p = byName[name]; if p and has:find("," .. p.id .. ",", 1, true) then some = some - 1; if not gives(n, name) then extra = extra + 1 end elseif gives(n, name) or n == s.nodes[1] then some = nil; break end end
        local rank = some and some * 1000 - extra * 1e5 - (tonumber(c[8]) or 0) - (tonumber(c[10]) or 0) - (tonumber(c[11]) or 0) - ((c[1] == n.mine or c[1] == n.mine2) and 0.5 or 0); if rank and (not least or rank < least) then best, least = c, rank end end end   -- looked for anew each time, in case there is a better one: wanted passives the path does not have yet, the fewest passives that only get in the way, then the best IVs, then the one the path was made with
    return best
  end
  local function walk(n, sex)
    local t = { kind = n.kind, id = n.id, name = n.name, gender = n.gender, passives = n.passives, eggs = n.eggs, at = "", parents = {} }; local c = find(n, sex)
    if c then used[c[1]] = true; t.kind = "owned"; t.at = c[2] .. "," .. c[3]; t.sex = sexOf(c); for _, name in ipairs(s.asked) do local p = byName[name]; if p and not gives(n, name) and ("," .. (c[12] or "") .. ","):find("," .. p.id .. ",", 1, true) then t.passives = (t.passives ~= "" and t.passives .. ", " or "") .. name end end; return t end
    if n.kind == "owned" or n.kind == "either" then t.kind = "gone"; return t end
    local a, b = n.parents[1], n.parents[2]; if a and not b then t.parents[1] = walk(a, sex)
    elseif a then local flip = (b.kind == "owned" or b.gender == "male" or b.gender == "female") and a.kind ~= "owned"; if flip then a, b = b, a end   -- the one that is fixed first, so the other can be of the other gender
      local x = walk(a); local y = walk(b, x.sex and (x.sex == "male" and "female" or "male")); t.parents = flip and { y, x } or { x, y } end
    return t
  end
  local root, steps = walk(s.nodes[1]), {}
  local function list(t) local ready = true; for _, p in ipairs(t.parents) do list(p); ready = ready and p.kind == "owned" end; if t.kind ~= "owned" then steps[#steps + 1] = { t = t, ready = ready } end end; list(root)
  local first, later = {}, {}; for _, x in ipairs(steps) do local l = x.ready and first or later; l[#l + 1] = x end; for _, x in ipairs(later) do first[#first + 1] = x end
  local starts, needs = {}, {}; local function start(t) if #t.parents == 0 then starts[#starts + 1] = t elseif t.kind == "surgery" then starts.table = (starts.table or "") .. ", " .. t.passives end; for _, p in ipairs(t.parents) do start(p) end end; start(root)
  if root.kind ~= "owned" then for _, name in ipairs(s.asked) do local has = starts.table and starts.table:find(name, 1, true); for _, t in ipairs(starts) do has = has or gives(t, name) end; if not has then needs[#needs + 1] = { t = { kind = "need", name = name, parents = starts }, ready = true } end end end
  for _, x in ipairs(first) do needs[#needs + 1] = x end; s.tree, s.steps = root, needs
end
local function mineHere() local l = {}; for _, s in ipairs(saved) do if s.world == world() then l[#l + 1] = s end end; return l end
local PER, STEP, TOP = 11, 71, -313   -- the rows that are drawn (10 fit, one more while scrolling), their distance, the top of the list
local drawSaved
local function rowY(b) return TOP + (b.at - 0.5) * STEP - offset(ui.scroll) end   -- where a row is on the page
local function hasWild(p) for _, n in ipairs(p.nodes) do if n.kind == "wild" then return true end end; return false end
local function again(s, edited)   -- the quickest way from the Pals of now
  if waiting or not s then return end; local g, ids = s.nodes[1].gender, {}; for _, name in ipairs(s.asked) do if byName[name] then ids[#ids + 1] = byName[name].id end end
  s.said = nil; s.edited = edited; if not pals_file() then s.said = "Scan your Palbox first: hold G at the Palbox" elseif not ask(s.nodes[1].id, (g == "male" or g == "female") and g or "any", ids, s.wild, s.surgery, s) then s.said = "The calculator could not start" end
end
local function answered(s, got)
  local best, least; local function lacking(root) local n = 0; for _, name in ipairs(s.asked) do if not gives(root, name) then n = n + 1 end end; return n end   -- wanted passives a path does not bring
  for _, p in ipairs(got.plans) do local k = p.nodes[1].kind; if k ~= "owned" and k ~= "either" and (s.wild or not hasWild(p)) then local l = lacking(p.nodes[1]); if not best or l < least or l == least and p.minutes < best.minutes then best, least = p, l end end end
  local now, edited = lacking(s.nodes[1]), s.edited; s.edited = nil
  if edited and not got.error and (best and least or now) > 0 then s.alert = {}; for _, name in ipairs(s.asked) do if not gives(best and best.nodes[1] or s.nodes[1], name) then s.alert[#s.alert + 1] = name end end end
  if best and edited and least > 0 and least == now then return end   -- What Is Left names the passives to get; fresh() has picked the own Pals anew for the wishes of now
  if not best or least > now then s.said = got.error and "That did not work: " .. got.error or "No other way found, the path stays as it is"; return end
  readOwned(); for _, n in ipairs(best.nodes) do local a, b = owned[n.at], owned[n.other]; n.mine, n.mine2 = a and a[1] or "", b and b[1] or "" end
  local same = sign(s.nodes, {}) == sign(best.nodes, {}); s.nodes = best.nodes; had(s, best.nodes); s.minutes = best.minutes; s.when = os.time(); s.said = same and "Still the quickest way" or "Updated with your Pals of now"; writeSaved()
end
local function closeMenu() if not ui.menu then return end; if ui.menu.want then ui.panel, ui.buttons, ui.drop, ui.info, ui.told, ui.under, ui.slots = ui.page, ui.pageButtons, nil, nil, nil, nil, nil end; ui.menu = nil; ui.pop:ClearChildren(); if ui.unsaved then ui.unsaved = nil; writeSaved(); drawSaved() end end
-- the menu of the right mouse button, like the one of the party presets (preset-menu-*.png)
local function frame(x, y, wide, high) local b = box(ui.pop, x, y, wide, high, { 0.004, 0.008, 0.012, 0.96 }); b:SetVisibility(0); for _, v in ipairs({ -1, 1 }) do box(ui.pop, x, y + v * high / 2, wide, 1, { 0.45, 0.52, 0.54, 0.9 }); box(ui.pop, x + v * wide / 2, y, 1, high, { 0.2, 0.25, 0.27, 0.9 }); for _, h in ipairs({ -1, 1 }) do box(ui.pop, x + h * (wide / 2 - 4), y + v * high / 2, 9, 3, WHITE) end end; return b end
local function onPop(f) local panel, buttons = ui.panel, ui.buttons; ui.panel = ui.pop; ui.buttons = ui.menu.items; local good, e = pcall(f); ui.panel = panel; ui.buttons = buttons; if not good then error(e) end end
local function rename(s, y)
  ui.pop:ClearChildren(); ui.menu = { items = {}, s = s }; onPop(function()
    ui.menu.back = frame(-150, y, 350, 108); text(ui.pop, "Rename", -312, y - 36, 15, TEAL, true)
    ui.menu.box = searchBox(ui.pop, s.nodes[1].name, s.title, -150, y - 4, 326, 38); rimButton(-32, y + 34, 90, 26, "OK", 14, closeMenu) end)
  pcall(function() ui.menu.box:SetKeyboardFocus() end)
end
local function menuItem(x, at, wide, words, f) local t = button(x, at, wide, 34, nil, 0, f); t.cell = { 0, 0, 0, 0 }; t.hover = { 0.01, 0.09, 0.2, 0.95 }; t.back:SetColorAndOpacity(color(t.cell)); t.plain = { 0, 0, 0, 0 }; t.rim = {}
      for _, v in ipairs({ -1, 1 }) do t.rim[#t.rim + 1] = box(ui.pop, x, at + v * 17, wide, 1, t.plain); t.rim[#t.rim + 1] = box(ui.pop, x + v * wide / 2, at, 1, 34, t.plain) end; t.words = text(ui.pop, words, x - wide / 2 + 12, at, 16, WHITE, true) end
local function palMenu(c)   -- right click on a Pal of the list: asks first, so a stray click leads nowhere
  ui.menu = { items = {} }; local x, y, id = c.x + 114, c.y, c.pal.id; onPop(function() ui.menu.back = frame(x, y, 150, 54); menuItem(x, y, 132, "Palpedia", function() closeMenu(); if not noPage[id] then palpedia(id) end end)
    if noPage[id] then local t = ui.menu.items[1]; t.hover, t.lit = { 0.22, 0.012, 0.012, 0.95 }, { 0.9, 0.05, 0.04, 1 }; t.words:SetColorAndOpacity({ SpecifiedColor = color(GREY), ColorUseRule = 0 }) end end)   -- it has no page: gray, and red under the mouse
end
local function popup(s, lines, answers)   -- the game's own kind of window (game-popup-*.png)
  ui.pop:ClearChildren(); ui.menu = { items = {}, s = s, wait = 6, stays = true }; onPop(function()   -- wait: a double click on Delete must not answer it
    box(ui.pop, 0, 0, 1920, 1080, { 0, 0, 0, 0.5 }):SetVisibility(0); ui.menu.back = box(ui.pop, 0, 0, 900, 430, { 0.002, 0.004, 0.007, 0.97 }); ui.menu.back:SetVisibility(0)
    for _, h in ipairs({ -1, 1 }) do for _, v in ipairs({ -1, 1 }) do box(ui.pop, h * 442, v * 215, 14, 4, WHITE) end; box(ui.pop, h * 410, 105, 4, 4, { 0.6, 0.65, 0.66, 1 }) end; box(ui.pop, 0, 105, 820, 1, { 0.35, 0.4, 0.42, 0.8 })
    for _, l in ipairs(lines) do text(ui.pop, l[1], 0, l[2], l[3], l[4], false, 800, l[3] * 3) end
    local function answer(x, words, f) local t = triButton(x, 158, 220, 46, nil, 0, f); t.cell, t.hover, t.plain, t.glow, t.rim = { 0.03, 0.045, 0.06, 0.9 }, { 0, 0.28, 1, 1 }, { 0.4, 0.5, 0.52, 0.9 }, false, {}; for _, c in ipairs(t.tri) do c:SetVisibility(1) end
      for _, v in ipairs({ -1, 1 }) do t.rim[#t.rim + 1] = box(ui.pop, x, 158 + v * 23, 220, 1, t.plain); t.rim[#t.rim + 1] = box(ui.pop, x + v * 110, 158, 1, 46, t.plain) end; t.words = text(ui.pop, words, x, 158, 16, WHITE); marks(t, x, 158, 220, 46, RIM_OVER) end
    for i, a in ipairs(answers) do answer((i - (#answers + 1) / 2) * 260, a[1], a[2]) end
  end)
end
local function sure(s)
  popup(s, { { "Are you sure you want to delete", -50, 20, WHITE }, { (s.title ~= "" and s.title or s.nodes[1].name) .. "?", -10, 20, TEAL } }, { { "Confirm", function() for k, x in ipairs(saved) do if x == s then table.remove(saved, k); break end end; ui.unsaved = nil; writeSaved(); closeMenu(); drawSaved(); say("calc: saved path deleted, " .. #saved .. " left") end }, { "Cancel", closeMenu } })
end
local function invalid(s)   -- after an edit: no route from the player's Pals has every passive
  local l = s.alert; s.alert = nil; local it = #l > 1 and "them" or "it"
  popup(s, { { "Invalid path", -110, 28, RED }, { "No route from your Pals brings " .. table.concat(l, ", ") .. ".", -35, 18, WHITE }, { "Get " .. it .. " onto one of the Pals the tree starts with, then scan and press Recalculate.", 30, 16, GREY } }, { { "OK", closeMenu } })
end
local function edit(s)   -- other wishes, then calculated again; when no route brings every passive, the route stays and What Is Left says what is missing
  local before, g = want, s.nodes[1].gender; local w = { gender = (g == "male" or g == "female") and g or "any", slots = {}, wild = s.wild, surgery = s.surgery }; for i, name in ipairs(s.asked) do w.slots[i] = byName[name] and byName[name].id end
  ui.pop:ClearChildren(); ui.menu = { items = {}, s = s, want = w, stays = true }; ui.panel = ui.pop; ui.buttons = ui.menu.items; want = w
  local good, e = pcall(function()
    ui.under = box(ui.pop, 0, 0, 1920, 1080, { 0, 0, 0, 0.5 }); ui.under:SetVisibility(0); ui.menu.back = frame(-565, 25, 490, 760); header("Edit Path", -565, -334, 470)
    show(picture(ui.pop, -565, -190, 150), byId[s.nodes[1].id]); text(ui.pop, s.title ~= "" and s.title or s.nodes[1].name, -565, -90, 22, WHITE); text(ui.pop, "Confirm calculates the path again with what you choose here.", -565, -30, 14, GREY, false, 420, 50)
    local function sum() local l = chosen(); table.sort(l); return table.concat(l, ",") .. want.gender .. tostring(want.wild) .. tostring(want.surgery) end; local start = sum()
    wishes(); rimButton(-684, 375, 230, 40, "Confirm", 17, function()
      if sum() == start then closeMenu(); return end
      local old = s.asked; s.asked = {}; for _, id in ipairs(chosen()) do s.asked[#s.asked + 1] = byId[id].name end
      for _, name in ipairs(old) do local still; for _, x in ipairs(s.asked) do still = still or x == name end; if not still then for _, n in ipairs(s.nodes) do if n.kind ~= "surgery" then local l = {}; for x in ((n.passives or "") .. ", "):gmatch("(.-), ") do if x ~= "" and x ~= name then l[#l + 1] = x end end; n.passives = table.concat(l, ", ") end end end end   -- the tree no longer names it
      s.nodes[1].gender = want.gender == "any" and "wildcard" or want.gender; s.wild = want.wild; s.surgery = want.surgery; s.said = nil; writeSaved(); say("calc: saved path changed"); closeMenu(); fresh(s); if waiting then s.said = "Still calculating another path, press Recalculate after it" else again(s, true) end; drawSaved() end)
    rimButton(-446, 375, 230, 40, "Cancel", 17, closeMenu); refresh() end)
  want = before; if not good then closeMenu(); error(e) end
end
local function openMenu(b)
  closeMenu(); picked = b.at; drawSaved(); local s = mineHere()[b.at]; if not s then return end; ui.menu = { items = {}, s = s }; local y = math.min(rowY(b) + 20, 320)
  onPop(function()
    ui.menu.back = frame(-215, y, 220, 142)
    local function item(i, words, f) menuItem(-215, y + (i - 2) * 42, 200, words, f) end
    item(1, "Edit", function() edit(s) end)
    item(2, "Rename", function() rename(s, y) end)
    item(3, "Delete", function() sure(s) end)
  end)
end
local function hint(b)   -- the "Menu" tag beside the path under the mouse
  local y = b and rowY(b); if ui.hinted == y then return end; ui.hinted = y; for _, w in ipairs(ui.hint) do w:SetVisibility(b and 3 or 1); if b then w.Slot:SetPosition({ X = ui.hintAt[w], Y = y }) end end
end
local function drawRows()
  local list = mineHere(); ui.list:ClearChildren(); ui.strip.Slot:SetPosition({ X = 0, Y = ui.first * STEP })
  for i, b in ipairs(ui.rows) do local at = ui.first + i; local s = list[at]; b.at = at; b.back:SetVisibility(s and 0 or 1); for _, t in ipairs(b.tri) do t:SetVisibility(s and 3 or 1) end
    if s then local n = s.nodes[1]; show(picture(ui.list, b.x - 200, b.y, 54), byId[n.id]); text(ui.list, s.title ~= "" and s.title or n.name, b.x - 162, b.y - 19, 15, WHITE, true)
      local about = (s.title ~= "" and n.name .. (#s.asked > 0 and ", " or "") or "") .. (#s.asked == 0 and (s.title == "" and "No passives asked" or "") or #s.asked > (s.title == "" and 2 or 1) and #s.asked .. " passives" or table.concat(s.asked, ", ")); text(ui.list, about, b.x - 162, b.y + 1, fit(about, 12, 380), { 0.65, 0.72, 0.75 }, true)
      text(ui.list, "Saved " .. os.date("%b %d", s.when), b.x - 162, b.y + 20, 12, GREY, true)
      local t = text(ui.list, #s.steps == 0 and "Done" or many(#s.steps, "step left", "steps left"), b.x + 224, b.y - 19, 14, #s.steps == 0 and { 0.5, 0.85, 0.45 } or TEAL); t.Slot:SetAlignment({ X = 1, Y = 0.5 }) end end
end
local function scrolled()   -- the bar at the left and the list move together; the rows that are drawn follow
  if not (ok(ui.scroll) and ok(ui.bar)) then return end; local a, b = offset(ui.scroll), offset(ui.bar)
  if math.abs(b - ui.barAt) > 0.5 then a = b; ui.scroll:SetScrollOffset(b) elseif math.abs(a - b) > 0.5 then b = a; ui.bar:SetScrollOffset(a) end; ui.barAt = b
  local first = math.max(0, math.min(math.floor(a / STEP), #mineHere() - PER)); if first ~= ui.first then ui.first = first; drawRows() end
end
local function drawLacking(l)   -- the passives nothing in the tree has, as the game shows them
  local rows = math.ceil(#l / 2); for i, name in ipairs(l) do local x, y = -128, 336; if #l > 1 then x = (i == #l and #l % 2 == 1) and 0 or i % 2 == 1 and -130 or 130; y = 336 - (rows - (i - 1) // 2) * 38 end
    local p = byName[name]; if not (p and gameTile(p, nil, function(w) put(ui.drawn, w, x, y, TILE_WIDE, 34) end)) then text(ui.drawn, name, x, y, 15, ORANGE) end end
  if #l == 1 then text(ui.drawn, "is not available yet", 12, 336, 15, ORANGE, true) else text(ui.drawn, "are not available yet", 0, 336, 15, ORANGE) end
end
function drawSaved()
  card(nil); ui.drawn:ClearChildren(); ui.nodes = {}; local list = mineHere(); if picked and not list[picked] then picked = nil end; picked = picked or #list > 0 and 1 or nil
  for _, w in ipairs(ui.tall) do w:SetHeightOverride(#list * STEP) end; ui.first = math.max(0, math.min(ui.first, #list - PER)); drawRows()
  local s = picked and list[picked]; ui.light = nil; local busy = s and waiting and waitingFor == s; present(ui.again, s ~= nil and not busy and #s.steps > 0)
  if busy then text(ui.drawn, "Calculating", 0, -20, 20, WHITE); box(ui.drawn, 0, 20, 400, 2, { 0.35, 0.6, 0.68, 0.8 }); ui.light = box(ui.drawn, 0, 20, 70, 4, { 0.2, 0.85, 1, 1 }); return end
  if not s then text(ui.drawn, "Calculate a path, then press Save path under the tree", 0, -20, 18, GREY, false, 520, 60); return end
  local lacks = {}; for _, x in ipairs(s.steps) do if x.t.kind == "need" then lacks[#lacks + 1] = x.t.name end end
  drawTree(s.tree, #lacks > 1 and 60 + 38 * math.ceil(#lacks / 2) or (#lacks == 1 or s.said) and 60 or 0); if #lacks > 0 then drawLacking(lacks) end; text(ui.drawn, #lacks > 0 and s.said or #s.steps == 0 and "You have it: " .. place(s.tree.at) or "About " .. time(s.minutes) .. " in all when it was made", -80, 375, 14, TEAL); if s.said and #lacks == 0 then text(ui.drawn, s.said, 0, 336, 14, ORANGE) end
  for i, x in ipairs(s.steps) do local y, t = -279 + (i - 1) * 71, x.t
    if i == 10 and #s.steps > 10 then text(ui.drawn, "and " .. #s.steps - 9 .. " more after these", 575, y, 15, GREY); break end
    box(ui.drawn, 575, y, 490, 66, DARK); if x.ready then box(ui.drawn, 332, y, 4, 66, RIM_OVER) end
    local sex = (t.gender == "male" or t.gender == "female") and ", " .. t.gender or ""
    local first, second = "", t.kind == "gone" and #s.asked > 0 and t.passives ~= "" and "with " .. t.passives or ""; if t.kind == "surgery" then first, second = surgeryWords(t) end
    local head = (t.kind == "wild" and "Catch a wild " .. t.name or t.kind == "gone" and "Gone, get another " .. t.name or t.kind == "need" and "Get " .. t.name .. " onto one of these" or t.kind == "surgery" and first or "Breed " .. t.name) .. sex; text(ui.drawn, head, 343, y - 20, fit(head, 15, (t.kind == "surgery" or x.ready and t.kind == "bred") and 335 or t.kind == "need" and 467 or 370), (t.kind == "gone" or t.kind == "need") and ORANGE or WHITE, true)
    local r = text(ui.drawn, t.kind == "surgery" and gold(t.eggs) or t.kind == "bred" and x.ready and "Ready, " .. many(t.eggs or 1, "egg", "eggs") or t.kind == "need" and "" or x.ready and "Ready" or "Later", 810, y - 20, 14, x.ready and TEAL or GREY); r.Slot:SetAlignment({ X = 1, Y = 0.5 })
    if t.kind == "need" then local p = byName[t.name]; for k = 1, math.min(#t.parents, 6) do show(picture(ui.drawn, 362 + (k - 1) * 42, y + 11, 38), byId[t.parents[k].id]) end; if s.surgery and p and (p.owned or p.item == "table") then text(ui.drawn, "or Surgery Table", 810, y + 11, 13, TEAL).Slot:SetAlignment({ X = 1, Y = 0.5 }) end
    else for k, p in ipairs(#t.parents > 0 and t.parents or { t }) do local px = 362 + (k - 1) * 232; show(picture(ui.drawn, px, y + 11, 38), byId[p.id]); text(ui.drawn, p.kind == "owned" and place(p.at) or p == t and "" or p.name .. ", not yet", px + 26, y + 11, 12, p.kind == "owned" and { 0.35, 0.65, 1 } or GREY, true) end
      if second ~= "" then local w = text(ui.drawn, second, 810, y + 11, fit(second, 12, t.kind == "gone" and 420 or 215), GREY); w.Slot:SetAlignment({ X = 1, Y = 0.5 }) end end
  end
end
local function refreshSaved() readOwned(); readImplants(); for _, s in ipairs(mineHere()) do fresh(s) end; drawSaved() end
local function listNow() local path = pals_file(); local f = path and io.open(path, "r"); if not f then return "" end; local t = {}; for l in f:lines() do t[#t + 1] = l end; f:close(); return table.concat(t, "\n") end
function C.buildSaved(panel, tree, font)
  readList(); if not saved then readSaved() end; local before = ui; ui = { panel = panel, page = panel, tree = tree, font = font, buttons = {}, rows = {}, nodes = {} }; ui.pageButtons = ui.buttons
  local good, e = pcall(function()
    corners(-565, 25, 490, 760); corners(0, 25, 610, 760); corners(575, 25, 510, 760); header("Saved Paths", -565, -334, 470); header("Breeding Tree", 0, -334, 590); header("What Is Left", 575, -334, 490); ui.warn = text(panel, "", 167, -394, 13, RED); ui.warn:SetVisibility(1)
    ui.tall, ui.first, ui.barAt = {}, 0, 0
    local function scroller(x, wide) local l, t = make("ScrollBox"), make("SizeBox"); l:SetVisibility(0); t:SetVisibility(4); put(panel, l, x, TOP + 355, wide, 710); l:AddChild(t); ui.tall[#ui.tall + 1] = t; return l, t end
    local inside; ui.scroll, inside = scroller(-558, 476); ui.scroll:SetScrollBarVisibility(1); ui.bar = scroller(-803, 14)   -- the game's scroll box has its bar only at the right, so the bar is a second, narrow one
    local inner = make("CanvasPanel"); inner:SetVisibility(4); inside:AddChild(inner); ui.strip = make("CanvasPanel"); ui.strip:SetVisibility(4); corner(inner, ui.strip, 0, 0, 476, PER * STEP); ui.panel = ui.strip
    for i = 1, PER do local b; b = triButton(0, (i - (PER + 1) / 2) * STEP, 460, 62, nil, 0, function() picked = b.at; drawSaved() end, function() return picked == b.at end); b.open = { 0, 0.12, 0.4, 0.9 }; ui.rows[i] = b; marks(b, b.x, b.y, 460, 62, RIM_OVER) end
    ui.list = make("CanvasPanel"); ui.list:SetVisibility(3); put(ui.strip, ui.list, 0, 0, 476, PER * STEP); ui.panel = panel
    ui.again = rimButton(220, 375, 140, 28, "Recalculate", 14, function() again(mineHere()[picked]); drawSaved() end)
    local function layer(z) local c = make("CanvasPanel"); c:SetVisibility(4); local at = panel:AddChildToCanvas(c); at:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); at:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 }); if z then at:SetZOrder(z) end; return c end
    ui.drawn = layer(); ui.card = layer(110); ui.pop = layer(120)
    local icon = picture(panel, -308, 0, 26); show(icon, { icon = "/Game/Pal/Texture/UI/KeyGuide/mouse/T_MenuKeyGuide_MouseButtonRight.T_MenuKeyGuide_MouseButtonRight" })
    ui.hint = { box(panel, -268, 0, 112, 34, { 0.02, 0.2, 0.22, 0.95 }), icon, text(panel, "Menu", -286, 0, 16, WHITE, true) }; ui.hintAt = { [ui.hint[1]] = -268, [icon] = -308, [ui.hint[3]] = -286 }; put(panel, icon, -308, 0, 26, 26); for _, w in ipairs(ui.hint) do w:SetVisibility(1) end
  end)
  savedUi = good and ui or nil; ui = before; if not good then error(e) end
end
local function draw()
  card(nil); ui.drawn:ClearChildren(); ui.light = nil; ui.nodes = {}; drawPaths(); local root = plan and plan.nodes[1]; present(ui.save, root ~= nil and not waiting); if root and not waiting then ui.save.words:SetText(FText(isSaved(plan) and "Saved" or "Save path")) end
  if waiting or not root then
    local long = not waiting and note == GOLDEN; text(ui.drawn, waiting and "Calculating" or note, 0, -20, long and 18 or 20, waiting and WHITE or GREY, false, 560, long and 320 or 60)
    if waiting then box(ui.drawn, 0, 20, 400, 2, { 0.35, 0.6, 0.68, 0.8 }); ui.light = box(ui.drawn, 0, 20, 70, 4, { 0.2, 0.85, 1, 1 }) end; return
  end
  drawTree(root, plans.note and 30); text(ui.drawn, "About " .. time(plan.minutes) .. " in all", 0, 372, 15, TEAL); if plans.note then local lost = missing(plan); text(ui.drawn, #lost > 0 and "No way to get " .. table.concat(lost, ", ") or plans.note, 0, 350, 14, ORANGE, false, 580, 22) end
end
local function calculate()
  if waiting then return end; plan = nil; plans = nil; local list = pals_file()
  if not want.pal then note = "Pick a Pal first" elseif not list then note = "Scan your Palbox first: hold G at the Palbox"
  else asked = {}; for _, id in ipairs(chosen()) do asked[#asked + 1] = byId[id].name end; if not ask(want.pal, want.gender, chosen(), want.wild, want.surgery) then note = "The calculator could not start" end; askedWith = { wild = want.wild, surgery = want.surgery } end
  draw()
end

function C.build(panel, tree, font)
  readList(); ui = { panel = panel, tree = tree, font = font, buttons = {}, cells = {}, slots = {} }
  ui.under = box(panel, 5, 25, 1650, 760, { 0, 0, 0, 0 }); ui.under:SetVisibility(0)   -- not seen: notices the mouse where nothing else does
  corners(-565, 25, 490, 760); corners(0, 25, 610, 760); corners(575, 25, 510, 760)
  header("Target Pal", -565, -334, 470); ui.target = text(panel, "", -340, -334, 16, WHITE); ui.target.Slot:SetAlignment({ X = 1, Y = 0.5 })
  header("Breeding Tree", 0, -334, 590); header("Breeding Paths", 575, -334, 490); ui.warn = text(panel, "", 167, -394, 13, RED); ui.warn:SetVisibility(1)
  search(sought); if not pcall(function() ui.search = searchBox(panel, "Search by name or number", sought, -601, -292, 398, 36); ui.clear = rimButton(-421, -292, 24, 24, "X", 14, function() ui.search:SetText(FText("")) end); showClear() end) then say("calc: no search box") end
  ui.work = rimButton(-362, -292, 64, 36, "Sort", 14, function() openWork() end, function() return work ~= nil end); ui.work.icon = picture(panel, -362, -292, 28); showWork()
  for i = 1, COLS * ROWS do local x, y = -565 + ((i - 1) % COLS - 2.5) * 76, -230 + (i - 1) // COLS * 72; local c; c = rimButton(x, y, 68, 64, "", 14, function() want.pal = c.pal.id; refresh() end, function() return c.pal and c.pal.id == want.pal end); c.icon = picture(panel, x, y, 58); c.level = text(panel, "", x + 31, y + 22, 13, TEAL); c.level.Slot:SetAlignment({ X = 1, Y = 0.5 }); ui.cells[i] = c end
  ui.range = text(panel, "", -565, 116, 15, TEAL); rimButton(-772, 116, 56, 30, "<<", 14, function() turn(-COLS * ROWS) end); rimButton(-358, 116, 56, 30, ">>", 14, function() turn(COLS * ROWS) end)
  wishes()
  rimButton(-630, 375, 340, 40, "Calculate", 18, calculate)
  local clear = rimButton(-391, 375, 122, 40, "Clear", 18, function() if waiting then return end; want.pal = nil; want.gender = "any"; want.slots = {}; plan = nil; plans = nil; note = "Pick a Pal, then press Calculate"; if ok(ui.search) then ui.search:SetText(FText("")) end; closeDrop(); draw(); refresh() end)   -- Surgery Table and Wild stay as they are
  clear.lit = { 1, 0.06, 0.04, 1 }; clear.hover = { 0.2, 0.015, 0.012, 0.75 }; for _, w in ipairs(clear.marks) do w:SetColorAndOpacity(color(clear.lit)) end
  ui.picks = {}; for i = 1, 10 do local b = triButton(575, -279 + (i - 1) * 71, 490, 66, nil, 0, function() plan = plans[i]; draw() end, function() return plan and plans and plan == plans[i] end); b.open = { 0, 0.12, 0.4, 0.9 }; ui.picks[i] = b end
  ui.save = rimButton(220, 375, 140, 28, "Save path", 14, function() savePath(); draw() end)
  local function layer(z) local c = make("CanvasPanel"); c:SetVisibility(4); local at = panel:AddChildToCanvas(c); at:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); at:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 }); if z then at:SetZOrder(z) end; return c end
  ui.drawn = layer(); ui.card = layer(110); ui.pop = layer(120)
  ui.tip = { edge = box(panel, 0, 0, 100, 30, { 0.35, 0.6, 0.68, 1 }), back = box(panel, 0, 0, 98, 28, { 0.01, 0.03, 0.04, 1 }), words = text(panel, "", 0, 0, 14, WHITE), no = text(panel, "", 0, 0, 12, GREY), rank = text(panel, "", 0, 0, 12, GREY), mouse = picture(panel, 0, 0, 20), menu = text(panel, "Menu", 0, 0, 12, WHITE) }   -- made last, so it lies on top
  show(ui.tip.mouse, { icon = "/Game/Pal/Texture/UI/KeyGuide/mouse/T_MenuKeyGuide_MouseButtonRight.T_MenuKeyGuide_MouseButtonRight" })
  for _, w in pairs(ui.tip) do w:SetVisibility(1) end
  refresh(); draw(); say("calc: page made, " .. #pals .. " Pals, " .. #passives .. " passives")
end
local pulsing   -- the corners of the tab under the mouse
function C.forget() pulsing = nil; if savedUi and savedUi.unsaved then pcall(writeSaved) end; ui = nil; savedUi = nil end
-- small tiles of its own for the sub tabs and the copy button: the game's tab button catches the mouse far outside its picture
function C.tiles(panel, tree, font, list)
  local keep = ui; ui = { panel = panel, tree = tree, font = font, buttons = {} }
  local good, e = pcall(function() for _, t in ipairs(list) do local b = (t.words and triButton or button)(t.x, t.y, t.wide, t.high, t.words, 16, t.f, t.chosen); if t.unseen then b.unseen = true; b.back:SetRenderOpacity(0) end; b.cell, b.hover, b.open = t.cell, t.hover, t.open
    if t.corners then b.marks = {}
      if t.tint then local c = cutTile(t.x, t.y, t.wide, t.high, t.tint); c:SetVisibility(1); b.marks[1] = c end   -- the grey of the mouse-over
      marks(b, t.x, t.y, t.wide, t.high, t.corners) end end end)
  local made = ui.buttons; ui = keep; if not good then error(e) end; return made
end
local clicked = false
local function mark(b, m) if m ~= b.marked then b.marked = m; if m then pulsing = b.out elseif pulsing == b.out then pulsing = nil end; for _, w in ipairs(b.marks) do w:SetVisibility(m and 3 or 1) end end end   -- shows or hides the corner marks
local function watch(buttons, click)
  local hit; for _, b in ipairs(buttons) do
    local over = ok(b.back) and b.back:IsHovered(); if over then hit = b end; local on = b.chosen and b.chosen(); local look = on and (b.open or BLUE) or over and (b.hover or HOVER) or b.cell or CELL
    if look ~= b.look and not b.unseen and ok(b.back) then b.look = look; (b.fill or b.back):SetColorAndOpacity(color(look)) end
    if b.marks then mark(b, over and (not on or b.rim ~= nil or b.at ~= nil)) end
    if b.rim then local blue = on or over; if blue ~= b.blue then b.blue = blue; for _, w in ipairs(b.rim) do w:SetColorAndOpacity(color(blue and (b.lit or RIM_OVER) or b.plain or RIM)) end end end
  end
  if click and hit then hit.f(); return true, hit end
  return false, hit
end
local function wideOf(t, guess)   -- how wide the game draws this text; the guess when it cannot say
  local good, x = pcall(function() t:ForceLayoutPrepass(); return t:GetDesiredSize().X end); return good and type(x) == "number" and x > 0 and x or guess
end
local function tip(cell)   -- the name of the Pal under the mouse
  local pal = cell and cell.pal; if ui.tipped == pal then return end; ui.tipped = pal; local t = ui.tip
  if pal then t.words:SetText(FText(pal.name)); local no = (pal.no and "No. " .. pal.no or "No number") .. (work and ", " .. work[2] .. " " .. pal.work[work[1]] or "") .. (dex and not dex[pal.id:lower()] and ", not in your Palpedia" or ""); t.no:SetText(FText(no))
    local rank = fact(pal.id).rank; local ranks = rank and "Breeding rank " .. rank or ""; t.rank:SetText(FText(ranks)); for _, w in pairs(t) do w:SetVisibility(3) end
    local wide = math.max(wideOf(t.words, #pal.name * 9), wideOf(t.no, #no * 7), wideOf(t.rank, #ranks * 7), 74) + 28   -- always 14 on each side of the longest line; 74: the mouse and "Menu"
    local high = rank and 92 or 72; local up = 36 - high / 2   -- the bottom edge stays above the Pal
    t.edge.Slot:SetSize({ X = wide + 2, Y = high + 2 }); t.back.Slot:SetSize({ X = wide, Y = high }); for k, w in pairs(t) do w.Slot:SetPosition({ X = cell.x + (k == "mouse" and -22 or k == "menu" and 8 or 0), Y = cell.y - 72 + up + (k == "words" and 14 - high / 2 or k == "no" and 35 - high / 2 or k == "rank" and 54 - high / 2 or (k == "mouse" or k == "menu") and high / 2 - 15 or 0) }) end end
  for _, w in pairs(t) do w:SetVisibility(pal and 3 or 1) end
end
local function lightSlots(hit)   -- an empty slot turns blue under the mouse and while its list is open
  for i, t in ipairs(ui.slots) do if ui.drop then mark(t, false) end; local lit = not want.slots[i] and (hit == t or ui.drop and ui.drop.slot == i) or false
    if lit ~= t.lit then t.lit = lit; for _, w in ipairs(t.edge) do w:SetColorAndOpacity(color(lit and RIM_OVER or EDGE)) end; for _, w in ipairs(t.plus) do w:SetColorAndOpacity(color(lit and RIM_OVER or PLUS)) end end end
end
local function warn()   -- in red between the sub tabs, when Pals are missing from the list
  ui.asked = (ui.asked or 0) - 1; if ui.asked > 0 or not stale or not ok(ui.warn) then return end; ui.asked = 30
  local good, words = pcall(stale); if not good then say("calc: no check for an old list: " .. tostring(words)); stale = nil; words = nil end
  if words ~= ui.warned then ui.warned = words; ui.warn:SetText(FText(words or "")); ui.warn:SetVisibility(words and 3 or 1) end
end
local righted, entered = false, false
function C.click(other) if other then righted = true else clicked = true end end
function C.enter() entered = true end
function C.pals() readList(); return pals end
function C.noPage(id) noPage[id] = true end
function C.typing()   -- is the cursor in one of the search boxes, or in the name of a saved path?
  if not ui then return false end
  for _, t in pairs({ ui.search or false, savedUi and savedUi.menu and savedUi.menu.box or false, savedUi and savedUi.drop and savedUi.drop.slot and savedUi.drop.search or false, ui.drop and ui.drop.slot and ui.drop.search or false }) do if t and ok(t) and (t:HasKeyboardFocus() == true or t:HasFocusedDescendants() == true) then return true end end
  return false
end
-- All Pal pictures are loaded when the world opens and kept in a hidden box on the in-world screen: loading a page of them at once froze the game for a moment, and the game throws away what nothing uses.
local keep
function C.preload(parent)   -- parent: a list of the in-world screen
  readList(); local all = { CHIP }; for _, p in ipairs(pals) do if p.icon and p.icon ~= "" then all[#all + 1] = p.icon end end; for _, w in ipairs(WORKS) do all[#all + 1] = w.icon end
  local box; for i = 0, parent:GetChildrenCount() - 1 do local c = parent:GetChildAt(i); if ok(c) and c:GetClass():GetFName():ToString() == "CanvasPanel" then box = c end end   -- left from before a reload
  if not box then box = StaticConstructObject(StaticFindObject("/Script/UMG.CanvasPanel"), parent); if not ok(box) then error("no box made") end; parent:AddChildToVerticalBox(box); box:SetVisibility(1) end
  keep = { box = box, all = all, at = box:GetChildrenCount(), lost = 0, spent = 0, worst = 0, from = os.clock() }
end
local function load()   -- a few pictures a frame, so the game keeps running
  local k, t = keep, os.clock(); if not ok(k.box) then keep = nil; return end
  while k.at < #k.all and os.clock() - t < 0.006 do
    k.at = k.at + 1; local i = StaticConstructObject(StaticFindObject("/Script/UMG.Image"), k.box); show(i, { icon = k.all[k.at] }); if i:GetVisibility() == 1 then k.lost = k.lost + 1 end; k.box:AddChildToCanvas(i)
  end
  local took = os.clock() - t; k.spent = k.spent + took; k.worst = math.max(k.worst, took)
  if k.at >= #k.all then keep = nil; say(string.format("calc: %d Pal pictures ready, %d not found, %.1f s, %.1f s of work, longest step %.0f ms", #k.all, k.lost, os.clock() - k.from, k.spent, k.worst * 1000)) end
end
function C.frame()
  if keep then local good, e = pcall(load); if not good then keep = nil; say("calc: pictures not loaded ahead: " .. tostring(e)) end end
  if pulsing then local far = 2.5 - 2.5 * math.cos(os.clock() * 6); for _, m in ipairs(pulsing) do if ok(m[1]) then m[1]:SetRenderTranslation({ X = m[2] * far, Y = m[3] * far }) end end end   -- the corners go out and back in, about once a second
  local u = waiting and (waitingFor and savedUi or ui); if u and u.light and ok(u.light) then u.light:SetRenderTranslation({ X = 165 * math.sin(os.clock() * 2.8), Y = 0 }) end end   -- the light while calculating, about 60 times a second; slows down at the ends
local function listOpen(click)   -- the passive list, while it is open
  local d = ui.drop
  if d and d.slot then   -- the list is open: a click beside it only closes it
    local t = d.search:GetText():ToString(); if t ~= d.sought then filter(t) end; dressRows(); card(nil); lightSlots(nil)
    local used, over = watch(d.rows, click); if not used then local down = d.list:GetScrollOffset(); info(over and over.passive, -399, over and DROP_Y + 22 - (DROP_HIGH - 60) / 2 + 17 + (over.y or 0) - (tonumber(down) or 0)) else info(nil) end
    if not used and click then   -- closes only when the mouse is on something else of the page: while the scroll bar is held, nothing says the mouse is over the list
      local _, hit = watch(ui.buttons, false); local out = hit or ui.under:IsHovered() or ui.treeBox and ok(ui.treeBox) and ui.treeBox:IsHovered() or ok(ui.search) and ui.search:IsHovered(); for _, x in ipairs(ui.nodes) do out = out or ok(x.back) and x.back:IsHovered() end
      if out then local slot = d.slot; closeDrop(); for i, x in ipairs(ui.slots) do if hit == x and i ~= slot then openDrop(i) end end end end
    tip(nil); return true
  end
end
local function slotInfo(hit) local p; for i, x in ipairs(ui.slots) do if hit == x and want.slots[i] then p = byId[want.slots[i]] end end; info(p, hit and hit.x + 122, hit and hit.y) end
local function tickSaved(click, right, enter)
  warn(); ui.wait = (ui.wait or 0) - 1; if ui.wait <= 0 then ui.wait = 20; local t = listNow(); if t ~= listText or not ui.fresh then listText = t; ui.fresh = true; refreshSaved() end end   -- also when a scan changes the list meanwhile
  scrolled(); local s = mineHere()[picked or 0]; if s and s.alert and not ui.menu then invalid(s) end; local m = ui.menu; if m and m.wait then m.wait = m.wait - 1; if m.wait > 0 then click = false end end
  if m and m.want then card(nil); hint(nil); if listOpen(click) then return end; local _, hit = watch(ui.buttons, click); if ui.menu == m then lightSlots(hit); slotInfo(hit) end; return end
  if m then   -- a click beside it closes it; a changed name is kept
    if m.box and ok(m.box) then local t = m.box:GetText():ToString():gsub("[%c]", " "):sub(1, 40):match("^%s*(.-)%s*$"); if t ~= m.s.title then m.s.title = t; ui.unsaved = true end end
    card(nil); hint(nil); local used = watch(m.items, click); for _, b in ipairs(m.items) do local g = b.look == b.hover; if b.glow ~= nil and g ~= b.glow then b.glow = g; for _, c in ipairs(b.tri) do c:SetVisibility(g and 3 or 1) end end end; local inside = ui.menu ~= m or m.stays or m.back:IsHovered() or m.box and ok(m.box) and m.box:IsHovered()
    if enter and m.box or (click or right) and not used and not inside then closeMenu() end; return
  end
  local _, hit = watch(ui.buttons, click); local over; for _, b in ipairs(ui.rows) do if hit == b then over = b end end; hint(over); if right and over then openMenu(over); hint(nil) end
  local k; for _, x in ipairs(ui.nodes) do if ok(x.back) and x.back:IsHovered() then k = x end end; card(k)
end
function C.tick(open, tabs, others, savedOpen)   -- ten times a second while the menu is open
  if waiting then waiting = waiting + 1
    if waiting % 3 == 0 then local f = io.open(dir .. "breeding/answer.tsv", "r")
      if f then waiting = nil; local got = read(f); say("calc: answer with " .. #got.plans .. " paths, pairings from " .. tostring(got.from) .. " " .. tostring(got.error or ""))
        if waitingFor then local s = waitingFor; waitingFor = nil; answered(s, got); if savedUi then savedUi.fresh = nil; savedUi.wait = 0 end; if ui then draw() end
        else
        if got.error then note = "That did not work: " .. got.error elseif #got.plans == 0 then note = noWay(byId[want.pal] or { id = want.pal, name = "This Pal" }) end
        plans = not got.error and #got.plans > 0 and got.plans or nil; if plans then plans.note = got.note end; plan = plans and plans[1]; readOwned(); if ui then draw() end end
      elseif waiting > 2000 then waiting = nil; if waitingFor then waitingFor.said = "The calculator did not answer"; waitingFor = nil; if savedUi then savedUi.fresh = nil; savedUi.wait = 0 end else note = "The calculator did not answer" end; if ui then draw() end end end
  end
  local click, right, enter = clicked, righted, entered; clicked, righted, entered = false, false, false
  if tabs and watch(tabs, click) then click = false end; if others and watch(others, click) then click = false end
  if savedOpen and savedUi and ok(savedUi.drawn) then local before, w = ui, want; ui = savedUi; if ui.menu and ui.menu.want then want = ui.menu.want end; local good, e = pcall(tickSaved, click, right, enter); ui = before; want = w; if not good then error(e) end; return elseif savedUi then savedUi.fresh = nil; savedUi.wait = 0 end
  if not ui or not open or not ok(ui.drawn) then if ui then ui.dexRead = nil end; return end
  if not ui.dexRead then ui.dexRead = true; dex = known(); if dex then local n = 0; for _, p in ipairs(pals) do if dex[p.id:lower()] then n = n + 1 end end; say("calc: " .. n .. " of " .. #pals .. " Pals are in the Palpedia") end; refresh() end
  warn()
  if ok(ui.search) then local t = ui.search:GetText():ToString(); if t ~= sought then search(t); refresh(); if ui.clear then showClear() end end end
  if listOpen(click) then return end
  local m = ui.menu; if m then card(nil); tip(nil); info(nil); watch(m.items, click); if (click or right) and ui.menu == m then closeMenu() end; return end
  local w = ui.works; if w and w.open then card(nil); tip(nil); info(nil); watch(w.items, click); if click then w.open = false; w.panel:SetVisibility(1) end; return end   -- any click closes it
  local _, hit = watch(ui.buttons, click); if right and hit and hit.pal then tip(nil); info(nil); palMenu(hit); return end; lightSlots(hit); local k; for _, x in ipairs(ui.nodes) do if ok(x.back) and x.back:IsHovered() then k = x end end; card(k); tip(hit); slotInfo(hit)
end
return C

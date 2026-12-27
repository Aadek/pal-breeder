-- Item search, used by main.lua: the Palpedia's own search bar also finds Pals by what they make at the ranch or drop when beaten ("flame organ")
local M, COLLAPSED = {}, 1
local function say(t) print("[PalBreeder] search: " .. t .. "\n") end
local function ok(o) return o ~= nil and o:IsValid() end
local pals, names, byId, isItem = {}, {}, {}, {}   -- filled by load(); pals: id, name, items (lower case); names: every item as it is written, in order
local function fill(lines) for _, l in ipairs(lines) do local id, name, ranch, drops = l:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t\r]*)"); if id then
  local p = { id = id:lower(), name = name:lower(), items = {}, ranch = {}, much = {} }; pals[#pals + 1] = p; for x in ranch:gmatch("[^|]+") do p.ranch[x:lower()] = true end; for x, more in drops:gmatch("([^|~]+)([^|]*)") do local many, chance, level = more:match("^~([^~]*)~?([^~]*)~?(.*)$"); local k = x:lower()   -- amount, chance and, for some, the level the Pal must have; the entry without a level counts
    if many and many ~= "" and not (p.much[k] and level ~= "") then p.much[k] = many:gsub("-", "–") .. (chance ~= "" and "  (" .. chance .. (level ~= "" and ", Lv. " .. level or "") .. ")" or "") end end
  for x in (ranch .. "|" .. drops:gsub("~[^|]*", "")):gmatch("[^|]+") do p.items[x:lower()] = true; if not names[x] then names[x] = true; names[#names + 1] = x end end end end
table.sort(names); for _, x in ipairs(names) do isItem[x:lower()] = true end; for _, p in ipairs(pals) do byId[p.id] = p end end
local reader, loaded = nil, false
local function load()   -- from the game, a little at each look, from the title screen on
  reader = reader or require("drops").reader(); local till, lines = os.clock() + 0.012, nil; repeat lines = reader() until lines or os.clock() > till
  if lines then if #lines == 0 then error("no Pals") end; reader = nil; fill(lines); loaded = true; say("ready, " .. #pals .. " Pals, " .. #names .. " items") end
end
local function fits(item, words) return (" " .. item):find(" " .. words, 1, true) ~= nil end   -- a word of it begins like this
local function has(p, words, from) local items = from or p.items; if isItem[words] then return items[words] end; for x in pairs(items) do if fits(x, words) then return true end end end
local function matches(words)   -- the Pals that have an item with a word beginning like this, and those whose name has it (a full item name counts only for that item); nothing when it is no item, so the game's own search stays as it is
  words = words:lower():match("^%s*(.-)%s*$"); if #words < 3 then return nil end; local l, n, farm = {}, 0, {}
  for _, p in ipairs(pals) do if has(p, words) then l[p.id] = true; n = n + 1; farm[p.id] = has(p, words, p.ranch) end end
  if n == 0 then return nil end; for _, p in ipairs(pals) do if p.name:find(words, 1, true) then l[p.id] = true end end; return l, n, farm
end
local page, rows, wanted, farms, last, wait, failed = nil, nil, nil, {}, "", 0, false
local function find() for _, w in ipairs(FindAllOf("WBP_Paldex_C") or {}) do if ok(w) and w:IsVisible() then return w end end end
local function readRows()
  rows = {}; local lost = 0
  page.WBP_PaldexScrollList.CreatedChildren:ForEach(function(_, x) local w = x:get(); if ok(w) then local out = {}; w:GetCharacterID(out); local id = out.CharacterID and out.CharacterID:ToString(); if id then rows[#rows + 1] = { w = w, id = id:lower(), key = w:GetAddress() } else lost = lost + 1 end end end)
  say(#rows .. " rows in the Palpedia, " .. lost .. " without a Pal"); if #rows == 0 then error("no rows") end
end
local function shown(w, on, hidden) if ok(w) and (w:GetVisibility() ~= COLLAPSED) ~= on then w:SetVisibility(on and 4 or hidden or COLLAPSED) end end
local function apply()   -- again and again while an item is typed: the game's own search, which knows only names, hides the rows after Enter
  local loose = 0; for _, r in ipairs(rows) do if ok(r.w) then local on = wanted[r.id] == true; if on and not ok(r.w:GetParent()) then page.WBP_PaldexScrollList:DisplayChild(r.w); loose = loose + 1 end
    if on ~= (r.w:GetVisibility() ~= COLLAPSED) then r.w:SetVisibility(on and r.look or COLLAPSED) end end end
  if loose > 0 then say(loose .. " rows put back in the list") end
  shown(page.CanvasPanel_NoItemDisplay, false); shown(page.CanvasPanel_NoListItemHide_01, true); shown(page.CanvasPanel_NoListItemHide_02, true)
end
-- the farming icon to the right of the name, on the cards of Pals that make the item at the ranch
local FARM, SIZE, icons, nameOf, noIcons = "/Game/Pal/Texture/UI/InGame/T_icon_palwork_12.T_icon_palwork_12", 26, { on = {} }, nil, false
local function kindOf(o) return o:GetClass():GetFName():ToString() end
local function findName()   -- which part of a card holds the name: the one that says what the Pal is called
  local called = {}; for _, p in ipairs(pals) do called[p.id] = p.name end; local parts = {}
  local c = rows[1].w:GetClass(); c:ForEachProperty(function(p) if p:GetClass():GetFName():ToString() == "ObjectProperty" then parts[#parts + 1] = p:GetFName():ToString() end end)
  for _, r in ipairs(rows) do if ok(r.w) and called[r.id] then for _, n in ipairs(parts) do local o = r.w[n]
    if type(o) == "userdata" or type(o) == "table" then if ok(o) and kindOf(o):find("Text") and o.GetText then local good, t = pcall(function() return o:GetText():ToString():lower() end); if good and t == called[r.id] then return n end end end end end end
  error("no name on the cards, parts: " .. table.concat(parts, ","))
end
local function makeIcon(r)
  local w = r.w[nameOf]; local t = w; if not ok(t) then error("no name") end
  while ok(w) and ok(w.Slot) and not ({ CanvasPanelSlot = 1, HorizontalBoxSlot = 1, OverlaySlot = 1 })[kindOf(w.Slot)] do w = w:GetParent() end; if not (ok(w) and ok(w.Slot) and ok(w:GetParent())) then error("no place beside the name") end
  local kind, panel, from = kindOf(w.Slot), w:GetParent(), w.Slot
  local i = StaticConstructObject(StaticFindObject("/Script/UMG.Image"), r.w.WidgetTree); local pic = StaticFindObject(FARM); if not ok(pic) then LoadAsset(FARM); pic = StaticFindObject(FARM) end; if not ok(i) or not ok(pic) then error("no picture") end
  i:SetBrushFromTexture(pic, false); i:SetDesiredSizeOverride({ X = SIZE, Y = SIZE }); i:SetVisibility(COLLAPSED); local x = { i = i, text = t, kind = kind }
  if kind == "HorizontalBoxSlot" then x.slot = panel:AddChildToHorizontalBox(i); x.slot:SetPadding({ Left = 6, Top = 0, Right = 0, Bottom = 0 }); x.slot:SetVerticalAlignment(2)
  elseif kind == "OverlaySlot" then local p = from.Padding; x.left = p.Left; x.slot = panel:AddChildToOverlay(i); x.slot:SetHorizontalAlignment(1); x.slot:SetVerticalAlignment(2)
  else local a, p, z, al = from:GetAnchors(), from:GetPosition(), from:GetSize(), from:GetAlignment(); if from.bAutoSize then z = w:GetDesiredSize() end; x.left = p.X - al.X * z.X; x.y = p.Y + (0.5 - al.Y) * z.Y
    x.slot = panel:AddChildToCanvas(i); x.slot:SetAnchors({ Minimum = { X = a.Minimum.X, Y = a.Minimum.Y }, Maximum = { X = a.Minimum.X, Y = a.Minimum.Y } }); x.slot:SetAlignment({ X = 0, Y = 0.5 }); x.slot:SetAutoSize(false); x.slot:SetSize({ X = SIZE, Y = SIZE }); x.slot:SetZOrder(50) end
  if not icons.told then icons.told = true; say("farming icon beside " .. nameOf .. ", in a " .. kind .. string.format(", left %.0f, name %.0f wide", x.left or 0, t:GetDesiredSize().X)) end
  return x
end
local function place(x)   -- the name has a width only once the card was drawn
  if x.kind == "HorizontalBoxSlot" then return end; local wide = x.text:GetDesiredSize().X; if wide == x.wide then return end; x.wide = wide
  if x.kind == "OverlaySlot" then x.slot:SetPadding({ Left = x.left + wide + 6, Top = 0, Right = 0, Bottom = 0 }) else x.slot:SetPosition({ X = x.left + wide + 6, Y = x.y }) end
end
local function farmIcons()   -- shown while an item is searched, gone with the search
  if icons.page ~= page:GetAddress() then icons = { on = {}, page = page:GetAddress(), told = icons.told } end; if not rows then return end
  for _, r in ipairs(rows) do local want, x = wanted ~= nil and farms[r.id] or false, icons.on[r.key]
    if want and not x and ok(r.w) then nameOf = nameOf or findName(); x = makeIcon(r); icons.on[r.key] = x end
    if x and ok(x.i) then if want then place(x) end; if want ~= x.want then x.want = want; x.i:SetVisibility(want and 3 or COLLAPSED) end end end
end
-- the Pal's page: how many of each item it drops and how likely, at the right end of the item's bar
local info = { told = {} }   -- id: the Pal shown, age: ticks since it changed, item: which part of a bar is the item's name, made: the texts added, by bar
local DROP = "WBP_Paldex_DropItem_C"
local function says(o) return o:GetText():ToString() end
local function partsOf(o) local l = {}; o:GetClass():ForEachProperty(function(p) if p:GetClass():GetFName():ToString() == "ObjectProperty" then l[#l + 1] = p:GetFName():ToString() end end); return l end
local function nameIn(d, p)   -- the part that says one of this Pal's items
  local seen = {}; for _, n in ipairs(partsOf(d)) do local x = d[n]
    if (type(x) == "userdata" or type(x) == "table") and ok(x) and x.GetClass and kindOf(x):find("Text") then local t = says(x); seen[#seen + 1] = n .. " '" .. t .. "'"; if p.items[t:lower()] then return n end end end
  if not info.odd then info.odd = true; say("amounts: no known item in a bar of " .. p.name .. ": " .. table.concat(seen, ", ")) end
end
local function makeAmount(d, name)
  local w, home, kind = name, nil, nil; for _ = 1, 12 do w = w:GetParent(); if not ok(w) then break end; local k = kindOf(w); if k == "CanvasPanel" or k == "Overlay" then home = w; kind = k elseif k == "HorizontalBox" and not home then home = w; kind = k end end   -- the outermost one is as wide as the bar
  if not home then error("no place in the bar") end
  local t = StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"), d.WidgetTree); if not ok(t) then error("no text made") end; local font = name.Font
  t:SetFont({ FontObject = font.FontObject, TypefaceFontName = font.TypefaceFontName, Size = 14 }); t:SetColorAndOpacity({ SpecifiedColor = { R = 0.62, G = 0.8, B = 0.82, A = 1 }, ColorUseRule = 0 }); t:SetJustification(2); t:SetVisibility(3)
  if kind == "CanvasPanel" then local at = home:AddChildToCanvas(t); at:SetAutoSize(true); at:SetAnchors({ Minimum = { X = 1, Y = 0.5 }, Maximum = { X = 1, Y = 0.5 } }); at:SetAlignment({ X = 1, Y = 0.5 }); at:SetPosition({ X = -12, Y = 0 }); at:SetZOrder(50)
  elseif kind == "Overlay" then local at = home:AddChildToOverlay(t); at:SetHorizontalAlignment(3); at:SetVerticalAlignment(2); at:SetPadding({ Left = 0, Top = 0, Right = 12, Bottom = 0 })
  else local at = home:AddChildToHorizontalBox(t); at:SetSize({ Value = 1, SizeRule = 1 }); at:SetVerticalAlignment(2); at:SetPadding({ Left = 8, Top = 0, Right = 12, Bottom = 0 }) end
  if not info.placed then info.placed = true; say("amounts: shown in a " .. kind .. " " .. home:GetFName():ToString() .. ", beside " .. info.item) end
  return { t = t }
end
local function amounts()
  local id = page.nowRenderCharacterID:ToString():lower(); local here = page:GetAddress(); if info.page ~= here then info.page = here; info.made = {}; info.id = nil end
  if id ~= info.id then info.id = id; info.age = 0 end; info.age = info.age + 1; if info.age ~= 2 and info.age ~= 5 and info.age ~= 12 then return end   -- a few looks after another Pal is chosen, then nothing until the next
  local p, n = byId[id], 0; if not p then return end
  for _, d in ipairs(FindAllOf(DROP) or {}) do if ok(d) and d:IsVisible() then
    info.item = info.item or nameIn(d, p)
    if info.item then local name = d[info.item]; local words = says(name); local much = p.much[words:lower()]; local key = d:GetAddress(); local x = info.made[key]; if x and not ok(x.t) then x = nil end
      if much and not x then x = makeAmount(d, name); info.made[key] = x end; if much then n = n + 1 end
      if x and x.words ~= (much or "") then x.words = much or ""; x.t:SetText(FText(x.words)) end
      if not much and info.age == 12 and not info.told[id .. words] then info.told[id .. words] = true; say("amounts: nothing known about '" .. words .. "' of " .. p.name) end end end end
  if n > 0 and not info.said then info.said = true; say("amounts: " .. n .. " shown for " .. p.name) end
end
local noAmounts = false
local function tryAmounts() if noAmounts then return end; local good, e = pcall(amounts); if not good then noAmounts = true; say("no amounts: " .. tostring(e)) end end
local function tryIcons() if noIcons then return end; local good, e = pcall(farmIcons); if not good then noIcons = true; say("no farming icons: " .. tostring(e)) end end
-- the pick list under the search bar
local MOST, HIGH, list, clicked, noList = 8, 30, nil, false, false
local function color(r, g, b, a) return { R = r, G = g, B = b, A = a or 1 } end
local function makeList()
  local w = page.PalEditableTextBox_Search; while ok(w) and not (ok(w.Slot) and w.Slot:GetClass():GetFName():ToString() == "CanvasPanelSlot") do w = w:GetParent() end; if not ok(w) then error("no place for it") end
  local canvas, at, tree = w:GetParent(), w.Slot, page.WidgetTree; local pos, size, side = at:GetPosition(), at:GetSize(), at:GetAlignment(); if at.bAutoSize then size = w:GetDesiredSize() end
  local x, y, wide = pos.X - side.X * size.X, pos.Y + (1 - side.Y) * size.Y + 4, math.max(220, math.min(size.X, 420)); local a = at:GetAnchors(); local anchors = { Minimum = { X = a.Minimum.X, Y = a.Minimum.Y }, Maximum = { X = a.Minimum.X, Y = a.Minimum.Y } }
  say(string.format("pick list at %.0f %.0f, %.0f wide, beside %s", x, y, wide, w:GetFName():ToString()))
  local function make(kind) local o = StaticConstructObject(StaticFindObject("/Script/UMG." .. kind), tree); if not ok(o) then error("no " .. kind) end; return o end
  local function put(o, px, py, pw, ph, z) local s = canvas:AddChildToCanvas(o); s:SetAnchors(anchors); s:SetAlignment({ X = 0, Y = 0 }); s:SetAutoSize(false); s:SetPosition({ X = px, Y = py }); s:SetSize({ X = pw, Y = ph }); s:SetZOrder(z); o:SetVisibility(COLLAPSED); return o end
  local l = { rows = {} }; l.edge = make("Image"); l.edge:SetColorAndOpacity(color(0.12, 0.55, 0.62)); put(l.edge, x - 1, y - 1, wide + 2, HIGH + 2, 200); local font = page.Text_EncountPalNumValue.Font
  for i = 1, MOST do local b, t = make("Image"), make("TextBlock"); put(b, x, y + (i - 1) * HIGH, wide, HIGH, 201); put(t, x + 12, y + (i - 1) * HIGH + 4, wide - 20, HIGH - 4, 202)
    t:SetFont({ FontObject = font.FontObject, TypefaceFontName = font.TypefaceFontName, Size = 14 }); l.rows[i] = { back = b, text = t } end
  l.wide = wide; l.page = page:GetAddress(); return l
end
local function showList(words)   -- items to choose from; none when a full item name is typed
  words = words:lower():match("^%s*(.-)%s*$"); local found = {}; if #words >= 2 and not isItem[words] then for _, first in ipairs({ true, false }) do for _, x in ipairs(names) do local k = x:lower(); if fits(k, words) and (k:find(words, 1, true) == 1) == first then found[#found + 1] = x end end end end
  if #found > 0 and not (list and list.page == page:GetAddress()) then list = makeList() end; if not list then return end
  local n = math.min(#found, MOST); list.edge:SetVisibility(n > 0 and 3 or COLLAPSED); if n > 0 then list.edge.Slot:SetSize({ X = list.wide + 2, Y = n * HIGH + 2 }) end
  for i, r in ipairs(list.rows) do r.item = i <= n and found[i] or nil; r.over = nil; r.back:SetVisibility(r.item and 0 or COLLAPSED); r.text:SetVisibility(r.item and 3 or COLLAPSED); if r.item then r.text:SetText(FText(r.item)) end end
end
local function pick(box)   -- lights the item under the mouse; a click writes it into the search bar
  local click = clicked; clicked = false; if not list then return end
  for _, r in ipairs(list.rows) do if r.item then local over = r.back:IsHovered(); if over ~= r.over then r.over = over; r.back:SetColorAndOpacity(over and color(0, 0.12, 0.4) or color(0.006, 0.02, 0.026)) end; if over and click then box:SetText(FText(r.item)); return end end end
end
local function tick()
  if not (ok(page) and page:IsVisible()) then if wanted then wanted = nil end; rows = nil; last = ""; wait = wait - 1; if wait > 0 then return end; wait = 3; page = find(); if not page then list = nil; return end; clicked = false; if icons.page == page:GetAddress() then readRows(); tryIcons(); page.WBP_PaldexScrollList:DisplayAll(); for _, r in ipairs(rows) do if ok(r.w) and r.w:GetVisibility() == COLLAPSED then r.w:SetVisibility(0) end end end end   -- left from a search that was open when the Palpedia closed
  local box = page.PalEditableTextBox_Search; if not ok(box) then error("no search bar") end
  if not noList then local good, e = pcall(pick, box); if not good then noList = true; say("no pick list: " .. tostring(e)) end end
  tryAmounts(); local words = box:GetText():ToString()
  if words ~= last then
    last = words; if not noList then local good, e = pcall(showList, words); if not good then noList = true; say("no pick list: " .. tostring(e)) end end; local before = wanted; local n; wanted, n, farms = matches(words); farms = farms or {}
    if wanted then if not rows then readRows() end; if not before then page.WBP_PaldexScrollList:DisplayAll(); for _, r in ipairs(rows) do local v = r.w:GetVisibility(); r.look = v ~= COLLAPSED and v or 0 end end; say('"' .. words .. '": ' .. n .. " Pals have it")
    elseif before then page.WBP_PaldexScrollList:DisplayAll(); for _, r in ipairs(rows) do if ok(r.w) and r.w:GetVisibility() == COLLAPSED then r.w:SetVisibility(r.look) end end; say("back to the game's own search"); tryIcons() end
  end
  if wanted then apply(); tryIcons() end
end
local TITLE, early = "/Game/Pal/Blueprint/UI/Title/WBP_TItle.WBP_TItle_C", true
local function preload()   -- when it does not work this early, it starts again once the Palpedia is open
  if loaded or not early or not (reader or ok(StaticFindObject(TITLE))) then return end
  local good, e = pcall(load); if not good then early = false; reader = nil; say("not read at the title screen: " .. tostring(e)) end
end
function M.tick(open)   -- ten times a second; open: the Palpedia tab is showing. While it is not, only the list is read, once
  if failed then return end; if not open then page = nil; rows = nil; wanted = nil; last = ""; wait = 0; clicked = false; preload(); return end
  local good, e = pcall(loaded and tick or load); if not good then failed = true; say("stopped: " .. tostring(e)) end
end
function M.click() clicked = page ~= nil end
return M

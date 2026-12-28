-- Pal Breeder: writes down the Pals in your Palbox as their pages load. It only reads; it changes nothing in the game or on the server.
-- Each world gets one file in this mod's data folder. A Pal that left the box drops off the list the next time its page is viewed.
-- Holding G at the Palbox opens it and goes through every page by itself, asking for each one the way opening that page does.
local DATA = debug.getinfo(1, "S").source:gsub("^@", ""):gsub("[Ss]cripts[\\/][^\\/]*$", "") .. "data/"
-- The server sends a Pal's details when its page is viewed, so every slot is checked in turn, a few pages at a time to stay smooth (all 32 pages in under 2 seconds).
local TICK, PAGES_PER_TICK, GONE_AFTER, REREAD = 100, 2, 3, 6   -- a missing Pal is believed gone after 3 looks; known Pals are read again every 6th round
local book, file, enum, lastError, box, wait, at, round, miss = {}, nil, nil, nil, nil, 0, 0, 0, {}
local HOLD, STAY, LEAVE = 10, 5, 30   -- ticks G must be held; shortest and longest stay on a page during a full read
local held, all = nil, nil
local BUSY, EXTRAS_EVERY = 600, 100   -- ticks at full speed after the Palbox or a change; ticks between looks at the party and the bases
local busy, beat, extrasAt, wasShown = BUSY, 0, -EXTRAS_EVERY, nil
local inSlot = {}   -- the Pal last seen in each slot: a page not on screen can still show a Pal that has moved, so only a slot that just changed may claim it
local function say(s) print("[PalBreeder] " .. s .. "\n") end
local function ok(o) return o and o:IsValid() or false end   -- nil and false are both "nothing"
local function guid(g) return string.format("%08x%08x%08x%08x", g.A & 0xffffffff, g.B & 0xffffffff, g.C & 0xffffffff, g.D & 0xffffffff) end
local NOBODY = string.rep("0", 32)
local function clean(s) return (tostring(s):gsub("[%c]", " ")) end
local function names(list) local o = {}; for i = 1, #list do o[#o + 1] = list[i]:ToString() end; return table.concat(o, ",") end
local function attacks(list)
  if not ok(enum) then enum = StaticFindObject("/Script/Pal.EPalWazaID") end; if not ok(enum) then return "" end
  local o = {}; for i = 1, #list do o[#o + 1] = (enum:GetNameByValue(list[i]):ToString():gsub("^.*::", "")) end; return table.concat(o, ",")
end
local mine
local function player()   -- a client only has its own controller; kept, because FindAllOf goes through every object of the game
  if ok(mine) and ok(mine.PlayerState) then return mine end; mine = nil
  for _, pc in ipairs(FindAllOf("PalPlayerController") or {}) do if ok(pc) and ok(pc.PlayerState) then mine = pc; return pc end end
end
local function storage()
  local pc = player(); local s = pc and pc.PlayerState.PalStorage; if ok(s) and ok(s.TargetContainer) then return s end
end
local function load(path)
  book = {}; local f = io.open(path, "r"); if not f then return end
  for line in f:lines() do local id, pg = line:match("^(%x+)\t(%d+)\t"); if id then book[id] = { page = tonumber(pg), line = line } end end; f:close()
end
local function save()
  local lines = {}; for _, r in pairs(book) do lines[#lines + 1] = r.line end; table.sort(lines)
  local f, e = io.open(file .. ".new", "w"); if not f then error("cannot write " .. file .. ": " .. tostring(e)) end
  f:write(table.concat(lines, "\n"), "\n"); f:close(); os.remove(file); assert(os.rename(file .. ".new", file)); say(#lines .. " Pals on the list")
end
-- The "Palbox Scan" line under the Palbox's own options: one more of the game's own option rows, in the same list. If any of it fails, scanning still works without it.
local COLLAPSED, SHOWN = 1, 4
local line, lineBox, options, lineWait, lineShown, lineFailed
local function try(what, fn) local good, e = pcall(fn); if not good and lineFailed ~= what then lineFailed = what; say("line: " .. what .. " failed: " .. tostring(e)) end; return good end
local WORDS, G_KEY = "Palbox Scan", "/Game/Pal/Texture/UI/KeyGuide/keyboard/T_KeyGuide_Keyboard_G.T_KeyGuide_Keyboard_G"
local wordsBack, unstick, freed
local function words(x) if ok(line) then try("words", function() line.BP_PalTextBlock_C_101:SetText(FText(x)) end) end end
local function text(w) return w.BP_PalTextBlock_C_101:GetText():ToString() end
local function makeLine()
  local pc = player(); if not pc then return end
  lineBox = options[1]:GetParent(); if not ok(lineBox) then return end
  local class = options[1].WBP_Ingame_Interact:GetClass()
  for i = 0, lineBox:GetChildrenCount() - 1 do local c = lineBox:GetChildAt(i); if ok(c) and c:GetClass():GetFullName() == class:GetFullName() then line = c end end   -- left from before a reload
  if not ok(line) then line = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(pc, class, pc); lineBox:AddChildToVerticalBox(line); say("line: added") end
  line:SetVisibility(COLLAPSED); lineShown = false
  words(WORDS); try("pictures", function() require("calculator").preload(lineBox) end)
end
local function atPalbox()
  for _, o in ipairs(options) do if ok(o) and o:GetVisibility() ~= COLLAPSED and text(o.WBP_Ingame_Interact):find("Palbox") then return true end end   -- shortcut: English game text only
  return false
end
local function showLine()
  if wordsBack then wordsBack = wordsBack - 1; if wordsBack <= 0 then wordsBack = nil; words(WORDS) end end
  lineWait = (lineWait or 0) - 1; if lineWait > 0 then return end; lineWait = 3
  if not options or not ok(options[1]) then line = nil; options = FindAllOf("WBP_PalInteractiveObjectIndicatorUI_C"); if not options or not ok(options[1]) then options = nil; lineWait = 30; return end end
  if not freed then freed = true; unstick() end   -- also clears one left from before a reload
  if not ok(line) then line = nil; makeLine(); if not line then lineWait = 30; return end end
  local want = atPalbox(); if want == lineShown then return end; lineShown = want
  if want then
    try("arrow", function() line.InteractArrow:SetVisibility(COLLAPSED) end)
    if not try("key", function()   -- the red "cannot use" cover of a new row becomes the G key, the size of the key next to it
      local g = StaticFindObject(G_KEY); if not ok(g) then LoadAsset(G_KEY); g = StaticFindObject(G_KEY) end; if not ok(g) then error("no G picture") end
      local size, i = options[1].WBP_Ingame_Interact.KeyGuide:GetDesiredSize(), line.Image_BlockInteract; local x, y = size.X, size.Y; if x < 8 or y < 8 then x, y = 32, 32 end
      i:SetBrushFromTexture(g, false); i:SetBrushTintColor({ SpecifiedColor = { R = 1, G = 1, B = 1, A = 1 }, ColorUseRule = 0 }); i:SetColorAndOpacity({ R = 1, G = 1, B = 1, A = 1 })
      local at, from = i.Slot, options[1].WBP_Ingame_Interact.KeyGuide.Slot; local l = from.LayoutData; local lo, hi, o, al = l.Anchors.Minimum, l.Anchors.Maximum, l.Offsets, l.Alignment   -- sit exactly where the F key sits
      say(string.format("line: F key anchors %.2f %.2f to %.2f %.2f, offsets %.1f %.1f %.1f %.1f, alignment %.2f %.2f, fits itself %s, drawn %.0f x %.0f", lo.X, lo.Y, hi.X, hi.Y, o.Left, o.Top, o.Right, o.Bottom, al.X, al.Y, tostring(from.bAutoSize), x, y))
      if not from.bAutoSize then x, y = o.Right, o.Bottom end
      at:SetAutoSize(false); at:SetAnchors({ Minimum = { X = lo.X, Y = lo.Y }, Maximum = { X = hi.X, Y = hi.Y } }); at:SetAlignment({ X = al.X, Y = al.Y }); at:SetOffsets({ Left = o.Left, Top = o.Top, Right = x, Bottom = y })
      i:SetVisibility(SHOWN)
    end) then pcall(function() line.Image_BlockInteract:SetVisibility(COLLAPSED) end); words("[G] " .. WORDS) end
  end
  line:SetVisibility(want and SHOWN or COLLAPSED); if want then try("open", function() line:AnmEvent_Open() end) end
end
local function fill(on)   -- the game's own hold animation
  if not ok(line) or not lineShown then return end
  if on then try("gauge", function() line:AnmEvernt_LongPush_withGauge(HOLD * TICK / 1000) end) else try("gauge end", function() line:AnmEvent_Reset_ForOpen(); line:AnmEvent_Open() end) end
end
local function name(o) return ok(o) and (o:GetClass():GetFName():ToString() .. " " .. o:GetFName():ToString()) or "none" end
-- The Palbox window: opened the way the F option does it, then turned page by page so the scan can be watched. If it does not open, the scan runs without it.
local OPEN_WAIT = 30
local function showing(m) return ok(m) and m:IsVisible() end
local function window() for _, m in ipairs(FindAllOf("WBP_PalStorageMenu_C") or {}) do if showing(m) then return m end end end
local function option(c, what)   -- press or let go of the first option (F). Game versions differ in how many settings these take, so ask the function and leave the extra ones off
  return try(what, function()
    local args, told = {}, {}
    c[what]:ForEachProperty(function(p)
      local kind, called = p:GetClass():GetFName():ToString(), p:GetFName():ToString(); told[#told + 1] = kind .. " " .. called; if called == "ReturnValue" then return end
      if #args == 0 then args[1] = 1 elseif kind == "BoolProperty" then args[#args + 1] = false elseif kind == "NameProperty" then args[#args + 1] = FName("None") elseif kind == "StructProperty" then args[#args + 1] = {}
      elseif kind == "InterfaceProperty" or kind == "ObjectProperty" then error("needs an object: " .. table.concat(told, ", ")) else args[#args + 1] = 0 end
    end)
    say("window: " .. what .. "(" .. table.concat(told, ", ") .. ")"); c[what](c, table.unpack(args))
  end)
end
local function letGo() local c = all.press; all.press = nil; if ok(c) then option(c, "EndTriggerInteract") end end
function unstick()   -- the F prompt (also a mount's "Ride") could stay filled in after the mod's own press of F
  try("unstick", function()
    local pc = player(); local pawn = pc and pc.Pawn or nil; local c = ok(pawn) and pawn.InteractComponent or nil
    if ok(c) and not pc:IsInputKeyDown({ KeyName = FName("F") }) then local still = c:GetTriggeringActionType(); say("window: F still pressed: " .. tostring(still)); if still ~= 0 then option(c, "EndTriggerInteract") end end
    local n = 0; for _, w in ipairs(FindAllOf("WBP_Ingame_Interact_C") or {}) do if ok(w) and w:IsVisible() then n = n + 1; w:AnmEvent_Reset_ForOpen(); w:AnmEvent_Open() end end; say("window: " .. n .. " key prompts reset")   -- every key prompt on screen: the mount's is not in the Palbox's list
  end)
end
local function each(o, f) local c = o:GetClass(); while ok(c) do c:ForEachFunction(function(x) f(x:GetFName():ToString(), x) end); c = c:GetSuperStruct() end end   -- every function it has, inherited ones too
local function findTurner()   -- the window's "go to page", or else what its E key does
  local box = all.menu.WBP_IngameMenu_PalBox; local list = box.WBP_BoxPalList; local places, best = { all.menu, box, list, list.WBP_BoxPalListBase }, nil
  for _, o in ipairs(FindAllOf("PalUIPalBoxBase") or {}) do if showing(o) then places[#places + 1] = o end end
  for _, o in ipairs(places) do if ok(o) then
    each(o, function(n, x)
      local low = n:lower(); if not low:find("page") or low:find("delegate") then return end
      local inputs = 0; pcall(function() x:ForEachProperty(function(y) local p = y:GetFName():ToString(); if not p:find("^CallFunc") and not p:find("^K2Node") and not p:find("^Temp") then inputs = inputs + 1 end end) end)
      if n == "SetPagePalBoxList" then best = { o = o, n = n, to = true } elseif not best and inputs == 0 and low:find("next") then best = { o = o, n = n } end
    end)
  end end
  say("window: page control " .. (best and name(best.o) .. " " .. best.n or "NOT found")); return best or {}
end
local function title(pg)   -- "Box N" and the slider
  try("title", function()
    local base = all.menu.WBP_IngameMenu_PalBox.WBP_BoxPalList.WBP_BoxPalListBase; if not ok(base) then error("not found") end
    if not all.first then local got = {}; local back = base:GetCurrentPage(got); local n = type(back) == "number" and back; for _, v in pairs(got) do if type(v) == "number" then n = v end end; say("window: page number at the start " .. tostring(n)); all.first = n == 1 and 1 or 0 end
    base:SetCurrentPageNum_WithoutEvent(pg + all.first)
  end)
end
local function turn(pg)
  if not showing(all.menu) then return end
  try("page", function() all.turner = all.turner or findTurner(); local t = all.turner; if not ok(t.o) then return end; if t.to then t.o[t.n](t.o, pg) elseif all.pg then t.o[t.n](t.o) end end)
  if all.turner and all.turner.to then title(pg) end
end
-- A highlight runs over the Pals one by one, with the look the game gives the one under the mouse. Only for show: a page's Pals are really read all at once.
local FRAME_MS, TAIL, SHOW_STAY, SHOW_MOST, noGlow = 25, 4, 6, 15, false   -- a page stays up until the highlight is through, 6 to 15 ticks
local function light(c, on)
  local w = c.w; if not ok(w) or (c.on or false) == on then return end; c.on = on
  if on then w:PlayFocusAnim(w) else w:PlayUnfocusAnim(w) end
  w:SetRenderScale(on and { X = 1.15, Y = 1.15 } or { X = 1, Y = 1 })
  for _, k in ipairs({ "FocusedFrame", "Overlay_Select" }) do local p = w[k]; if ok(p) then
    if on then c[k] = { p:GetVisibility(), p:GetRenderOpacity() }; p:SetVisibility(SHOWN); p:SetRenderOpacity(1)
      if not all.told then say(string.format("window: %s was visibility %s opacity %s", k, tostring(c[k][1]), tostring(c[k][2]))) end
    elseif c[k] then p:SetVisibility(c[k][1]); p:SetRenderOpacity(c[k][2]) end
  end end; all.told = true
end
local function lightsOut()
  local lit = all.lit; all.lit = {}; if noGlow or not lit or not showing(all.menu) then return end
  noGlow = not try("highlight", function() for _, c in ipairs(lit) do light(c, false) end end)
end
local ROW = 6
local function zigzag(n) local row, col = (n - 1) // ROW, (n - 1) % ROW; if row % 2 == 1 then col = ROW - 1 - col end; return row * ROW + col + 1 end   -- right along one row, back along the next
local function plain(w) if type(w) == "userdata" and w.get then pcall(function() w = w:get() end) end; return w end
local function answer(o, f)   -- an object a game function hands back, whichever way it does that
  local got = {}; local back = plain(o[f](o, got)); if ok(back) then return back end
  for _, v in pairs(got) do v = plain(v); if ok(v) then return v end end
end
local function byTarget()   -- the buttons are looked up again for each page: one kept from an earlier page may be gone, and touching it crashes the game
  -- match the slots drawn on screen to this page's places in the box; the game's own list of them goes empty once a page has turned
  local slots, per, where, found, n = box.TargetContainer.SlotArray, box.SlotNumInPage, {}, {}, 0
  for i = 1, per do local x = slots[all.pg * per + i]; if ok(x) then where[x:GetAddress()] = i end end
  if all.tries == 1 or all.tries > 2 then all.pool = {}; for _, w in ipairs(FindAllOf("WBP_PalCommonCharacterSlotButton_C") or {}) do if ok(w) and w:IsVisible() then all.pool[#all.pool + 1] = w end end end
  local failed; for _, w in ipairs(all.pool) do if ok(w) then
    local good, e = pcall(function() local x = answer(w, "GetTargetSlot"); local i = x and where[x:GetAddress()]; if i and not found[i] then found[i] = w; n = n + 1 end end); if not good then failed = e end
  end end
  return found, n, #all.pool .. " drawn, " .. n .. " matched" .. (failed and ", " .. tostring(failed) or "")
end
local function byList()   -- what the scrolling list says it is showing
  local list = all.menu.WBP_IngameMenu_PalBox.WBP_BoxPalList.WBP_BoxPalListBase.WBP_BoxPalScrollList
  local got = list:GetDisplayedEntryWidgets(); local found, n = {}, 0; for i = 1, #got do local w = plain(got[i]); if ok(w) then n = n + 1; found[n] = w end end; return found, n, n .. " entries"
end
local function findCells()
  all.tries = all.tries + 1; local notes = {}
  for _, way in ipairs({ { "target", byTarget }, { "list", byList } }) do
    local good, found, n, note = pcall(way[2]); notes[#notes + 1] = way[1] .. ": " .. tostring(good and note or found)
    if good and n > 0 then if all.way ~= way[1] then all.way = way[1]; say("window: slots found by " .. table.concat(notes, "; ")) end; return found end
  end
  if all.tries >= 8 then all.swept = true; if not all.toldNone then all.toldNone = true; say("window: no slots to light up, " .. table.concat(notes, "; ")) end end
end
local function sweep()
  if noGlow or not all or not all.menu or all.opening or not all.step or all.swept or not showing(all.menu) then return end
  noGlow = not try("highlight", function()
    if all.step == 0 then all.cells = findCells(); if not all.cells then return end end
    all.step = all.step + 1; if all.step > TAIL and all.lit[1] then light(table.remove(all.lit, 1), false) end
    local w = all.step <= box.SlotNumInPage and all.cells[zigzag(all.step)]; if w then local c = { w = w }; all.lit[#all.lit + 1] = c; light(c, true) end
    if all.step >= box.SlotNumInPage + TAIL then while all.lit[1] do light(table.remove(all.lit, 1), false) end; all.swept = true end
  end)
end
-- The words over the open Palbox while it is being scanned: the game's own "new area" banner (glow, line, diamond). If that cannot be used, plain glowing words.
local PLACE, noBanner, noPlace = "/Game/Pal/Blueprint/UI/UserInterface/InGame/PlaceName/WBP_IngamePlaceName.WBP_IngamePlaceName_C", false, false
local CENTER = { Minimum = { X = 0.5, Y = 0.5 }, Maximum = { X = 0.5, Y = 0.5 } }
local function shadow(t, by) t:SetShadowOffset({ X = by, Y = by }); t:SetShadowColorAndOpacity({ R = 0, G = 0.02, B = 0.05, A = 0.85 }) end   -- lifts the words off the Pals behind them
local function glowText(outer, x, size)   -- white, slanted, pale blue glow, like the banner
  local from = line.BP_PalTextBlock_C_101.Font
  local t = StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"), outer); if not ok(t) then error("no text made") end
  t:SetFont({ FontObject = from.FontObject, TypefaceFontName = from.TypefaceFontName, Size = size, OutlineSettings = { OutlineSize = 3, OutlineColor = { R = 0.3, G = 0.8, B = 1, A = 0.35 } } })
  t:SetColorAndOpacity({ SpecifiedColor = { R = 1, G = 1, B = 1, A = 1 }, ColorUseRule = 0 }); t:SetJustification(1); t:SetText(FText(x)); t:SetRenderShear({ X = -12, Y = 0 }); shadow(t, 2); t:SetVisibility(3); return t   -- 3: the mouse goes through it
end
local function isCanvas(p) return ok(p) and p:GetClass():GetFName():ToString() == "CanvasPanel" end
local function layout(slot)
  local l = slot.LayoutData; local lo, hi, o, al = l.Anchors.Minimum, l.Anchors.Maximum, l.Offsets, l.Alignment
  return string.format("at %.0f %.0f size %.0f %.0f anchors %.2f %.2f to %.2f %.2f alignment %.2f %.2f fits itself %s", o.Left, o.Top, o.Right, o.Bottom, lo.X, lo.Y, hi.X, hi.Y, al.X, al.Y, tostring(slot.bAutoSize))
end
-- Light running along the banner's line: in from both ends, swelling in the diamond, back out, and again
local GLOW, CORE = { 1, 0.42, 0.12 }, { 1, 0.62, 0.15 }   -- soft orange, and a brighter one for inside the diamond
local RUN, HIT, REST, REACH, LONG, noPulse = 32, 14, 4, 430, 170, false   -- frames the light runs one way, swells, pauses outside; how far out it goes; longest part of a streak
local function makePulse(w, panel, mark)
  local l = mark.Slot.LayoutData; local lo, o, al = l.Anchors.Minimum, l.Offsets, l.Alignment; local x, y = o.Left + (0.5 - al.X) * o.Right, o.Top + (0.5 - al.Y) * o.Bottom
  local c = mark.ColorAndOpacity; local g = { mark = mark, n = 0, bits = {}, was = { c.R, c.G, c.B, c.A } }
  local function image(alpha)
    local i = StaticConstructObject(StaticFindObject("/Script/UMG.Image"), w.WidgetTree); i:SetColorAndOpacity({ R = GLOW[1], G = GLOW[2], B = GLOW[3], A = alpha }); i:SetVisibility(3); i:SetRenderOpacity(0)
    local at = panel:AddChildToCanvas(i); at:SetAutoSize(false); at:SetAnchors({ Minimum = { X = lo.X, Y = lo.Y }, Maximum = { X = lo.X, Y = lo.Y } }); at:SetPosition({ X = x, Y = y }); at:SetZOrder(1001); return i, at
  end
  local core, mid = image(1); core:SetColorAndOpacity({ R = CORE[1], G = CORE[2], B = CORE[3], A = 1 }); mid:SetAlignment({ X = 0.5, Y = 0.5 }); mid:SetSize({ X = 10, Y = 10 }); core:SetRenderTransformAngle(45); g.core = core   -- the inside of the diamond
  for side = -1, 1, 2 do for _, b in ipairs({ { LONG, 2, 0.35 }, { 90, 3, 0.6 }, { 34, 5, 1 } }) do   -- a streak: long and faint to short and bright, front ends together
    local i, at = image(b[3]); at:SetAlignment({ X = side < 0 and 1 or 0, Y = 0.5 }); at:SetSize({ X = b[1], Y = b[2] })
    g.bits[#g.bits + 1] = { i = i, side = side, long = b[1] }
  end end
  all.glow = g; say("window: light on the line")
end
local function pulse()
  local g = all and all.glow; if noPulse or not g or not ok(all.banner) or not showing(all.menu) then return end
  noPulse = not try("pulse", function()
    local n = g.n % (RUN + HIT + RUN + REST); g.n = g.n + 1; local out = n >= RUN + HIT
    local t = out and math.max(0, 1 - (n - RUN - HIT) / RUN) or math.min(n / RUN, 1); local far, k = REACH * (1 - t * t) + 14, n - RUN   -- fastest near the diamond
    local bright = (k < 0 or out) and math.min(1, t * 2.5) or math.max(0, 1 - k / 5)
    for _, b in ipairs(g.bits) do if ok(b.i) then b.i:SetRenderTranslation({ X = b.side * (far + (out and LONG - b.long or 0)), Y = 0 }); b.i:SetRenderOpacity(bright) end end   -- the bright end leads both ways
    local size = k < 0 and 0 or math.min(1, (k + 1) / 7); local left = k < 7 and size or math.max(0, 1 - (k - 7) / 18)   -- fills in 7 frames, then fades while the light runs out
    for _, x in ipairs(g.words or {}) do if ok(x) then x:SetRenderScale({ X = 1 + 0.06 * left, Y = 1 + 0.06 * left }); x:SetColorAndOpacity({ SpecifiedColor = { R = 1, G = 1 - 0.2 * left, B = 1 - 0.5 * left, A = 1 }, ColorUseRule = 0 }) end end   -- the title and the Esc line beat with the diamond and warms up a little
    if ok(g.core) then g.core:SetRenderScale({ X = size, Y = size }); g.core:SetRenderOpacity(left) end
    if ok(g.mark) then
      g.mark:SetRenderScale({ X = 1 + 0.8 * left, Y = 1 + 0.8 * left })
      local function mix(i) return g.was[i] + (GLOW[i] - g.was[i]) * left end; g.mark:SetColorAndOpacity({ R = mix(1), G = mix(2), B = mix(3), A = g.was[4] })
    end
  end)
end
local function placeBanner(box)
  local class = StaticFindObject(PLACE); if not ok(class) then LoadAsset((PLACE:gsub("%..*$", ""))); class = StaticFindObject(PLACE) end; if not ok(class) then error("banner not found") end
  local w = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(all.pc, class, all.pc); if not ok(w) then error("banner not made") end
  local at = box.CanvasPanel_0:AddChildToCanvas(w); at:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); at:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 })   -- the whole window, so it lies over the info panel too
  at:SetZOrder(1000); w:SetVisibility(3)
  all.banner = w   -- from here on it is taken away again whatever happens
  local title, anims = nil, {}
  class:ForEachProperty(function(p) pcall(function()
    local n = p:GetFName():ToString(); local o = w[n]; if not ok(o) then return end; local kind = o:GetClass():GetFName():ToString()
    if kind == "WidgetAnimation" then local len = o:GetEndTime(); anims[#anims + 1] = { o = o, n = n, len = len }
    elseif kind:find("Text") then if n == "Text_RegionName" then title = o; o:SetText(FText("Palbox Scanning")) end
    end
  end) end)
  if not title then error("banner has no text") end
  try("center", function()   -- title, line and diamond sit together in one panel: put that in the middle
    local block = title:GetParent(); if not isCanvas(block) or not isCanvas(block:GetParent()) then say("window: banner block is in " .. name(block:GetParent())); return end
    local to = block.Slot; local l = to.LayoutData; say("window: banner block " .. layout(to))
    if not to.bAutoSize and (l.Anchors.Minimum.X ~= l.Anchors.Maximum.X or l.Anchors.Minimum.Y ~= l.Anchors.Maximum.Y) then return end   -- stretched: its size would be lost
    to:SetPosition({ X = l.Offsets.Left - 60, Y = l.Offsets.Top + 100 })   -- shortcut: the middle of the Pals, measured from Tyler's screenshots; measure again if the game moves its Palbox window
  end)
  local pick, closes; for _, a in ipairs(anims) do local low = a.n:lower(); if low:find("close") or low:find("out") or low:find("end") then closes = true elseif not pick or low:find("open") or low:find("start") then pick = a end end
  if pick then w:PlayAnimation(pick.o, 0, 1, 0, 1, false); all.hold = not closes and { o = pick.o, at = math.min(1.5, pick.len / 2) } or nil end   -- one animation that also fades out is stopped halfway, so the words stay
  try("esc words", function()
    local mark = w.BaseLineC; local panel = ok(mark) and mark:GetParent() or nil; if not ok(panel) or not panel:GetClass():GetFName():ToString():find("CanvasPanel") then panel = nil end   -- the diamond
    local t = glowText((panel and w or box).WidgetTree, "(Esc to cancel)", 22); all.escWords = t; shadow(t, 3); local to = (panel or box.CanvasPanel_0):AddChildToCanvas(t); to:SetAutoSize(true); to:SetZOrder(1001); to:SetAlignment({ X = 0.5, Y = 0 })
    if panel then
      local l = mark.Slot.LayoutData; local lo, hi, o, al = l.Anchors.Minimum, l.Anchors.Maximum, l.Offsets, l.Alignment
      if not all.toldMark then all.toldMark = true; say(string.format("window: diamond at %.0f %.0f size %.0f %.0f anchors %.2f %.2f to %.2f %.2f alignment %.2f %.2f", o.Left, o.Top, o.Right, o.Bottom, lo.X, lo.Y, hi.X, hi.Y, al.X, al.Y)) end
      to:SetAnchors({ Minimum = { X = lo.X, Y = lo.Y }, Maximum = { X = lo.X, Y = lo.Y } }); to:SetPosition({ X = o.Left + (0.5 - al.X) * o.Right, Y = o.Top + (1 - al.Y) * o.Bottom + 4 })
    else to:SetAnchors(CENTER); to:SetPosition({ X = 0, Y = 90 }); all.esc = t; say("window: diamond not found") end
  end)
  try("shadow", function() shadow(title, 5) end)
  if isCanvas(w.BaseLineC:GetParent()) then noPulse = noPulse or not try("pulse", function() makePulse(w, w.BaseLineC:GetParent(), w.BaseLineC); all.glow.words = { title, all.escWords } end) end
  say("window: game banner shown" .. (pick and ", playing " .. pick.n or ""))
end
-- A misty layer over the whole window while scanning. It also catches the mouse, so no Pal is moved halfway through; Esc still works.
local noHaze = false
local function hazeOff() local h = all and all.haze; if all then all.haze = nil end; if ok(h) then pcall(function() h:SetVisibility(COLLAPSED); h:RemoveFromParent() end) end end
local function haze()
  if noHaze or not all or not all.menu or all.opening or all.cancel or not showing(all.menu) then return end
  noHaze = not try("haze", function()
    if not all.haze then
      local box = all.menu.WBP_IngameMenu_PalBox; local h = StaticConstructObject(StaticFindObject("/Script/UMG.Image"), box.WidgetTree); if not ok(h) then error("not made") end
      h:SetColorAndOpacity({ R = 0.015, G = 0.05, B = 0.075, A = 0.55 }); h:SetRenderOpacity(0); h:SetVisibility(0)   -- 0: seen by the mouse
      all.haze = h; all.mist = 0; local at = box.CanvasPanel_0:AddChildToCanvas(h); at:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); at:SetOffsets({ Left = -3000, Top = -3000, Right = -3000, Bottom = -3000 }); at:SetZOrder(990); say("window: haze on")
    elseif all.mist < 1 and ok(all.haze) then all.mist = math.min(1, all.mist + 0.08); all.haze:SetRenderOpacity(all.mist) end   -- fades in
  end)
  if noHaze then hazeOff() end
end
local banner
banner = function(on)
  if noBanner or not all then return end
  noBanner = not try("banner", function()
    if not on then all.glow = nil; for _, k in ipairs({ "banner", "esc" }) do if ok(all[k]) then all[k]:RemoveFromParent() end; all[k] = nil end; return end
    if not all.banner then
      local box = all.menu.WBP_IngameMenu_PalBox; all.beat = 0
      if not noPlace then noPlace = not try("game banner", function() placeBanner(box) end); if noPlace then banner(false) end end
      if noPlace then
        all.banner = glowText(box.WidgetTree, "Palbox Scanning\n(Esc to cancel)", 40); local at = box.CanvasPanel_0:AddChildToCanvas(all.banner)
        at:SetAutoSize(true); at:SetAnchors(CENTER); at:SetAlignment({ X = 0.5, Y = 0.5 }); at:SetPosition({ X = 0, Y = 0 }); at:SetZOrder(1000); say("window: words shown")
      end
    end
    all.beat = all.beat + 1; if all.hold and all.beat * TICK / 1000 >= all.hold.at and ok(all.banner) then all.banner:PauseAnimation(all.hold.o); all.hold = nil end
  end)
end
local function ask(pg) if all.menu then lightsOut(); turn(pg); all.step = 0; all.tries = 0; all.swept = false else words(string.format("Scanning page %d of %d (Esc to stop)", pg + 1, all.pages)) end; all.pg = pg; all.ticks = 0; all.state:RequestPalBoxSyncPage_ToServer(pg) end
local function openWindow()
  all.opening = all.opening + 1
  if all.opening == 1 then
    local pawn = all.pc.Pawn; local c = ok(pawn) and pawn.InteractComponent or nil
    if ok(c) and options and ok(options[1]) and text(options[1].WBP_Ingame_Interact):find("Palbox Management") and option(c, "StartTriggerInteract") then all.press = c else all.opening = OPEN_WAIT end
  elseif all.opening == 3 then letGo() end
  all.menu = window(); if not all.menu and all.opening < OPEN_WAIT then return end
  letGo(); unstick(); all.opening = nil; say(all.menu and "window: open" or "window: did not open, scanning without it"); ask(0)
end
local function holdG()
  if not held then return end
  if not ok(held.pc) or not held.pc:IsInputKeyDown({ KeyName = FName("G") }) then held = nil; fill(false); return end   -- let go, or typing in chat
  if held.ticks == 0 then fill(true) end
  held.ticks = held.ticks + 1; if held.ticks < HOLD then return end
  local pc = held.pc; local state = pc.PlayerState; held = nil; fill(false); if all or not ok(box) or not ok(state) then return end
  all = { pc = pc, opening = 0, state = state, late = 0, pages = #box.TargetContainer.SlotArray // box.SlotNumInPage }; wordsBack = nil; say("full read started")
end
local function details(slot)   -- the Pal in a slot, if this PC has it
  local p = slot.ReplicateIndividualParameter; if ok(p) then return p end
  local h = slot.Handle; if ok(h) then p = h:TryGetIndividualParameter(); if ok(p) then return p end end
end
local unread = {}   -- Pals per Palbox page that are there but not on the list
local PARTY, BASES, extrasTold = 1000, 2000, {}   -- page numbers for Pals that are not in the Palbox
local function extras()   -- the party, and the workers of this player's guild's bases; looked up each time, nothing is kept
  local got, pc = {}, player(); local util = StaticFindObject("/Script/Pal.Default__PalUtility"); if not pc or not ok(util) then return got end
  local function add(what, pg, holder)
    local c = ok(holder) and holder.CharacterContainer or nil; if not ok(c) then return end; got[#got + 1] = { slots = c.SlotArray, pg = pg }
    if not extrasTold[pg] then extrasTold[pg] = true; say("extras: " .. what .. " " .. pg .. ", " .. #c.SlotArray .. " slots") end
  end
  local function part(what, f) local good, e = pcall(f); if not good and not extrasTold[what] then extrasTold[what] = true; say("extras: " .. what .. " not read: " .. tostring(e)) end end
  part("party", function() add("party", PARTY, plain(util:GetOtomoHolderComponent(pc))) end)
  part("bases", function()
    local u = pc.PlayerState.PlayerUId; local guild = plain(util:GetGuildByPlayerUId(pc, { A = u.A, B = u.B, C = u.C, D = u.D })); if not ok(guild) then return end; local ours = guid(guild.ID)
    for _, m in ipairs(FindAllOf("PalBaseCampModel") or {}) do if ok(m) and guid(m.GroupIdBelongTo) == ours then add("base", BASES + (m.ID.D & 0xffffffff) % 100000, m.WorkerDirector) end end
  end)
  return got
end
local function lookAt(slots, pg, per, every, extra)   -- extra: not a Palbox page but a list of its own, see extras. every: read all of them again; gives back whether the whole page was there
  if extra and not file then return false end   -- the Palbox says which world this is
  local seen, count, complete, changed, new = {}, 0, true, false, 0; local many, world = #slots, nil
  for i = 0, per - 1 do
    local n = extra and pg * 1000 + i + 1 or pg * per + i + 1; local at = extra and i + 1 or n; local slot = at <= many and slots[at] or nil; local there = ok(slot)
    if there and not world then local w = guid(slot.ContainerId.ID); if w == NOBODY then there = false else world = w end   -- the whole page is in one container: its full name is read once
    elseif there then local c = slot.ContainerId.ID; there = c.A ~= 0 or c.B ~= 0 or c.C ~= 0 or c.D ~= 0 end
    if not there then complete = false else
      local path = DATA .. world .. ".tsv"; if path ~= file and not extra then file = path; miss = {}; inSlot = {}; load(file) end
      local id = guid(slot.ReplicateHandleID.InstanceId)
      if id == NOBODY then inSlot[n] = nil else
        local known, fresh = book[id], inSlot[n] ~= id
        if known and known.n and known.n ~= n and not fresh then count = count + 1   -- the old copy of a moved Pal
        elseif not every and known and known.n == n and (round + n) % REREAD ~= 0 then seen[id] = true; count = count + 1 else
          local p = details(slot); local s = p and p.SaveParameter or nil; local kind = s and s.CharacterID:ToString() or "None"
          if kind == "None" or guid(p.IndividualId.InstanceId) ~= id then complete = false; if not known then new = new + 1 end else   -- the slot's Pal has not arrived yet
            local line = table.concat({ id, pg, i, clean(kind), s.Gender, s.Level, s.Rank, s.Talent_HP, s.Talent_Melee, s.Talent_Shot, s.Talent_Defense, names(s.PassiveSkillList), attacks(s.EquipWaza), attacks(s.MasteredWaza), clean(s.NickName:ToString()) }, "\t")
            seen[id] = true; count = count + 1; if not known or known.line ~= line then changed = true end; book[id] = { page = pg, line = line, n = n }; inSlot[n] = id
          end
        end
      end
    end
  end
  -- shortcut: a page with no Pals at all may just not have loaded, so its old Pals stay listed; use the game's own "page synced" signal if that ever matters
  if complete and count > 0 then for id, r in pairs(book) do if r.page == pg then
    if seen[id] then miss[id] = nil else miss[id] = (miss[id] or 0) + 1; if miss[id] >= GONE_AFTER then book[id] = nil; miss[id] = nil; changed = true end end
  end end end
  if not extra then unread[pg] = new end; if changed then if not extra then busy = BUSY end; save() end   -- working Pals gain levels all the time: that is no reason for full speed
  return complete
end
local function lookExtras(every) for _, x in ipairs(extras()) do lookAt(x.slots, x.pg, #x.slots, every, true) end end
local function look()
  if not ok(box) or not ok(box.TargetContainer) then
    box = nil; if all then hazeOff(); all = nil; words(WORDS) end; wait = wait - 1; if wait > 0 then return end; wait = 30; box = storage(); if not box then return end   -- searching is slow, so only every 3 seconds
  end
  local slots, per = box.TargetContainer.SlotArray, box.SlotNumInPage; if per < 1 then return end
  if all then
    if all.menu and not showing(all.menu) then all.cancel = true end   -- closed by Esc or any other way
    if all.cancel then hazeOff(); letGo(); unstick(); if ok(all.menu) then banner(false) end; if ok(all.state) then all.state:RequestPalBoxSyncPage_ToServer(0) end; say("full read cancelled on page " .. (all.pg or 0) + 1); all = nil; words("Scan cancelled"); wordsBack = 30; return end
    if not ok(all.state) then hazeOff(); all = nil; words(WORDS); return end
    if all.opening then openWindow(); return end
    all.ticks = all.ticks + 1; if all.menu then banner(true) end; local whole = lookAt(slots, all.pg, per, true); if all.ticks < (all.menu and SHOW_STAY or STAY) or all.menu and not noGlow and not all.swept and all.ticks < SHOW_MOST or not whole and all.ticks < LEAVE then return end
    if not whole then all.late = all.late + 1 end
    if (all.pg + 1) * per < #slots then ask(all.pg + 1); return end
    hazeOff(); unstick(); if all.menu then banner(false); lightsOut(); turn(0) end; all.state:RequestPalBoxSyncPage_ToServer(0); lookExtras(true); try("scan time", function() local f = io.open(DATA .. "last-scan.txt", "w"); f:write(tostring(os.time())); f:close() end); local n = 0; for _ in pairs(book) do n = n + 1 end
    say("full read done: " .. n .. " Pals on the list, " .. all.late .. " pages incomplete"); words("Scan done: " .. n .. " Pals"); wordsBack = 60; all = nil; return
  end
  beat = beat + 1; busy = busy - 1; if lineShown ~= wasShown then wasShown = lineShown; busy = BUSY end   -- walking up to the Palbox or opening it
  if busy <= 0 then local pc = player(); if not pc or pc.bShowMouseCursor ~= false then busy = 1 end end   -- a menu is open: a page may be on screen for a moment only
  if busy <= 0 and beat % 2 == 1 then return end
  for _ = 1, busy > 0 and PAGES_PER_TICK or 1 do if at * per >= #slots then at = 0; round = round + 1; if beat - extrasAt >= EXTRAS_EVERY then extrasAt = beat; lookExtras() end end; local pg = at; at = at + 1; if pg * per < #slots then lookAt(slots, pg, per) end end
end
-- The Breeding tab: an eighth tab in the main menu (inventory, party, ...), made from the game's own tab. Its Calculator page is in calculator.lua.
-- Check every object with ok() first: calling into an empty one crashes the game, and pcall cannot stop that.
local MENU, MENU_ASSET = "/Game/Pal/Blueprint/UI/InGameMainMenu/WBP_InGameMainMenu.WBP_InGameMainMenu_C", "/Game/Pal/Blueprint/UI/InGameMainMenu/WBP_InGameMainMenu"
local KIND = 100   -- far above the game's own tab numbers (0 to 10; 10 is Mission)
local tab = { wait = 20, gone = 0 }   -- menu, main, button, page
local function label(outer, panel, words, font, size, y, shade)
  local t = StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"), outer); if not ok(t) then error("no text made") end
  t:SetFont({ FontObject = font.FontObject, TypefaceFontName = font.TypefaceFontName, Size = size }); t:SetColorAndOpacity({ SpecifiedColor = { R = shade, G = shade, B = shade, A = 1 }, ColorUseRule = 0 }); t:SetJustification(1); t:SetText(FText(words)); t:SetVisibility(3)
  local at = panel:AddChildToCanvas(t); at:SetAutoSize(true); at:SetAnchors(CENTER); at:SetAlignment({ X = 0.5, Y = 0.5 }); at:SetPosition({ X = 0, Y = y }); return t
end
local function sameSlot(to, from)   -- the spacing of the tab next to it
  local p, z = from.Padding, from.Size; to:SetPadding({ Left = p.Left, Top = p.Top, Right = p.Right, Bottom = p.Bottom }); to:SetSize({ Value = z.Value, SizeRule = z.SizeRule }); to:SetHorizontalAlignment(from.HorizontalAlignment); to:SetVerticalAlignment(from.VerticalAlignment)
end
local function where(w) local at = ok(w) and w.Slot; if not ok(at) then return "no slot" end; local c = at:GetClass():GetFName():ToString(); return c == "CanvasPanelSlot" and layout(at) or c end
local SHIFT = -41   -- eight tabs are wider than the row was made for and stick out on the right. Measured on a screenshot (window 1664 wide = 1664 units): row middle 1000, window middle 959
local function makeTab()
  local main = tab.menu.WBP_MainMenu; if not ok(main) then error("no tab row") end
  local row, last = main.HorizontalBox_Tab, main.WBP_Tab_06; if not ok(row) or not ok(last) or not ok(last.Slot) then error("no last tab") end
  local pc = player(); if not pc then return end
  local b = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(pc, last:GetClass(), pc); if not ok(b) then error("no tab made") end
  b.BindMainMenuType = KIND
  local behind = {}   -- it goes right after Palpedia, so Guild and Options (and anything else after them in the row) are taken out and put back behind it
  for _, w in ipairs({ main.WBP_Tab_05, last, main.WBP_Tab_Key_R }) do if ok(w) and ok(w.Slot) and ok(w:GetParent()) and w:GetParent():GetAddress() == row:GetAddress() then
    local o = w.Slot; local p, z = o.Padding, o.Size; behind[#behind + 1] = { w = w, keep = { Padding = { Left = p.Left, Top = p.Top, Right = p.Right, Bottom = p.Bottom }, Size = { Value = z.Value, SizeRule = z.SizeRule }, HorizontalAlignment = o.HorizontalAlignment, VerticalAlignment = o.VerticalAlignment } }
  end end
  if #behind == 0 then error("Options is not in the row") end
  for i = row:GetChildrenCount() - 1, 0, -1 do local w = row:GetChildAt(i); if ok(w) and w.BindMainMenuType == KIND then w:RemoveFromParent(); say("tab: an old one taken out") end end   -- left from before a reload
  for _, x in ipairs(behind) do row:RemoveChild(x.w) end
  local at = row:AddChildToHorizontalBox(b); if ok(at) then sameSlot(at, behind[1].keep) end
  for _, x in ipairs(behind) do local back = row:AddChildToHorizontalBox(x.w); if ok(back) then sameSlot(back, x.keep) end end
  for _, w in ipairs({ main.WBP_Tab_05, last }) do if ok(w) and w.BindMainMenuType == tab.menu.CurrentTabType then main:OnClickedTabEvent(w) end end   -- the open tab has moved one place: tell the menu
  b.Text_Main:SetText(FText("Breeding")); b:SetEnableAttentionDot(false); b:AnmEvent_FirstOpen(false); tab.main = main; tab.button = b
  local box = row:GetParent(); if ok(box) then box:SetRenderTranslation({ X = SHIFT, Y = 0 }); say("tab: row moved " .. SHIFT) else say("tab: no box around the row, not moved") end
  say("tab: added, " .. row:GetChildrenCount() .. " in the row, " .. #behind .. " behind it")
end
local function fill(panel, child) local at = panel:AddChildToCanvas(child); at:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); at:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end
local PAGES = { "https://github.com/Aadek/pal-breeder" }   -- this mod's own pages; the Nexus page goes here once it is online
local PALCALC, COPY_X = "https://github.com/tylercamp/palcalc", 235   -- a link is about 200 wide on each side of the middle
local LINKS = { { PALCALC, 78 } }; for i, u in ipairs(PAGES) do LINKS[#LINKS + 1] = { u, -166 + i * 36 } end
local SUBS = {   -- the sub tabs of the Breeding page: { words, size, height, shade }
  { "Calculator", {} }, { "Saved Paths", {} },
  { "About", { { "Pal Breeder", 36, -220, 1 }, { "Made by Aadek", 22, -170, 0.8 }, { "Copyright 2026, Aadek (Tyler Lane). Released under the MIT License.", 16, -94, 0.5 },
    { "Inspired by and built on PalCalc", 28, 0, 1 }, { "PalCalc and its breeding solver are made by Tyler Camp", 22, 42, 0.8 },
    { "Copyright 2024, Tyler Camp. Used under the MIT License.", 16, 114, 0.5 } } },
}
for _, l in ipairs(LINKS) do local rows = SUBS[3][2]; rows[#rows + 1] = { (l[1]:gsub("^https://w*%.?", "")), 20, l[2], 0.6 } end
local function stale()   -- what is wrong with the list, in words, or nothing
  if not file or not next(book) then return "No Palbox scan yet. Hold G at the Palbox to scan" end
  local n = 0; for _, c in pairs(unread) do n = n + c end; if n == 0 then return end
  local f = io.open(DATA .. "last-scan.txt", "r"); local at; if f then for l in f:lines() do at = at or tonumber(l) end; f:close() end
  return "Out of date scan" .. (at and " (last scan " .. os.date("%b %d, %I:%M %p", at) .. ")" or "")
end
local PALPEDIA, calc = 6, require("calculator")   -- its tab number
local function palpedia()   -- opens the game's Palpedia at one Pal: first the tab, and once its page is there the Pal
  local d = tab.dex; d.age = (d.age or 0) + 1
  if d.age == 1 then local row = tab.main.HorizontalBox_Tab; for i = 0, row:GetChildrenCount() - 1 do local w = row:GetChildAt(i); if ok(w) and w.BindMainMenuType == PALPEDIA then tab.main:OnClickedTabEvent(w); return end end; error("no Palpedia tab") end
  if d.age > 50 or tab.menu.CurrentTabType ~= PALPEDIA then tab.dex = nil; say("tab: Palpedia not shown for " .. d.id); return end   -- five seconds, or another tab was opened meanwhile
  if not d.page then for _, w in ipairs(FindAllOf("WBP_Paldex_C") or {}) do if showing(w) then d.page = w; d.at = d.age + 4 end end; return end   -- its list needs a moment
  if d.age < d.at then return end; tab.dex = nil; if not ok(d.page) then error("page gone") end
  d.page:ScrollByCharacterID(FName(d.id)); d.page:ClickByCharacterID(FName(d.id)); say("tab: Palpedia opened at " .. d.id)
  if not tab.compared then tab.compared = true; try("compare", function()   -- which Pals of the calculator's list the game's Palpedia does not have
    local has, n, l = {}, 0, {}; d.page.WBP_PaldexScrollList.CreatedChildren:ForEach(function(_, x) local w, out = x:get(), {}; if ok(w) then w:GetCharacterID(out); if out.CharacterID then has[out.CharacterID:ToString():lower()] = true; n = n + 1 end end end)
    for _, p in ipairs(calc.pals()) do if n > 100 and not has[p.id:lower()] then l[#l + 1] = p.id; calc.noPage(p.id) end end; say("tab: " .. n .. " Pals in the game's Palpedia; not there: " .. table.concat(l, " "))
    if n > 100 then local f = io.open(DATA .. "no-palpedia.txt", "w"); if f then f:write(table.concat(l, "\n"), "\n"); f:close() end end   -- kept for the next time the game starts
    end) end
end
calc.setup({ palpedia = function(id) tab.dex = { id = id } end, known = function()   -- the Pals registered in the player's Palpedia, by lower case id; nothing when it cannot be read
  local l, n = {}, 0; local good, e = pcall(function() local rec = player().PlayerState:GetRecordData(); if not ok(rec) then error("no record") end
    rec.PaldeckUnlockFlag.Items:ForEach(function(_, x) local i = x:get(); if i.Value then l[i.Key:ToString():lower()] = true; n = n + 1 end end) end)
  if not good or n == 0 then say("calc: Palpedia not read: " .. tostring(e)); return nil end; return l
end, say = say, stale = stale, ok = ok, dir = DATA:gsub("data/$", ""), pals_file = function() return file end, owns = function(item)
  local pc = player(); local bag = pc and ok(pc.PlayerState) and pc.PlayerState.InventoryData; return ok(bag) and (tonumber(bag:CountItemNum(FName(item))) or 0) > 0
end })
do local f = io.open(DATA .. "no-palpedia.txt", "r"); if f then for l in f:lines() do if l:find("%w") then calc.noPage(l:match("[%w_]+")) end end; f:close() end end
local SUB_X, SUB_Y = { -660, -345, 680 }, -394   -- in line with the outer edges of the panels
local function copyButton(tree, c, pc, font)   -- two sheets of paper, one behind the other, right of each link
  local function sheet(x, y, w, h, shade)
    local i = StaticConstructObject(StaticFindObject("/Script/UMG.Image"), tree); if not ok(i) then error("no picture made") end
    i:SetColorAndOpacity({ R = shade, G = shade, B = shade, A = 1 }); i:SetVisibility(3)
    local at = c:AddChildToCanvas(i); at:SetAnchors(CENTER); at:SetAlignment({ X = 0.5, Y = 0.5 }); at:SetPosition({ X = x, Y = y }); at:SetSize({ X = w, Y = h })
  end
  local list = {}; for i, l in ipairs(LINKS) do for _, o in ipairs({ -3, 3 }) do sheet(COPY_X + o, l[2] + o, 14, 18, 0.8); sheet(COPY_X + o, l[2] + o, 10, 14, 0.02) end
    list[i] = { x = COPY_X, y = l[2], wide = 34, high = 38, unseen = true, f = function() tab.copy.clicked = l end } end
  local spot = calc.tiles(c, tree, font, list)
  local note = label(tree, c, "Copied!", font, 16, 0, 1); note:SetVisibility(COLLAPSED)
  return { spot = spot, note = note, left = 0 }
end
local function copyLink()
  local k = tab.copy; if not k then return end
  if k.clicked then local l = k.clicked; k.clicked = false; k.note.Slot:SetPosition({ X = COPY_X + 90, Y = l[2] }); local done = StaticFindObject("/Script/Pal.Default__PalUtility"):ClipboardCopy(l[1]); say("tab: link copied: " .. tostring(done))
    k.note:SetText(FText(done == false and "Could not copy" or "Copied!")); k.note:SetVisibility(3); k.left = 20
  elseif k.left > 0 then k.left = k.left - 1; if k.left == 0 then k.note:SetVisibility(COLLAPSED) end end
end
-- The game's own sub tab, as on the Mission page: only to look at, a clear tile over it takes the mouse. Without it the tabs are drawn.
local SUB_LOOK, noSubLook = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/Buildup/WBP_Buildup_TabButton", false
local function gameTabs(p, pc)
  if noSubLook then return end; local looks = {}
  local good, e = pcall(function()
    local class = StaticFindObject(SUB_LOOK .. ".WBP_Buildup_TabButton_C"); if not ok(class) then LoadAsset(SUB_LOOK); class = StaticFindObject(SUB_LOOK .. ".WBP_Buildup_TabButton_C") end; if not ok(class) then error("not found") end
    for i, sub in ipairs(SUBS) do
      local w = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(pc, class, pc); if not ok(w) then error("not made") end
      local at = p:AddChildToCanvas(w); at:SetAutoSize(false); at:SetAnchors(CENTER); at:SetAlignment({ X = 0.5, Y = 0.5 }); at:SetPosition({ X = SUB_X[i], Y = SUB_Y }); at:SetSize({ X = 300, Y = 36 }); w:SetVisibility(3)
      looks[i] = w; w:SetName(FText(sub[1]), i - 1); w:SetTabActive(false)
    end
  end)
  if good then say("tab: game sub tabs"); return looks end
  noSubLook = true; say("tab: sub tabs are drawn, the game's cannot be used: " .. tostring(e)); for _, x in ipairs(looks) do if ok(x) then x:RemoveFromParent() end end
end
local function showSub(n)
  for i, x in ipairs(tab.subs) do
    x.page:SetVisibility(i == n and SHOWN or COLLAPSED); local l = tab.looks and tab.looks[i]; if l and ok(l) and (i == n or i == tab.shown) then l:SetTabActive(i == n) end
  end
  tab.shown = n; say("tab: sub tab " .. SUBS[n][1])
end
local function makePage()
  local body, tree, pc = tab.menu.CanvasPanel_106, tab.menu.WidgetTree, player(); if not ok(body) or not ok(tree) or not pc then error("no page area") end
  local function canvas() local c = StaticConstructObject(StaticFindObject("/Script/UMG.CanvasPanel"), tree); if not ok(c) then error("no page made") end; return c end
  local p, font, subs = canvas(), tab.button.Text_Main.Font, {}; fill(body, p); tab.page = p
  for i, sub in ipairs(SUBS) do
    local c = canvas(); fill(p, c); for _, l in ipairs(sub[2]) do label(tree, c, l[1], font, l[2], l[3], l[4]) end
    subs[i] = { page = c }
  end
  tab.looks = gameTabs(p, pc); local clear = tab.looks and { 0, 0, 0, 0 }
  local list = {}; for i, sub in ipairs(SUBS) do list[i] = { x = SUB_X[i], y = SUB_Y, wide = 300, high = 36, words = not clear and sub[1] or nil, cell = clear or { 0.01, 0.015, 0.018, 0.8 }, tint = clear and { 0.3, 0.55, 0.58, 0.3 }, hover = clear or { 0.2, 0.36, 0.38, 0.95 }, open = clear or { 0, 0.27, 1, 1 }, corners = { 0, 0.45, 1, 1 },   -- like the tabs of the Mission page
    f = function() tab.sub = i end, chosen = function() return tab.shown == i end } end
  tab.tiles = calc.tiles(p, tree, font, list); tab.subs = subs; tab.sub = 1; try("copy button", function() tab.copy = copyButton(tree, subs[3].page, pc, font) end)
  if not try("calculator", function() calc.build(subs[1].page, tree, font) end) then calc.forget(); label(tree, subs[1].page, "The calculator could not be shown", font, 22, 0, 0.7) end
  if not try("saved paths", function() calc.buildSaved(subs[2].page, tree, font) end) then label(tree, subs[2].page, "The saved paths could not be shown", font, 22, 0, 0.7) end
  showSub(1); tab.fails = 0; say("tab: page made")
end
local function showPage(on)
  if on and not tab.page then makePage() end
  if ok(tab.page) then tab.page:SetVisibility(on and SHOWN or COLLAPSED) end
  local under = tab.menu.CurrentContentWidget   -- the page of the tab before it
  if on then if ok(under) and under:GetVisibility() ~= COLLAPSED then tab.hid = { w = under, vis = under:GetVisibility() }; under:SetVisibility(COLLAPSED) end
  elseif tab.hid then if ok(tab.hid.w) then tab.hid.w:SetVisibility(tab.hid.vis) end; tab.hid = nil end
  if on then tab.button:AnmEvent_NormalToFocus() else tab.button:AnmEvent_FocusToNormal() end   -- the game only colors its own seven tabs
  if on then try("title", function()   -- the game has no title for a tab it does not know
    local bg = tab.menu.WBP_MainMenu_bg; if ok(bg) and ok(bg.Text_Title) then bg.Text_Title:SetText(FText("Breeding")) end
  end) end
  tab.on = on; say("tab: " .. (on and "open" or "left"))
end
local function watchClicks()   -- the menu only listens to its own seven tabs, so a click on the new one is passed on
  if tab.hooked then return end
  RegisterHook("/Game/Pal/Blueprint/UI/UserInterface/MainMenu/WBP_MainMenu_Tab.WBP_MainMenu_Tab_C:BndEvt__WBP_MainMenu_Tab_WBP_PalCommonButton_K2Node_ComponentBoundEvent_1_CommonButtonBaseClicked__DelegateSignature", function(self)
    local w = plain(self); if not ok(w) then return end
    if ok(tab.button) and w:GetAddress() == tab.button:GetAddress() then tab.clicked = true end
  end); tab.hooked = true
end
local function typing(on)   -- Backspace is also the menu's "go back" key, so that is switched off while a search box is typed in
  if on == (tab.typing or false) then return end; tab.typing = on
  if not try("typing", function() if on then tab.menu:ClearCancelAction() else tab.menu:ResetCancelAction() end; say("tab: go back key " .. (on and "off, typing" or "on")) end) then tab.typing = false end
end
local function tidy()   -- the game may bring a closed menu back: it must not have an old Breeding tab in it
  if not ok(tab.menu) then return end; typing(false)
  if ok(tab.page) then tab.page:RemoveFromParent() end; if tab.hid and ok(tab.hid.w) then tab.hid.w:SetVisibility(tab.hid.vis) end
  if ok(tab.button) then local row = tab.button:GetParent(); tab.button:RemoveFromParent(); local box = ok(row) and row:GetParent(); if ok(box) then box:SetRenderTranslation({ X = 0, Y = 0 }) end end
end
local function letMenuGo()   -- forget everything of a menu: the game throws a closed one away, and touching it after that crashes the game
  calc.forget(); for _, k in ipairs({ "menu", "main", "button", "page", "subs", "tiles", "looks", "copy", "shown", "hid", "calcFailed", "typing" }) do tab[k] = nil end; tab.on = false; tab.clicked = false; tab.gone = 0
end
local pointer = { }   -- on: seen with a menu open; off: seen without one; wrong: a menu was open without it (controller?), so it says nothing
local function mayBeOpen()   -- could a menu be open? The pointer tells without a search through the whole game
  local pc = player(); local shows = pc and pc.bShowMouseCursor; if shows == false then pointer.off = true end
  return shows ~= false or pointer.wrong or not pointer.on
end
local function breeding()
  if tab.failed then return end
  if not tab.ready then
    tab.wait = tab.wait - 1; if tab.wait > 0 or not player() then return end; tab.wait = 50
    LoadAsset(MENU_ASSET); if not ok(StaticFindObject(MENU)) then if not tab.told then tab.told = true; say("tab: menu not loaded yet, trying again") end; return end   -- too early after starting the game
    if not tab.noted then NotifyOnNewObject(MENU, function(m) tab.fresh = m; tab.age = 0 end); tab.noted = true end   -- each opening makes a new menu
    for _, m in ipairs(FindAllOf("WBP_InGameMainMenu_C") or {}) do if showing(m) then tab.fresh = m; tab.age = 0 end end
    watchClicks(); tab.ready = true; say("tab: ready")
  end
  if tab.fresh then local m = plain(tab.fresh); tab.age = tab.age + 1; if tab.age > 100 or not ok(m) then tab.fresh = nil elseif m:IsVisible() then tab.fresh = nil; letMenuGo(); tab.menu = m; makeTab() end end
  if not tab.menu then   -- a closed menu that is brought back is not a new one, so once a second it is looked for
    tab.seek = (tab.seek or 0) + 1; if tab.seek >= 10 and not tab.fresh and mayBeOpen() then tab.seek = 0; for _, m in ipairs(FindAllOf("WBP_InGameMainMenu_C") or {}) do if showing(m) then tab.fresh = m; tab.age = 0 end end end; return end
  if not showing(tab.menu) then tab.gone = tab.gone + 1; if tab.gone >= 3 then try("tidy", tidy); letMenuGo(); say("tab: menu closed") end; return end; tab.gone = 0
  if not pointer.wrong then local pc = player(); if pc and pc.bShowMouseCursor == false then tab.bare = (tab.bare or 0) + 1; if tab.bare >= 10 then pointer.wrong = true; say("tab: menu open without a mouse pointer, searching every second again") end else tab.bare = 0; if pc and pc.bShowMouseCursor and not pointer.on then pointer.on = true; say("tab: the mouse pointer shows with the menu") end end end
  if not tab.button then return end
  if tab.clicked then tab.clicked = false; local before = tab.menu.CurrentTabType; tab.main:OnClickedTabEvent(tab.button); say("tab: clicked, tab number " .. tostring(before) .. " -> " .. tostring(tab.menu.CurrentTabType)) end
  local on = tab.menu.CurrentTabType == KIND; if on ~= tab.on then showPage(on) end
  if tab.dex then if not try("Palpedia", palpedia) then tab.dex = nil end end
  if on and tab.subs and tab.sub ~= tab.shown then showSub(tab.sub) end
  if on then copyLink() end; typing(on and tab.shown ~= 3 and calc.typing())
  if not tab.calcFailed and not try("calculator page", function() calc.tick(on and tab.shown == 1, on and tab.tiles, on and tab.shown == 3 and tab.copy and tab.copy.spot, on and tab.shown == 2) end) then tab.calcFailed = true end
end
local spent, ticks, costs = 0, 0, {}
local function part(what, since) local c, d = costs[what] or { 0, 0 }, os.clock() - since; costs[what] = c; c[1] = c[1] + d; c[2] = math.max(c[2], d) end
local has, pairings = pcall(require, "pairings"); if not has then say("pairings: not loaded: " .. tostring(pairings)); pairings = nil end   -- the breeding pairs, from the game
local found, search = pcall(require, "palpedia"); if not found then say("search: not loaded: " .. tostring(search)); search = nil end   -- items in the Palpedia's search bar
local function tick()
  local begin = os.clock(); local t = begin; local good, e = pcall(function() holdG(); look() end); part("Palbox", t); t = os.clock()
  if not good and e ~= lastError then lastError = e; say("problem: " .. tostring(e)) end
  if not tab.failed then local fine, why = pcall(breeding); if not fine then   -- starts clean at the next menu; three failures in a row and it is left alone
    tab.fails = (tab.fails or 0) + 1; tab.failed = tab.fails >= 3; say("tab: failed " .. tab.fails .. " of 3: " .. tostring(why)); local h = tab.hid; if h and ok(h.w) then h.w:SetVisibility(h.vis) end; letMenuGo() end end
  part("menu", t); t = os.clock(); if lineFailed ~= "row" and not try("row", showLine) then line = nil end   -- one failure and it is left alone
  if pairings then pairings.tick(DATA:gsub("data/$", "") .. "breeding/pairings.tsv") end
  part("G line", t); t = os.clock(); if search then search.tick(tab.menu ~= nil and showing(tab.menu) and tab.menu.CurrentTabType == PALPEDIA) end
  part("Palpedia", t); spent = spent + os.clock() - begin; ticks = ticks + 1; if ticks % 1200 == 0 then if ticks <= 6000 then say(string.format("cost: %.2f ms per look on average, %s", spent / 1200 * 1000, busy > 0 and "full speed" or "quiet")); local l = {}; for k, c in pairs(costs) do l[#l + 1] = string.format("%s %.2f (longest %.0f)", k, c[1] / 1.2, c[2] * 1000) end; say("cost: " .. table.concat(l, ", ")) end; spent = 0; costs = {} end   -- every 2 minutes, five times
end
LoopInGameThreadWithDelay(TICK, tick)
LoopInGameThreadWithDelay(FRAME_MS, function() if all then haze(); sweep(); sweep(); pulse() end end)
LoopInGameThreadWithDelay(16, function() pcall(calc.frame) end)
RegisterKeyBind(Key.LEFT_MOUSE_BUTTON, function() if tab.on then calc.click() elseif search then search.click() end end)
RegisterKeyBind(Key.RIGHT_MOUSE_BUTTON, function() if tab.on then calc.click(true) end end)
RegisterKeyBind(Key.RETURN, function() if tab.on then calc.enter() end end)
RegisterKeyBind(Key.ESCAPE, function() if all then all.cancel = true end end)
RegisterKeyBind(Key.G, function() ExecuteInGameThread(function() if not held and not all and (lineShown or lineFailed == "row") then local pc = player(); held = pc and { pc = pc, ticks = 0 } end end) end)
say("ready, writing to " .. DATA)

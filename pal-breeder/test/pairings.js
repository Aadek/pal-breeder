// FENGARI=<path of fengari> node test/pairings.js   -> pairings.lua with made-up tables: what it writes, and that a broken table leaves the last file alone
const { lua, lauxlib, lualib, to_luastring: L, to_jsstring: J } = require(process.env.FENGARI || 'fengari'), fs = require('fs'), path = require('path');
const S = lauxlib.luaL_newstate(); lualib.luaL_openlibs(S); const src = fs.readFileSync(path.join(__dirname, '../package/files/PalBreeder/Scripts/pairings.lua'), 'utf8');
const go = c => { if (lauxlib.luaL_loadbuffer(S, L(c), null, L('x')) || lua.lua_pcall(S, 0, 1, 0)) throw new Error(J(lua.lua_tostring(S, -1))); const r = J(lauxlib.luaL_tolstring(S, -1)); lua.lua_settop(S, 0); return r; };
let bad = 0; const is = (n, a, b) => { if (a !== b) bad = 1; console.log(a === b ? 'ok   ' + n : `FAIL ${n} got "${a}" wanted "${b}"`); };
go(`FILES = {}; LOG = ""; print = function(t) LOG = LOG .. t end; TITLE = false; LoadAsset = function() end
io = { open = function(p) return { write = function(_, ...) FILES[p] = (FILES[p] or "") .. table.concat({ ... }) end, close = function() end } end }; os = { clock = os.clock, remove = function(p) FILES[p] = nil end, rename = function(a, b) FILES[b] = FILES[a]; FILES[a] = nil; return true end }
local function N(x) return { ToString = function() return x end } end; local function T(rows, order) return { IsValid = function() return true end, GetRowNames = function() return order end, FindRow = function(_, n) return rows[n] end } end
local rows, order = {}, {}; local function P(id, x) local r = { IsPal = true, IsBoss = false, Tribe = #order + 1, CombiRank = 10 * (#order + 1), CombiDuplicatePriority = 7, IgnoreCombi = false, ZukanIndex = 1 }; for k, v in pairs(x or {}) do r[k] = v end; rows[id] = r; order[#order + 1] = id end; ROWS = rows
P("SheepBall"); P("Odd", { IgnoreCombi = true, ZukanIndex = -1 }); P("BOSS_SheepBall", { IsBoss = true }); P("Human", { IsPal = false }); P("SheepBall_Oilrig"); P("Unready", { CombiRank = -1 }); for i = 1, 100 do P("Pal" .. i) end
DT = { DT_PalMonsterParameter = T(rows, order), DT_PalCombiUnique = T({ ["1"] = { ParentTribeA = 1, ParentGenderA = 1, ParentTribeB = 2, ParentGenderB = 2, ChildCharacterID = N("Odd") } }, { "1" }) }
StaticFindObject = function(p) if p:find("WBP_TItle") then return TITLE and T({}, {}) or nil end; return DT[p:match("([%w_]+)$")] end
LOADS = function() return (function(...) ${src}\nend)() end; RUN = function(m) for i = 1, 500 do m.tick("out.tsv") end end`);
go('MOD = LOADS(); RUN(MOD)'); is('nothing happens before the title screen', go('return tostring(FILES["out.tsv"]) .. LOG'), 'nil');
go('TITLE = true; RUN(MOD)'); const l = go('return FILES["out.tsv"]').trimEnd().split('\n');
is('Pals with tribe, rank, priority and marks', l.slice(0, 3).join(' / '), 'pal\tSheepBall\t1\t10\t7\t0\t1 / pal\tOdd\t2\t20\t7\t1\t0 / pal\tPal1\t7\t70\t7\t0\t1');
is('bosses, people, copies and unready ones are left out', l.length, 103); is('the special pair', l[102], 'pair\t1\t1\t2\t2\tOdd'); is('no half file stays', go('return tostring(FILES["out.tsv.part"])'), 'nil');
is('read once', go('return select(2, LOG:gsub("read from the game", ""))'), '1');
go('ROWS.Pal50.CombiRank = nil; FILES["out.tsv"] = "old"; LOG = ""; MOD = LOADS(); RUN(MOD)'); is('a changed table: the last file stays, told once', go('return FILES["out.tsv"] .. select(2, LOG:gsub("not read", ""))'), 'old1');
process.exit(bad);

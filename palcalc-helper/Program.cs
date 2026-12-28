// Runs PalCalc's breeding solver without a window, for the Breeding tab in the game. PalCalc: MIT, Copyright 2024 Tyler Camp (palcalc/LICENSE).
// BreedingHelper list  <out>                                        all Pals and passives, for the picker
// BreedingHelper solve <pals.tsv> <out> <Pal> <any|male|female> [passive,passive...] [passives the surgery table can add] [nowild]   // "nowild": paths without a wild Pal come first
// BreedingHelper compare <out>                                     the game's pairs against the ones that come with PalCalc
// The pairs come from pairings.tsv next to the program, which the mod reads from the game; without a good one the pairs that come with PalCalc are used.
using PalCalc.Model;
using PalCalc.Solver;
using PalCalc.Solver.PalReference;
using PalCalc.Solver.ResultPruning;

// no arguments (started by the game): they stand in request.txt next to the program, one per line
if (args.Length == 0 && File.Exists(Path.Combine(AppContext.BaseDirectory, "request.txt"))) args = File.ReadAllLines(Path.Combine(AppContext.BaseDirectory, "request.txt"));
System.Diagnostics.Process.GetCurrentProcess().PriorityClass = System.Diagnostics.ProcessPriorityClass.BelowNormal;   // the game comes first
var output = args.Length > 2 && args[0] == "solve" ? args[2] : args.Length > 1 ? args[1] : null;
if (output == null) return 2;
var lines = new List<string>();
int code = 0;
try { if (args[0] == "list") List(); else if (args[0] == "compare") { var db = PalDB.LoadEmbedded(); lines.AddRange(Pairings.Compare(Pairings.FromGame(db, PairFile()), PalBreedingDB.LoadEmbedded(db))); } else Solve(); }
catch (Exception e) { lines = ["error\t" + Clean(e.Message)]; code = 1; }
File.WriteAllLines(output + ".part", lines);   // renamed when complete, so the game never reads half a file
File.Move(output + ".part", output, true);
return code;

static string Clean(string s) => (s ?? "").Replace('\t', ' ').Replace('\r', ' ').Replace('\n', ' ');

static string PairFile() => Path.Combine(AppContext.BaseDirectory, "pairings.tsv");

void List()
{
    var db = PalDB.LoadEmbedded();
    foreach (var p in db.Pals.OrderBy(p => p.Name)) lines.Add($"pal\t{p.InternalName}\t{p.Name}\t{p.Id.PalDexNo}\t{(p.Id.IsVariant ? 1 : 0)}\t{string.Join(",", (p.WorkSuitability ?? new()).Where(w => w.Value > 0).Select(w => w.Key + ":" + w.Value))}");
    foreach (var p in db.StandardPassiveSkills.OrderBy(p => p.Name)) lines.Add($"passive\t{p.InternalName}\t{p.Name}\t{p.Rank}\t{Clean((p.Description ?? "").Trim().Replace("\r", "").Replace("\n", " | "))}\t{(p.SupportsSurgery ? p.SurgeryRequiredItem ?? "table" : "")}");   // last: the implant the surgery table needs, or "table" if it comes with the table
}

void Solve()
{
    var db = PalDB.LoadEmbedded();
    var pals = db.Pals.ToDictionary(p => p.InternalName, StringComparer.OrdinalIgnoreCase);   // InternalToPal throws on humans and tower bosses
    var target = pals.GetValueOrDefault(args[3]) ?? throw new Exception("Unknown Pal: " + args[3]);
    var gender = args[4] switch { "male" => PalGender.MALE, "female" => PalGender.FEMALE, _ => PalGender.WILDCARD };
    var wanted = Words(args.Length > 5 ? args[5] : "").Select(n => db.StandardPassiveSkills.FirstOrDefault(p => p.InternalName == n) ?? throw new Exception("Unknown passive: " + n)).ToList();
    var skipped = 0;
    var owned = new List<PalInstance>();
    foreach (var line in File.ReadAllLines(args[1]))
    {
        if (line.Length == 0) continue;
        var c = line.Split('\t');
        var name = c[3].StartsWith("boss_", StringComparison.OrdinalIgnoreCase) ? c[3][5..] : c[3];
        var pal = pals.GetValueOrDefault(name);
        if (pal == null || c[4] is not ("1" or "2")) { skipped++; continue; }
        owned.Add(new PalInstance
        {
            Pal = pal, Gender = c[4] == "1" ? PalGender.MALE : PalGender.FEMALE, Level = int.Parse(c[5]), Rank = Math.Max(1, int.Parse(c[6])),
            Location = new PalLocation { ContainerId = c[1], Type = LocationType.Custom, Index = int.Parse(c[2]) },
            IV_HP = int.Parse(c[7]), IV_Melee = int.Parse(c[8]), IV_Shot = int.Parse(c[9]), IV_Defense = int.Parse(c[10]),
            PassiveSkills = Words(c[11]).Select(s => s.InternalToStandardPassive(db)).ToList(),
            EquippedActiveSkills = Words(c[12]).Select(s => s.InternalToActive(db)).ToList(), ActiveSkills = Words(c[13]).Select(s => s.InternalToActive(db)).ToList(),
            NickName = c[14],
        });
    }
    var surgery = Words(args.Length > 6 ? args[6] : "").Select(n => db.StandardPassiveSkills.FirstOrDefault(p => p.InternalName == n)).Where(p => p is { SupportsSurgery: true }).ToList();
    // The table can add a passive, but nothing adds IVs that cheaply: of each Pal and gender only the one with the best IVs takes part, whether it has a passive the table can add or not.
    // Passives the table cannot add still count, and one with too many others is no use to the solver.
    var recorded = owned.Count; const int Clutter = 3;
    if (surgery.Count > 0)
    {
        var bredOnly = wanted.Except(surgery).ToList();
        owned = owned.Where(p => p.PassiveSkills.Except(wanted).Count() <= Clutter)
            .GroupBy(p => (p.Pal.InternalName, p.Gender, string.Join(",", bredOnly.Where(w => p.PassiveSkills.Any(x => x.InternalName == w.InternalName)).Select(w => w.InternalName))))
            .Select(g => g.OrderByDescending(p => p.IV_HP + p.IV_Attack + p.IV_Defense).ThenByDescending(p => p.PassiveSkills.Intersect(wanted).Count()).First()).ToList();
    }
    PalBreedingDB breeding; string from;
    try { breeding = Pairings.FromGame(db, PairFile()); from = "game"; }
    catch (Exception e) { breeding = PalBreedingDB.LoadEmbedded(db); from = "PalCalc, " + Clean(e.Message); }
    var wilds = Pairings.Wild(PairFile()); bool InWild(Pal p) => wilds == null || wilds.Contains(p.InternalName);   // nobody can catch a raid boss
    BreedingSolverSettings Settings(int wild, string without) => new(gameSettings: new GameSettings(), db: db, breedingDB: breeding, resultPruning: ResultPruningPolicy.Default,
        ownedPals: owned.Where(p => p.Pal.InternalName != without).ToList(), maxBreedingSteps: 20, maxSolverIterations: 20, maxWildPals: wild, allowedWildPals: db.Pals.Where(p => p.InternalName is not ("PlantSlime_Flower" or "ChickenPal_Gold") && InWild(p) && p.InternalName != without).ToList(), bannedBredPals: [],
        maxBredIrrelevantPassives: 1, maxInputIrrelevantPassives: Clutter, maxEffort: TimeSpan.FromDays(7), maxThreads: Math.Max(1, Environment.ProcessorCount / 2),   // half the processor: the game is running
        maxSurgeryCost: surgery.Count > 0 ? 1_000_000 : 0, allowedSurgeryPassives: surgery, skipSurgeryPassivesDuringSearch: surgery.Count == 0, useGenderReversers: false, specialCakePolicy: SpecialCakePolicy.AttackInheritanceOnly, trainPals: false);
    using var limit = new CancellationTokenSource(TimeSpan.FromMinutes(3));
    const int Most = 10;
    // Ten paths when there are that many. The kind asked for (with or without a wild Pal) stands on top, quickest first, even when one of the other kind is quicker; then the other kind, quickest first.
    // The solver leaves out what a quicker path beats, so it runs for each kind; if that is not enough, again without one of the Pals the paths start from, which makes it look for another way.
    // Last come trees already found, with other Pals of the player's.
    var wantWild = !(args.Length > 7 && args[7] == "nowild"); var all = new List<IPalReference>(); var clock = System.Diagnostics.Stopwatch.StartNew();
    var catching = false; string note = null; var ownCount = owned.Count;
    bool Wild(IPalReference r) => Shape(r).Contains("wild ");
    IEnumerable<IPalReference> Ranked(IEnumerable<IPalReference> l) => l.OrderBy(r => catching && !Shape(r).Contains("own ")).ThenBy(r => Wild(r) != wantWild).ThenBy(r => r.BreedingEffort);
    List<IPalReference> Best() => Ranked(all).DistinctBy(Shape).Take(Most).ToList();
    void Run(int wild, string without)
    {
        var result = new BreedingSolver().Solve(new BreedingSolverRequest(new PalSpecifier { Pal = target, RequiredGender = gender, RequiredPassives = wanted }, Settings(wild, without)), new SolverStateController(limit.Token));
        if (!result.IsCanceled) all.AddRange(result.Results); else if (all.Count == 0) throw new Exception("Took too long");
    }
    Run(wantWild ? 1 : 0, null);
    if (Best() is var one && (one.Count < Most || one.Any(r => Wild(r) != wantWild))) Run(wantWild ? 0 : 1, null);
    var tried = new HashSet<string>();
    while (Best() is { Count: > 0 and < Most } some && clock.Elapsed < TimeSpan.FromSeconds(20) && some.SelectMany(Starts).FirstOrDefault(tried.Add) is string without) Run(1, without);
    if (Best().Count < Most && clock.Elapsed < TimeSpan.FromSeconds(20)) Run(3, null);
    // No way at all: PalCalc never catches the target itself, and some Pals only come from their own kind. So then a wild one of it, male and female, counts as if owned (page "wild"),
    // and the player's own Pals still go first. If the passives stand in the way, the paths come without them and a note says so.
    void Catch()
    {
        catching = true;
        foreach (var g in new[] { PalGender.MALE, PalGender.FEMALE }) owned.Add(new PalInstance { Pal = target, Gender = g, Level = 1, Rank = 1, Location = new PalLocation { ContainerId = "wild", Type = LocationType.Custom, Index = 0 },
            PassiveSkills = target.GuaranteedPassiveSkills(db).ToList(), EquippedActiveSkills = [], ActiveSkills = [], NickName = "" });
        Run(1, null);
        if (all.Any(r => r is not BredPalReference)) all.RemoveAll(r => r is BredPalReference && !Shape(r).Contains("own "));   // no use in breeding two wild ones when one is what was asked for
    }
    bool canCatch = target.InternalName != "ChickenPal_Gold" && InWild(target);   // the golden Chikipi has no place in the wild
    if (all.Count == 0 && canCatch) Catch();
    // then without the passives that nothing here can bring, and at last without any
    bool Gettable(PassiveSkill p) => surgery.Contains(p) || owned.Take(ownCount).Any(o => o.PassiveSkills.Any(x => x.InternalName == p.InternalName)) || db.Pals.Any(x => x.GuaranteedPassivesInternalIds.Contains(p.InternalName));
    foreach (var keep in new[] { wanted.Where(Gettable).ToList(), [] })
    {
        if (all.Count > 0 || keep.Count == wanted.Count) continue;
        wanted.Clear(); wanted.AddRange(keep); note = "Some of the passives cannot be had"; catching = false; owned.RemoveRange(ownCount, owned.Count - ownCount);
        Run(1, null); if (all.Count == 0 && canCatch) Catch();
    }
    if (Environment.GetEnvironmentVariable("BREEDING_TIMES") != null) Console.WriteLine($"{clock.ElapsedMilliseconds} ms, {tried.Count} more runs: {string.Join(' ', tried)}");
    var plans = Best(); var seen = plans.Select(Exact).ToHashSet();
    plans = Ranked(plans.Concat(all.OrderBy(r => r.BreedingEffort).Where(r => seen.Add(Exact(r))).Take(Most - plans.Count)).ToList()).ToList();
    lines.Add($"pals\t{recorded}\t{skipped}"); lines.Add("pairings\t" + from); if (note != null) lines.Add("note\t" + note);
    if (plans.Count == 0) { lines.Add("none"); return; }
    foreach (var plan in plans) { lines.Add($"plan\t{(int)(plan.BreedingEffort + Caught(plan) * db.BreedingMechanics.TimeToCatch(target)).TotalMinutes}\t{all.Count}"); Node(plan, 0, 0); }
}

// the shape of a tree: same shape, step kinds and Pals, whichever owned Pal fills each slot
static string Shape(IPalReference r) => r switch
{
    BredPalReference b => "(" + b.Pal.InternalName + ":" + string.Join(",", new[] { Shape(b.Parent1), Shape(b.Parent2) }.OrderBy(s => s, StringComparer.Ordinal)) + ")",
    SurgeryTablePalReference t => "surgery(" + Shape(t.Input) + ")",
    WildPalReference w => "wild " + w.Pal.InternalName,
    _ when Real(r) == null => "wild " + r.Pal.InternalName,
    _ => "own " + r.Pal.InternalName,
};

// the owned Pal behind a reference, null when it is only a wild one that counts as owned
static PalInstance Real(IPalReference r) => (r switch { OwnedPalReference o => new[] { o.UnderlyingInstance }, CompositeOwnedPalReference c => [c.Male.UnderlyingInstance, c.Female.UnderlyingInstance], _ => [] }).FirstOrDefault(p => p.Location.ContainerId != "wild");
static int Caught(IPalReference r) => r switch { BredPalReference b => Caught(b.Parent1) + Caught(b.Parent2), SurgeryTablePalReference t => Caught(t.Input), WildPalReference => 0, _ => Real(r) == null ? 1 : 0 };

// the Pals a tree starts from
static IEnumerable<string> Starts(IPalReference r) => r switch
{
    BredPalReference b => Starts(b.Parent1).Concat(Starts(b.Parent2)),
    SurgeryTablePalReference t => Starts(t.Input),
    _ => [r.Pal.InternalName],
};

// the same with the very Pals in it
static string Exact(IPalReference r) => r switch
{
    BredPalReference b => "(" + b.Pal.InternalName + ":" + string.Join(",", new[] { Exact(b.Parent1), Exact(b.Parent2) }.OrderBy(s => s, StringComparer.Ordinal)) + ")",
    SurgeryTablePalReference t => "surgery(" + Exact(t.Input) + ")",
    OwnedPalReference o => "at " + At(o.UnderlyingInstance),
    CompositeOwnedPalReference c => "at " + At(c.Male.UnderlyingInstance) + "+" + At(c.Female.UnderlyingInstance),
    _ => Shape(r),
};

// node, number, number of its child (0 = the target), kind, Pal, name, gender, page+slot, passives, expected eggs, nickname, page+slot of the female (kind "either")
int Node(IPalReference r, int child, int last)
{
    var id = last + 1;
    var (kind, own) = r switch { OwnedPalReference o => ("owned", o.UnderlyingInstance), CompositeOwnedPalReference both when both.Male.UnderlyingInstance.Location.ContainerId != "wild" && both.Female.UnderlyingInstance.Location.ContainerId != "wild" => ("either", both.Male.UnderlyingInstance), CompositeOwnedPalReference => ("owned", Real(r)), WildPalReference => ("wild", null), SurgeryTablePalReference => ("surgery", null), BredPalReference => ("bred", null), _ => throw new Exception("Unexpected step: " + r.GetType().Name) };
    if (kind == "owned" && Real(r) == null) (kind, own) = ("wild", null);
    var bred = r as BredPalReference;
    if (r is SurgeryTablePalReference table)   // passives = what is added, eggs = gold
    {
        var adds = string.Join(", ", table.Operations.Select(o => o switch { AddPassiveSurgeryOperation a => a.AddedPassive.Name, ReplacePassiveSurgeryOperation x => x.AddedPassive.Name + " in place of " + (x.RemovedPassive is RandomPassiveSkill ? "one you do not need" : x.RemovedPassive.Name), _ => throw new Exception("Unexpected surgery") }));
        lines.Add(string.Join('\t', "node", id, child, kind, r.Pal.InternalName, r.Pal.Name, r.Gender.ToString().ToLowerInvariant(), "", adds, table.Operations.Sum(o => o.GoldCost), "", ""));
        return Node(table.Input, id, id);
    }
    lines.Add(string.Join('\t', "node", id, child, kind, r.Pal.InternalName, r.Pal.Name, r.Gender.ToString().ToLowerInvariant(), At(own),
        string.Join(", ", r.ActualPassives.Where(p => p is not RandomPassiveSkill).Select(p => p.Name)), bred?.AvgRequiredBreedings.ToString() ?? "", Clean(own?.NickName), kind == "either" ? At(((CompositeOwnedPalReference)r).Female.UnderlyingInstance) : ""));
    if (bred != null) { last = Node(bred.Parent1, id, id); return Node(bred.Parent2, id, last); }
    return id;
}

static string At(PalInstance p) => p == null ? "" : p.Location.ContainerId + "," + p.Location.Index;   // page and slot, both from 0
static string[] Words(string s) => s.Split(',', StringSplitOptions.RemoveEmptyEntries);

// The breeding pairs, worked out from the game's own tables (pairings.tsv, written by pairings.lua) in the way the game does it.
// The rules were found by PalCalc (PalCalc.GenDB, MIT, Copyright 2024 Tyler Camp).
using PalCalc.Model;

static class Pairings
{
    record Row(string Id, Pal Pal, string Tribe, int Rank, long Priority, bool NeverByRank);
    record Special(string TribeA, PalGender? GenderA, string TribeB, PalGender? GenderB, string Child);

    public static PalBreedingDB FromGame(PalDB db, string file)
    {
        var pals = db.Pals.ToDictionary(p => p.InternalName, StringComparer.OrdinalIgnoreCase);
        var rows = new List<Row>(); var specials = new List<Special>();
        foreach (var c in File.ReadLines(file).Select(l => l.Split('\t')))
        {
            // a Pal with a Palpedia page that the solver does not know yet still counts as a child, so a pair that makes it is left out instead of given a wrong child
            if (c[0] == "pal") { var pal = pals.GetValueOrDefault(c[1]); if (pal != null || c[6] == "1") rows.Add(new(c[1], pal, c[2], int.Parse(c[3]), long.Parse(c[4]), c[5] == "1")); }
            else if (c[0] == "pair") specials.Add(new(c[1], Gender(c[2]), c[3], Gender(c[4]), c[5]));
        }
        var byId = rows.ToDictionary(r => r.Id, StringComparer.OrdinalIgnoreCase);
        if (pals.Keys.FirstOrDefault(p => !byId.ContainsKey(p)) is string lost) throw new Exception("not in the game's table: " + lost);
        var tribes = rows.Select(r => r.Tribe).ToHashSet();
        specials.RemoveAll(s => !tribes.Contains(s.TribeA) || !tribes.Contains(s.TribeB) || !byId.ContainsKey(s.Child));
        var made = specials.Select(s => s.Child).ToHashSet(StringComparer.OrdinalIgnoreCase);
        var byRank = rows.Where(r => !r.NeverByRank && !made.Contains(r.Id)).ToList();
        var bySpecial = specials.SelectMany(s => new[] { (s.TribeA, s.TribeB), (s.TribeB, s.TribeA) }.Distinct().Select(k => (k, s))).ToLookup(x => x.k, x => x.s);
        var nearest = new Dictionary<int, Row>();

        Row Child(Row a, PalGender ga, Row b, PalGender gb)
        {
            static bool Fits(string tribe, PalGender? gender, Row r, PalGender g) => tribe == r.Tribe && (gender == null || gender == g);
            var s = bySpecial[(a.Tribe, b.Tribe)].FirstOrDefault(s => (Fits(s.TribeA, s.GenderA, a, ga) && Fits(s.TribeB, s.GenderB, b, gb)) || (Fits(s.TribeA, s.GenderA, b, gb) && Fits(s.TribeB, s.GenderB, a, ga)));
            if (s != null) return byId[s.Child];
            var rank = (a.Rank + b.Rank + 1) / 2;
            if (!nearest.TryGetValue(rank, out var child)) nearest[rank] = child = byRank.MinBy(r => (Math.Abs(r.Rank - rank), -r.Priority)) ?? byId["SheepBall"];
            return child;
        }

        var known = rows.Where(r => r.Pal != null).ToList(); var result = new List<BreedingResult>();
        void Add(Row a, PalGender ga, Row b, PalGender gb, Row child) { if (child.Pal != null) result.Add(new() { Parent1 = new(a.Pal, ga), Parent2 = new(b.Pal, gb), Child = child.Pal }); }
        for (var i = 0; i < known.Count; i++) for (var j = i; j < known.Count; j++)
        {
            var (a, b) = (known[i], known[j]);
            var one = Child(a, PalGender.MALE, b, PalGender.FEMALE); var two = Child(a, PalGender.FEMALE, b, PalGender.MALE);
            if (one == two) Add(a, PalGender.WILDCARD, b, PalGender.WILDCARD, one);
            else { Add(a, PalGender.MALE, b, PalGender.FEMALE, one); Add(a, PalGender.FEMALE, b, PalGender.MALE, two); }
        }
        return new(db) { Breeding = result, MinBreedingSteps = Steps(db, result) };
    }

    // how many breedings lie at least between two Pals
    static Dictionary<Pal, Dictionary<Pal, int>> Steps(PalDB db, List<BreedingResult> pairs)
    {
        var next = pairs.SelectMany(p => p.Parents.Select(x => (x.Pal, p.Child))).Distinct().ToLookup(x => x.Pal, x => x.Child);
        return db.Pals.ToDictionary(from => from, from =>
        {
            var steps = new Dictionary<Pal, int> { [from] = 0 }; var queue = new Queue<Pal>([from]);
            while (queue.TryDequeue(out var p)) foreach (var child in next[p]) if (steps.TryAdd(child, steps[p] + 1)) queue.Enqueue(child);
            foreach (var p in db.Pals) steps.TryAdd(p, PalBreedingDB.NotReachableBreedingSteps);
            return steps;
        });
    }

    // the Pals the game places in the wild; nothing when that part of the list is missing
    public static HashSet<string> Wild(string file)
    {
        var l = File.Exists(file) ? File.ReadLines(file).Select(x => x.Split('\t')).Where(c => c[0] == "wild").Select(c => c[1]).ToHashSet(StringComparer.OrdinalIgnoreCase) : [];
        return l.Count < 100 ? null : l;
    }

    static PalGender? Gender(string s) => s switch { "0" => null, "1" => PalGender.MALE, "2" => PalGender.FEMALE, _ => throw new Exception("unknown gender " + s) };

    // every difference with the pairs that come with PalCalc, for a look after a game update
    public static IEnumerable<string> Compare(PalBreedingDB game, PalBreedingDB palcalc)
    {
        static Dictionary<string, string> All(PalBreedingDB d) => d.Breeding.ToDictionary(b => string.Join(" + ", new[] { b.Parent1, b.Parent2 }.Select(p => p.Pal.InternalName + (p.Gender == PalGender.WILDCARD ? "" : " " + p.Gender)).OrderBy(x => x, StringComparer.Ordinal)), b => b.Child.InternalName);
        var (a, b) = (All(game), All(palcalc)); var same = a.Count(x => b.GetValueOrDefault(x.Key) == x.Value);
        var steps = palcalc.MinBreedingSteps.Sum(x => x.Value.Count(y => game.MinBreedingSteps[x.Key][y.Key] != y.Value));
        yield return $"same\t{same}\tgame\t{a.Count}\tPalCalc\t{b.Count}\tother distances\t{steps}";
        foreach (var k in a.Keys.Union(b.Keys)) if (a.GetValueOrDefault(k) != b.GetValueOrDefault(k)) yield return $"{k}\tgame: {a.GetValueOrDefault(k) ?? "-"}\tPalCalc: {b.GetValueOrDefault(k) ?? "-"}";
    }
}

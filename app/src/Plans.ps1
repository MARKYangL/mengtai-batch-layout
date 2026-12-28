# 查漏单: which plans of a day are not in any layout file yet. Dot-source after Scan.ps1, Laid.ps1 and Update.ps1. Reads only.
# The list of plans comes from the browser plugin (production-plan-helper, plan_list.js): one file per day and browser in
# %LOCALAPPDATA%\生产计划助手\plans. The two tools are updated apart from each other: fields are only ever added.
#
# How a plan, its folder and the pictures in a .tpf are put together:
#   A pack is unpacked as 甲-8，八组多件-123456【某某仓库】. The six digits are a random number the company page gives to every
#   pack, not the plan's number, and plans have the same names day after day. So a name alone never says which day it is.
#   Sure:   the pack is one the plugin fetched for this very plan, or the name fits and the path says the day (提前打印12.27, 12.27).
#   Unsure: the name fits but no day is written, the day was only guessed, or two plans have the same name.
# Missing an order is worse than looking at one twice: whatever is not sure is shown, never counted as done.

$script:PlanDays = 30        # layout files older than this are not looked at (same as LaidDays)
$script:PlanFresh = 60       # minutes; after that the list counts as old
$script:PlanSearch = 12000   # ms for looking for order folders on the drives

if (-not ('MtPlans' -as [type])) {
Add-Type -TypeDefinition @'
#pragma warning disable
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

public class MtPlan {
    public string Id = "", Title = "", Group = "", Trouble = "", Download = "";
    public string[] Names = new string[0];     // the title, and earlier titles
    public string[] Packs = new string[0];     // pack names the plugin fetched for this plan
    public string[] Folders = new string[0];   // where they were unpacked
    public bool Busy;                          // being fetched right now
    // the answer
    public string Kind = "";       // todo 没排, part 没排全, none 没下载, look 拿不准, done 排过
    public string Text = "";
    public int Laid, Total;        // pictures
    public int Orders = -1;        // how many orders the page says the plan has, -1 when not known
    public int Qty = -1, GotQty = -1;          // pieces on the page now, and when the plugin downloaded it
    internal bool Counted, Fewer;              // orders could be counted from the picture names; fewer than the page says
    public bool Unchecked;         // done, but the folder is gone, so the pictures could not be counted
    public string[] Files = new string[0];     // .tpf names, most pictures first
    public string[] Paths = new string[0];     // order folders on this PC
    public string[] Missing = new string[0];   // pictures that are in no .tpf
    public int Lost;                           // ... of these, how many are not in the folder either
}

// A set of names. (HashSet is in System.Core, which Windows PowerShell does not always hand to the compiler.)
class MtNames {
    readonly Dictionary<string, bool> d;
    public MtNames() { d = new Dictionary<string, bool>(); }
    public MtNames(StringComparer c) { d = new Dictionary<string, bool>(c); }
    public MtNames(string[] a) : this() { foreach (var x in a) d[x] = true; }
    public MtNames(string[] a, StringComparer c) : this(c) { foreach (var x in a) d[x] = true; }
    public bool Add(string x) { if (d.ContainsKey(x)) return false; d[x] = true; return true; }
    public bool Contains(string x) { return d.ContainsKey(x); }
    public int Count { get { return d.Count; } }
}

// One picture of a layout file: where it lay when it was laid out, the .tpf, and when that was saved.
class MtPlanPic { public string Path; public string File; public DateTime Time; }

// A pack folder: on the disk, or only known from the paths in layout files.
class MtDir {
    public string Path; public string Leaf; public string Day; public bool Guess;
    public List<string> Names = new List<string>();
    internal List<MtPlanPic> Pics = new List<MtPlanPic>();
}

public class MtPlans {
    public Task Done;
    public string Error = "";
    public bool Searched;                  // every place could be looked at in time
    public MtPlan[] Plans = new MtPlan[0];

    int month, day, year; DateTime since;
    volatile bool stop;
    readonly Dictionary<string, MtDir> disk = new Dictionary<string, MtDir>(StringComparer.OrdinalIgnoreCase);
    readonly MtNames wanted = new MtNames();      // names of plans
    readonly MtNames packs = new MtNames();       // packs of plans of this day
    readonly MtNames seen = new MtNames(StringComparer.OrdinalIgnoreCase);
    MtNames guessed; string printFolder;

    // near: looked at first and deeper. others: packs that belong to plans of other days. was: new path -> earlier paths.
    public static MtPlans Start(string[] picPaths, string[] picFiles, DateTime[] picTimes, MtPlan[] plans, DateTime day, string printFolder, string[] near, string[] drives, string[] others, string[] guessed, Dictionary<string, string[]> was, string[] sent, int milliseconds) {
        var s = new MtPlans(); s.Plans = plans; s.year = day.Year; s.month = day.Month; s.day = day.Day; s.since = day.AddDays(-4);
        s.guessed = new MtNames(); foreach (var g in guessed) s.guessed.Add(Norm(Leaf(g)));   // by pack name, so it still holds after the folder was moved
        s.printFolder = (printFolder ?? "").TrimEnd('\\', '/');
        s.Done = Task.Factory.StartNew(() => {
            try {
                var pics = new MtPlanPic[picPaths.Length];
                for (int i = 0; i < pics.Length; i++) pics[i] = new MtPlanPic { Path = picPaths[i], File = picFiles[i], Time = picTimes[i] };
                s.Work(pics, near, drives, new MtNames(Array.ConvertAll<string, string>(others, Norm)), was, new MtNames(sent, StringComparer.OrdinalIgnoreCase), milliseconds);
            } catch (Exception x) { s.Error = (x is AggregateException ? x.InnerException : x).Message; }
        }, TaskCreationOptions.LongRunning);
        return s;
    }

    // Path helpers of our own, as in Laid.ps1: .NET refuses to take apart a path with signs Windows does not allow.
    static string Leaf(string path) { int i = path.LastIndexOfAny(new[] { '\\', '/' }); return i < 0 ? path : path.Substring(i + 1); }
    static string Parent(string path) { int i = path.LastIndexOfAny(new[] { '\\', '/' }); return i < 0 ? "" : path.Substring(0, i); }
    static readonly string[] Kinds = { ".psd", ".png", ".jpg", ".jpeg", ".tif", ".tiff" };
    static string Stem(string path) {
        var n = Leaf(path); int i = n.LastIndexOf('.');
        return i > 0 && Array.IndexOf(Kinds, n.Substring(i).ToLowerInvariant()) >= 0 ? n.Substring(0, i) : n;
    }
    // See Laid.ps1: an item number (货号) is not an order number.
    static readonly Regex orderNumber = new Regex("(?<![A-Za-z0-9])[Dd][0-9]{2}(0[1-9]|1[0-2])(0[1-9]|[12][0-9]|3[01])[0-9]{6,14}(?![0-9])");
    static bool HasOrderNumber(string name) { return orderNumber.IsMatch(name); }

    // ---------- names ----------
    // Without the browser's " (1)", the 【number】 in front, spaces, and the signs Windows does not allow in a name.
    public static string Norm(string s) {
        s = Regex.Replace((s ?? "").Trim(), @"\.zip$", "", RegexOptions.IgnoreCase);
        s = Regex.Replace(s, @"\s*[\(（]\d{1,2}[\)）]$", "");
        s = Regex.Replace(s, @"^\s*【[^】]*】", "");
        try { s = s.Normalize(NormalizationForm.FormKC); } catch { }
        s = Regex.Replace(s, "[<>:\"/\\\\|?*\\x00-\\x1F]", "_");
        return Regex.Replace(s, @"\s+", "").TrimEnd('.', '_').ToUpperInvariant();
    }
    // The plan names a folder can stand for: its whole name, or the name before the pack's number and the warehouse.
    static string[] NamesOf(string leaf) {
        var n = Norm(leaf); var a = new List<string> { n };
        var m = Regex.Replace(n, @"【[^】]*】$", ""); if (!a.Contains(m)) a.Add(m.TrimEnd('.', '_'));
        m = Regex.Replace(m, @"-\d{6}$", ""); if (!a.Contains(m)) a.Add(m.TrimEnd('.', '_'));
        return a.ToArray();
    }
    // GOFO-丙-8，... -> GOFO-丙-8
    static string Code(string name) {
        var m = Regex.Match(name, @"^([^,]*?-\d+),"); return m.Success ? m.Groups[1].Value : "";
    }
    static string GroupOf(string name) { var m = Regex.Match(name, @"([一二三四五六七八九十]+|\d+|[大小甲红白]|特殊)组"); return m.Success ? m.Value : ""; }

    // ---------- the day a path says ----------
    const string Sep = @"\s*[.\-_月]\s*";
    // "12.27" of one folder name, "" when it says none. weak: a name like 八组12.27, where the numbers may be order numbers.
    string DayOf(string name, out bool weak) {
        weak = false; name = name.Trim();
        var m = Regex.Match(name, @"^(?:(20\d\d)\s*[.\-_/年]?\s*)?(\d{1,2})" + Sep + @"(\d{1,2})\s*[日号]?$");
        if (!m.Success) m = Regex.Match(name, @"^(20\d\d)?(\d\d)(\d\d)$");
        if (!m.Success) m = Regex.Match(name, @"提前(?:打印|打)?\s*(?:(20\d\d)\s*[.\-_年]\s*)?(\d{1,2})" + Sep + @"(\d{1,2})(?!\d)");
        if (!m.Success) {
            m = Regex.Match(name, @"(?<![\d.])(?:(20\d\d)\s*[.\-_年]\s*)?(\d{1,2})\s*[.月]\s*(\d{1,2})(?![\d.]|\s*[件米个张])");
            weak = m.Success && name.Contains("组");
        }
        if (!m.Success) return "";
        int mo = int.Parse(m.Groups[2].Value), d = int.Parse(m.Groups[3].Value);
        if (mo < 1 || mo > 12 || d < 1 || d > 31) return "";
        if (m.Groups[1].Success && int.Parse(m.Groups[1].Value) != year) return "另一年的 " + mo + "." + d;
        return mo + "." + d;
    }
    string Today { get { return month + "." + day; } }
    // The nearest folder around the order folder that says a day decides.
    string DayOfPath(string orderFolder) {
        string maybe = "";
        for (var p = Parent(orderFolder); p != ""; p = Parent(p)) {
            bool weak; var d = DayOf(Leaf(p), out weak);
            if (d == "") continue;
            if (!weak) return d;
            if (d == Today) maybe = d;
        }
        return maybe;
    }

    MtDir NewDir(string path) {
        var d = new MtDir { Path = path, Leaf = Leaf(path) };
        d.Names.AddRange(NamesOf(d.Leaf)); d.Day = DayOfPath(path); d.Guess = guessed.Contains(d.Names[0]);
        return d;
    }

    // ---------- order folders on this PC ----------
    static readonly string[] Skip = { "Windows", "Windows.old", "Program Files", "Program Files (x86)", "ProgramData", "AppData", "Recovery", "PerfLogs", "$Recycle.Bin", "$WinREAgent", "$SysReset", "System Volume Information", "MSOCache", "node_modules", ".git", "已解压压缩包", "核对表" };
    const int Cloud = 0x1000 | 0x40000 | 0x400000;   // would have to be fetched from the internet

    bool Fits(string leaf) {
        var names = NamesOf(leaf);
        foreach (var n in names) if (wanted.Contains(n)) return true;
        return packs.Contains(names[0]);
    }
    readonly Dictionary<string, List<int>> codes = new Dictionary<string, List<int>>();   // GOFO-8|八组 -> plans
    // In the folder of this day also a folder whose name fits only half: shown, never counted.
    bool Half(DirectoryInfo c) {
        var n = Norm(c.Name); var code = Code(n);
        return code != "" && codes.ContainsKey(code + "|" + GroupOf(n)) && DayOfPath(c.FullName) == Today;
    }
    void Add(string path) { lock (disk) if (!disk.ContainsKey(path)) disk[path] = NewDir(path); }
    void Walk(string root, int depth, bool near) {
        var level = new List<KeyValuePair<DirectoryInfo, int>> { new KeyValuePair<DirectoryInfo, int>(new DirectoryInfo(root), depth) };
        while (level.Count > 0) {
            var next = new List<KeyValuePair<DirectoryInfo, int>>();
            foreach (var e in level) {
                if (stop) return;
                lock (seen) if (!seen.Add(e.Key.FullName.TrimEnd('\\', '/') + "|" + e.Value)) continue;
                try {
                    foreach (var c in e.Key.EnumerateDirectories()) {
                        if (stop) return;
                        if (Fits(c.Name) || Half(c)) { Add(c.FullName); continue; }
                        if (Array.Exists(Skip, n => string.Equals(n, c.Name, StringComparison.OrdinalIgnoreCase))) continue;
                        if (string.Equals(c.FullName, printFolder, StringComparison.OrdinalIgnoreCase)) continue;
                        var a = c.Attributes;
                        if ((a & FileAttributes.System) != 0 || (!near && ((a & FileAttributes.ReparsePoint) != 0 || ((int)a & Cloud) != 0))) continue;
                        // Folders of another day are not looked into; the folder of this day is, two steps further.
                        bool weak; var d = DayOf(c.Name, out weak);
                        if (d != "" && !weak && d != Today) continue;
                        int left = d == Today ? Math.Max(e.Value - 1, 3) : e.Value - 1;
                        if (left > 0) next.Add(new KeyValuePair<DirectoryInfo, int>(c, left));
                    }
                } catch { }   // no right to look inside
            }
            level = next;
        }
    }

    // ---------- the work ----------
    static string Join(IEnumerable<string> a) { return string.Join("、", new List<string>(a).ToArray()); }
    static string Tpf(string file) { return Path.GetFileNameWithoutExtension(Leaf(file)); }
    // 4 八组 8-38、6 九组 9 等 3 个
    static string[] FilesOf(IEnumerable<MtPlanPic> pics) {
        var n = new Dictionary<string, int>(); foreach (var p in pics) { int c; var f = Tpf(p.File); n.TryGetValue(f, out c); n[f] = c + 1; }
        var l = new List<string>(n.Keys); l.Sort((a, b) => n[a] != n[b] ? n[b].CompareTo(n[a]) : string.CompareOrdinal(a, b)); return l.ToArray();
    }
    static string Say(string[] files) { return files.Length == 0 ? "" : files.Length <= 2 ? Join(files) : files[0] + "、" + files[1] + " 等 " + files.Length + " 个"; }

    void Work(MtPlanPic[] pics, string[] near, string[] drives, MtNames others, Dictionary<string, string[]> was, MtNames sent, int milliseconds) {
        var byName = new Dictionary<string, List<int>>(); var byPack = new Dictionary<string, int>(); var byPath = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        for (int i = 0; i < Plans.Length; i++) {
            var p = Plans[i];
            foreach (var t in p.Names) { var n = Norm(t); if (n == "") continue; List<int> l; if (!byName.TryGetValue(n, out l)) byName[n] = l = new List<int>(); if (!l.Contains(i)) l.Add(i); wanted.Add(n); }
            foreach (var t in p.Packs) { var n = Norm(t); if (n != "") { byPack[n] = i; packs.Add(n); } }
            foreach (var f in p.Folders) { byPath[f] = i; foreach (var k in was.Keys) if (Array.Exists(was[k], o => string.Equals(o, f, StringComparison.OrdinalIgnoreCase))) byPath[k] = i; }
        }

        foreach (var n in byName) { var c = Code(n.Key); if (c == "") continue; c += "|" + GroupOf(n.Key); List<int> l; if (!codes.TryGetValue(c, out l)) codes[c] = l = new List<int>(); foreach (var i in n.Value) if (!l.Contains(i)) l.Add(i); }

        // Folders in layout files.
        var laid = new Dictionary<string, MtDir>(StringComparer.OrdinalIgnoreCase); var index = new Dictionary<string, List<MtPlanPic>>(StringComparer.OrdinalIgnoreCase);
        foreach (var p in pics) {
            var dir = Parent(p.Path).Replace('/', '\\'); MtDir d;
            if (!laid.TryGetValue(dir, out d)) laid[dir] = d = NewDir(dir);
            d.Pics.Add(p);
            List<MtPlanPic> l; var s = Stem(p.Path); if (!index.TryGetValue(s, out l)) index[s] = l = new List<MtPlanPic>(); l.Add(p);
        }

        // Folders on the disk: where the plugin put them, where orders of other days lay, the usual places, then the drives.
        foreach (var f in byPath.Keys) if (Directory.Exists(f)) Add(f);
        var places = new List<string>(near);
        foreach (var d in laid.Values) {
            if (Directory.Exists(d.Path) && Fits(d.Leaf)) Add(d.Path);
            string top = Parent(d.Path);
            for (var p = top; p != ""; p = Parent(p)) { bool weak; if (DayOf(Leaf(p), out weak) != "" && !weak) { top = Parent(p); break; } }
            if (top.Length > 2 && !places.Contains(top)) places.Add(top);
        }
        var jobs = new List<Task>();
        foreach (var n in places) { var p = n; jobs.Add(Task.Factory.StartNew(() => { try { if (Directory.Exists(p)) Walk(p, 4, true); } catch { } }, TaskCreationOptions.LongRunning)); }
        foreach (var n in drives) { var p = n; jobs.Add(Task.Factory.StartNew(() => { try { Walk(p, 4, false); } catch { } }, TaskCreationOptions.LongRunning)); }
        Searched = Task.WaitAll(jobs.ToArray(), milliseconds); stop = true;
        MtDir[] have; lock (disk) { have = new MtDir[disk.Count]; disk.Values.CopyTo(have, 0); }

        // Whose folder is it? sure[i], unsure[i], other[i]: on the disk (0) and in layout files (1).
        var sure = new List<MtDir>[2][]; var unsure = new List<KeyValuePair<MtDir, string>>[2][]; var other = new List<MtDir>[Plans.Length];
        for (int k = 0; k < 2; k++) { sure[k] = new List<MtDir>[Plans.Length]; unsure[k] = new List<KeyValuePair<MtDir, string>>[Plans.Length]; }
        for (int i = 0; i < Plans.Length; i++) { for (int k = 0; k < 2; k++) { sure[k][i] = new List<MtDir>(); unsure[k][i] = new List<KeyValuePair<MtDir, string>>(); } other[i] = new List<MtDir>(); }
        for (int k = 0; k < 2; k++) foreach (var d in k == 0 ? have : new List<MtDir>(laid.Values).ToArray()) {
            int i; if (byPack.TryGetValue(d.Names[0], out i) || byPath.TryGetValue(d.Path, out i)) { sure[k][i].Add(d); continue; }
            if (others.Contains(d.Names[0])) continue;       // fetched for a plan of another day
            List<int> l = null; foreach (var n in d.Names) if (byName.TryGetValue(n, out l)) break;
            if (l != null) {
                foreach (var j in l) {
                    if (d.Day != "" && d.Day != Today) other[j].Add(d);
                    else if (d.Day == "") unsure[k][j].Add(new KeyValuePair<MtDir, string>(d, "文件夹外面没写日期"));
                    else if (d.Guess) unsure[k][j].Add(new KeyValuePair<MtDir, string>(d, "压缩包不是插件下的，日期可能差一天"));
                    else if (l.Count > 1) unsure[k][j].Add(new KeyValuePair<MtDir, string>(d, "这天有 " + l.Count + " 个同名的计划"));
                    else sure[k][j].Add(d);
                }
            } else if (d.Day == Today) {
                var c = Code(d.Names[0]); if (c != "" && codes.TryGetValue(c + "|" + GroupOf(d.Names[0]), out l)) foreach (var j in l) unsure[k][j].Add(new KeyValuePair<MtDir, string>(d, "名字对不全：" + d.Leaf));
            }
        }
        Twins(byName, sure, unsure);
        for (int i = 0; i < Plans.Length; i++) Judge(Plans[i], sure[0][i], unsure[0][i], sure[1][i], unsure[1][i], other[i], index, was, sent);
        // More than half of the plans "too few": the numbers in the names are then not one per order, and the count means nothing.
        int counted = 0, fewer = 0; foreach (var p in Plans) { if (p.Counted) counted++; if (p.Fewer) fewer++; }
        if (fewer >= 3 && fewer * 2 > counted) { NoCount = fewer; foreach (var p in Plans) if (p.Fewer) Set(p, "done", Say(p.Files)); }
    }
    public int NoCount;            // the count of orders was not used, that many plans did not match

    // Plans of one day with the very same name. As many different packs as plans: each has its own. Which is whose does not matter then.
    void Twins(Dictionary<string, List<int>> byName, List<MtDir>[][] sure, List<KeyValuePair<MtDir, string>>[][] unsure) {
        foreach (var l in byName.Values) {
            if (l.Count < 2) continue;
            for (int k = 0; k < 2; k++) {
                var open = l.FindAll(i => sure[0][i].Count == 0 && sure[1][i].Count == 0);
                if (open.Count == 0) break;
                var dirs = new List<MtDir>(); var known = new MtNames();
                foreach (var e in unsure[k][open[0]]) if (e.Value.StartsWith("这天有") && known.Add(Key(e.Key, k == 0))) dirs.Add(e.Key);
                if (dirs.Count < open.Count) continue;
                for (int n = 0; n < dirs.Count; n++) sure[k][open[Math.Min(n, open.Count - 1)]].Add(dirs[n]);
                foreach (var i in open) for (int q = 0; q < 2; q++) unsure[q][i].RemoveAll(e => e.Value.StartsWith("这天有"));
            }
        }
    }
    // The pictures in it: a pack fetched twice is still one.
    static string Key(MtDir d, bool onDisk) {
        var s = new List<string>(); if (onDisk) foreach (var f in Images(d.Path)) s.Add(f.Key); else foreach (var p in d.Pics) { var n = Stem(p.Path); if (!s.Contains(n)) s.Add(n); }
        s.Sort(StringComparer.OrdinalIgnoreCase); return string.Join("|", s.ToArray()).ToUpperInvariant();
    }

    // Picture name without ending -> the PSD, or null when there is only the PNG.
    static Dictionary<string, FileInfo> Images(string dir) {
        var a = new Dictionary<string, FileInfo>(StringComparer.OrdinalIgnoreCase);
        foreach (var f in new DirectoryInfo(dir).GetFiles()) {
            var s = Stem(f.Name); if (s == f.Name) continue;
            if (f.Extension.Equals(".psd", StringComparison.OrdinalIgnoreCase)) a[s] = f; else if (!a.ContainsKey(s)) a[s] = null;
        }
        return a;
    }

    // ---------- what the pack held ----------
    // The folder only shows the pictures that are still in it. A picture that was never made into a PSD and whose PNG was
    // deleted, or that got lost while copying, leaves no trace there. The plugin keeps every pack it unpacked in
    // 已解压压缩包\提前打印12.28, so its list of files says what has to be there. Picture name without ending -> file name;
    // null when there is no pack or it cannot be read. twice: names that were in the pack more than once (only one is unpacked).
    static readonly string[] InPack = { ".psd", ".png", ".jpg", ".jpeg", ".tif", ".tiff" };
    static Dictionary<string, string> Pack(string orderFolder, string[] old, List<string> twice) {
        var from = new List<string> { orderFolder }; from.AddRange(old);
        foreach (var f in from) for (var p = Parent(f); p != "" && Parent(p) != ""; p = Parent(p)) {
            var zip = Parent(p) + Path.DirectorySeparatorChar + "已解压压缩包" + Path.DirectorySeparatorChar + Leaf(p) + Path.DirectorySeparatorChar + Leaf(f) + ".zip";
            try {
                if (!File.Exists(zip)) continue;
                var a = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                foreach (var e in ZipNames(zip)) {
                    var n = Regex.Replace(Leaf(e), "[<>:\"/\\\\|?*\\x00-\\x1F]", "_").TrimEnd(' ', '.'); int i = n.LastIndexOf('.');
                    if (i <= 0 || Array.IndexOf(InPack, n.Substring(i).ToLowerInvariant()) < 0) continue;
                    var s = n.Substring(0, i); if (a.ContainsKey(s)) twice.Add(n); else a[s] = n;
                }
                return a.Count > 0 ? a : null;
            } catch { }
        }
        return null;
    }
    // The names in a zip, from the list at its end. Written out here: Windows PowerShell does not always hand System.IO.Compression to the compiler.
    static List<string> ZipNames(string zip) {
        var names = new List<string>();
        using (var s = new FileStream(zip, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) {
            int n = (int)Math.Min(s.Length, 65557); var b = new byte[n]; s.Position = s.Length - n; Fill(s, b);
            int e = n - 22; while (e >= 0 && BitConverter.ToUInt32(b, e) != 0x06054b50) e--;
            if (e < 0) throw new InvalidDataException();
            long size = BitConverter.ToUInt32(b, e + 12), at = BitConverter.ToUInt32(b, e + 16);
            if (at == 0xFFFFFFFF || size == 0xFFFFFFFF || BitConverter.ToUInt16(b, e + 10) == 0xFFFF) {      // larger than 4 GB
                if (e < 20 || BitConverter.ToUInt32(b, e - 20) != 0x07064b50) throw new InvalidDataException();
                var h = new byte[56]; s.Position = BitConverter.ToInt64(b, e - 12); Fill(s, h);
                if (BitConverter.ToUInt32(h, 0) != 0x06064b50) throw new InvalidDataException();
                size = BitConverter.ToInt64(h, 40); at = BitConverter.ToInt64(h, 48);
            }
            if (size > 64 * 1024 * 1024) throw new InvalidDataException();
            var d = new byte[(int)size]; s.Position = at; Fill(s, d);
            for (int p = 0; p + 46 <= d.Length && BitConverter.ToUInt32(d, p) == 0x02014b50;) {
                int l = BitConverter.ToUInt16(d, p + 28);
                var name = Encoding.UTF8.GetString(d, p + 46, l);
                if (!name.EndsWith("/") && !name.EndsWith("\\")) names.Add(name);
                p += 46 + l + BitConverter.ToUInt16(d, p + 30) + BitConverter.ToUInt16(d, p + 32);
            }
        }
        return names;
    }
    static void Fill(Stream s, byte[] b) { int n = 0, r; while (n < b.Length && (r = s.Read(b, n, b.Length - n)) > 0) n += r; if (n < b.Length) throw new EndOfStreamException(); }
    // What was in the packs of these folders and is neither in the folders nor in a layout file. packed: pictures in the packs.
    List<string> Lost(MtDir[] dirs, Dictionary<string, List<MtPlanPic>> index, Dictionary<string, string[]> was, out int packed) {
        var need = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase); var twice = new List<string>(); var have = new MtNames(StringComparer.OrdinalIgnoreCase);
        foreach (var d in dirs) {
            string[] old; if (!was.TryGetValue(d.Path, out old)) old = new string[0];
            var t = new List<string>(); var a = Pack(d.Path, old, t);
            if (a != null) { foreach (var e in a) need[e.Key] = e.Value; foreach (var x in t) if (!twice.Contains(x)) twice.Add(x); }
            try { if (Directory.Exists(d.Path)) foreach (var e in Images(d.Path)) have.Add(e.Key); } catch { }
        }
        packed = need.Count + twice.Count;
        var lost = new List<string>();
        foreach (var e in need) {
            if (have.Contains(e.Key)) continue;
            List<MtPlanPic> hits; bool laid = false;
            if (index.TryGetValue(e.Key, out hits)) foreach (var h in hits) if (Array.Exists(dirs, d => Norm(Leaf(Parent(h.Path))) == d.Names[0])) { laid = true; break; }
            if (!laid) lost.Add(e.Value + "（文件夹里没有，压缩包里有）");
        }
        foreach (var x in twice) lost.Add(x + "（包里有两张同名的，只解压出一张）");
        return lost;
    }
    // How many orders these picture names belong to, or -1 when one of them holds no order number.
    static int OrdersIn(IEnumerable<string> stems) {
        var n = new MtNames(StringComparer.OrdinalIgnoreCase);
        foreach (var s in stems) { var m = orderNumber.Match(s); if (!m.Success) return -1; n.Add(m.Value); }
        return n.Count;
    }

    class Count { public int Total, Laid, Changed, NoPsd; public List<MtPlanPic> By = new List<MtPlanPic>(); public List<string> Missing = new List<string>(); public bool Broken, Old; public MtNames All = new MtNames(StringComparer.OrdinalIgnoreCase); public int Orders = -1; }
    // How many pictures of these folders are in layout files.
    Count Look(MtPlan p, IEnumerable<MtDir> dirs, Dictionary<string, List<MtPlanPic>> index, Dictionary<string, string[]> was) {
        var c = new Count(); var done = new Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase);
        foreach (var d in dirs) {
            Dictionary<string, FileInfo> img; try { img = Images(d.Path); } catch { c.Broken = true; continue; }
            string[] old; if (!was.TryGetValue(d.Path, out old)) old = new string[0];
            foreach (var e in img) {
                if (done.ContainsKey(e.Key) && done[e.Key]) continue;       // the same piece in a second pack
                bool first = !done.ContainsKey(e.Key);
                if (first) { c.Total++; if (e.Value == null) c.NoPsd++; }
                List<MtPlanPic> hits; MtPlanPic best = null; bool changed = true, older = false;
                if (index.TryGetValue(e.Key, out hits)) foreach (var h in hits) {
                    var from = Parent(h.Path).Replace('/', '\\');
                    bool place = Same(from, d.Path) || Array.Exists(old, o => Same(from, o));
                    if (!place) {
                        // The same piece from another folder. A piece that is printed again has its number in an old file too.
                        if (!HasOrderNumber(e.Key)) { if (Norm(Leaf(from)) != d.Names[0] || !Regex.IsMatch(d.Names[0], @"-\d{6}(【[^】]*】)?$")) continue; }
                        else { var day = DayOfPath(from); if ((day != "" && day != Today) || h.Time < since) { older = true; continue; } }
                    }
                    if (best == null || h.Time > best.Time) best = h;
                    if (!place || e.Value == null || e.Value.LastWriteTime <= h.Time.AddSeconds(3)) changed = false;
                }
                done[e.Key] = best != null; c.All.Add(e.Key);
                if (best != null) { c.Laid++; c.By.Add(best); if (changed) c.Changed++; c.Missing.Remove(e.Key); } else if (first) { c.Missing.Add(e.Key); if (older) c.Old = true; }
            }
        }
        c.Orders = OrdersIn(done.Keys);
        return c;
    }
    static bool Same(string a, string b) { return string.Equals(a.Replace('/', '\\'), b.Replace('/', '\\'), StringComparison.OrdinalIgnoreCase); }

    void Judge(MtPlan p, List<MtDir> here, List<KeyValuePair<MtDir, string>> hereMaybe, List<MtDir> there, List<KeyValuePair<MtDir, string>> thereMaybe, List<MtDir> other, Dictionary<string, List<MtPlanPic>> index, Dictionary<string, string[]> was, MtNames sent) {
        string note = "";
        foreach (var d in other) if (d.Pics.Count > 0) { note = "。" + d.Day + " 有同名的排过，是另一天的"; break; }
        p.Paths = here.ConvertAll(d => d.Path).ToArray();
        if (here.Count > 0) {
            var c = Look(p, here, index, was); p.Total = c.Total; p.Laid = c.Laid; p.Missing = c.Missing.ToArray(); p.Files = FilesOf(c.By); var by = Say(p.Files);
            if (c.Broken) { Set(p, "look", "文件夹打不开，没法核对"); return; }
            if (c.Total == 0) {
                if (there.Count > 0) { GoneChecked(p, there, index, was, "图已经不在文件夹里", "图已经不在文件夹里，和压缩包对过，一张不少", "图已经不在文件夹里"); return; }
                Set(p, "todo", "文件夹在，里面没有图" + Why(p)); return;
            }
            int packed; var lost = Lost(here.ToArray(), index, was, out packed);
            string less = lost.Count > 0 ? "少了 " + lost.Count + " 张图：压缩包里有 " + packed + " 张，文件夹里没有它们" : "";
            string psd = c.NoPsd > 0 ? "，有 " + c.NoPsd + " 张还没转成 PSD" : "";
            if (lost.Count > 0) { var m = new List<string>(p.Missing); m.AddRange(lost); p.Missing = m.ToArray(); p.Lost = lost.Count; }
            p.Counted = p.Orders > 0 && c.Orders >= 0;
            if (c.Laid == c.Total) {
                if (less != "") { Set(p, "part", less + "（文件夹里的 " + c.Total + " 张都排了：" + by + "）"); return; }
                if (c.Changed > 0) Set(p, "look", "排过（" + by + "），但 " + c.Changed + " 张图后来又改过");
                else if (p.Trouble != "") Set(p, "look", "排过（" + by + "），但插件说" + p.Trouble);
                else if (p.GotQty >= 0 && p.Qty > p.GotQty) Set(p, "look", "下载时是 " + p.GotQty + " 件，现在 " + p.Qty + " 件，后来加的没下（排过的：" + by + "）");
                else if (p.Orders > 0 && c.Orders >= 0 && c.Orders < p.Orders) { p.Fewer = true; Set(p, "look", "图只有 " + c.Orders + " 单的，计划写着 " + p.Orders + " 单，看看是不是少了图或者后来加了单（" + by + "）"); }
                else Set(p, "done", by);
                return;
            }
            if (c.Laid > 0) { Set(p, "part", "只排了 " + c.Laid + "/" + c.Total + " 张（" + by + "）" + psd + (less != "" ? "，还" + less : "")); return; }
            foreach (var d in here) if (sent.Contains(d.Path)) { Set(p, "look", "发送过，没看到存好的 .tpf，看看蒙泰里存了没有"); return; }
            // Laid out from another copy whose picture names are different.
            if (there.Count > 0) { Gone(p, there, "和现在文件夹里的图对不上"); p.Kind = "look"; p.Unchecked = false; return; }
            Set(p, "todo", "下载好了，" + c.Total + " 张图" + psd + (less != "" ? "，" + less : "") + (c.Old ? "。以前的 .tpf 里有同样的图，可能是重打的" : note)); return;
        }
        if (there.Count > 0) { GoneChecked(p, there, index, was, "文件夹不在这台电脑上了，没核对张数", "文件夹不在了，和压缩包对过，一张不少", "文件夹不在这台电脑上了"); return; }
        if (hereMaybe.Count > 0) {
            var dirs = hereMaybe.ConvertAll(e => e.Key); var c = Look(p, dirs, index, was); p.Paths = dirs.ConvertAll(d => d.Path).ToArray(); p.Total = c.Total; p.Laid = c.Laid; p.Missing = c.Missing.ToArray(); p.Files = FilesOf(c.By);
            if (c.Laid == 0 && !c.Broken && thereMaybe.Count == 0) Set(p, "todo", "没看到排过。有个像的文件夹，" + hereMaybe[0].Value);
            else Set(p, "look", hereMaybe[0].Value + (c.Laid > 0 ? "。像是排过 " + c.Laid + "/" + c.Total + " 张（" + Say(p.Files) + "）" : "。有同名的排过"));
            return;
        }
        if (thereMaybe.Count > 0) {
            var l = new List<MtPlanPic>(); foreach (var e in thereMaybe) l.AddRange(e.Key.Pics); var last = DateTime.MinValue; foreach (var x in l) if (x.Time > last) last = x.Time;
            p.Files = FilesOf(l);
            if (last >= since) { Set(p, "look", thereMaybe[0].Value + "。有同名的排过（" + Say(p.Files) + "，" + last.Month + "月" + last.Day + "日存的）"); return; }
        }
        Set(p, "none", (p.Busy ? "插件正在下载" : p.Trouble != "" ? "插件说" + p.Trouble : p.Download == "redownload" ? "网页显示有人下载过，这台电脑上没找到" : "这台电脑上没找到文件") + note);
    }
    static string Why(MtPlan p) { return p.Trouble != "" ? "，插件说" + p.Trouble : ""; }
    void Gone(MtPlan p, List<MtDir> dirs, string why) {
        var l = new List<MtPlanPic>(); foreach (var d in dirs) l.AddRange(d.Pics);
        var n = new MtNames(StringComparer.OrdinalIgnoreCase); foreach (var x in l) n.Add(Stem(x.Path));
        p.Files = FilesOf(l); p.Laid = n.Count; p.Unchecked = true; Set(p, "done", Say(p.Files) + "（" + n.Count + " 张，" + why + "）");
    }
    // The same, with the pictures counted against the pack when the pack is still there.
    void GoneChecked(MtPlan p, List<MtDir> there, Dictionary<string, List<MtPlanPic>> index, Dictionary<string, string[]> was, string unknown, string whole, string gone) {
        int packed; var lost = Lost(there.ToArray(), index, was, out packed);
        Gone(p, there, packed > 0 ? whole : unknown);
        if (packed > 0) p.Unchecked = false;
        if (lost.Count > 0) { p.Missing = lost.ToArray(); p.Lost = lost.Count; Set(p, "part", "少了 " + lost.Count + " 张图：压缩包里有 " + packed + " 张，只排了 " + p.Laid + " 张（" + Say(p.Files) + "），" + gone); }
    }
    static void Set(MtPlan p, string kind, string text) { p.Kind = kind; p.Text = text; }
}
'@
}

# ---------- the lists ----------
function Get-PlanFolder { return Join-Path (Join-Path $(if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { [System.IO.Path]::GetTempPath() }) '生产计划助手') 'plans' }

# The plugin may be putting a new file in place right now.
function Read-SharedText([string]$path) {
    for ($i = 0; ; $i++) {
        try {
            $s = New-Object System.IO.FileStream $path, 'Open', 'Read', 'ReadWrite, Delete'
            try { $r = New-Object System.IO.StreamReader $s, ([System.Text.Encoding]::UTF8); return $r.ReadToEnd() } finally { $s.Dispose() }
        } catch { if ($i -ge 3) { throw }; Start-Sleep -Milliseconds 150 }
    }
}
function ConvertFrom-PlanTime($ms) { return (New-Object DateTime 1970, 1, 1, 0, 0, 0, ([DateTimeKind]::Utc)).AddMilliseconds([double]$ms).ToLocalTime() }
function Get-JsonValue($o, [string]$name, $else) { $p = $o.PSObject.Properties[$name]; if ($null -eq $p -or $null -eq $p.Value) { return $else }; return $p.Value }

# All lists, the day read last first. Two browsers on one PC each write their own file: put together, the later one counts.
# Each: Day, At, Total/Sum/Count (as the page showed them at the last reading), NoQty, Filters, Plans, Bad (files that cannot be read).
function Read-PlanLists {
    $dir = Get-PlanFolder; $days = @{}; $bad = @()
    if (Test-Path -LiteralPath $dir) {
        foreach ($f in [System.IO.Directory]::GetFiles($dir, '*.json')) {
            $n = [System.IO.Path]::GetFileName($f)
            if ($n -notmatch '^(\d{4})-(\d\d)-(\d\d)_') { continue }
            try {
                $day = New-Object DateTime ([int]$Matches[1]), ([int]$Matches[2]), ([int]$Matches[3])
                $j = ConvertFrom-Json (Read-SharedText $f)
                $at = ConvertFrom-PlanTime $j.at
                $key = $day.ToString('yyyy-MM-dd')
                if (-not $days.ContainsKey($key)) { $days[$key] = @{ Day = $day; At = [DateTime]::MinValue; Plans = [ordered]@{} } }
                $d = $days[$key]
                if ($at -gt $d.At) {
                    $d.At = $at; $d.Total = Get-JsonValue $j 'total' $null; $d.Sum = [int](Get-JsonValue $j 'sum' 0); $d.Count = [int](Get-JsonValue $j 'count' 0)
                    $d.NoQty = [int](Get-JsonValue $j 'noQty' 0); $d.Filters = @(Get-JsonValue $j 'filters' @())
                }
                foreach ($p in @($j.plans)) {
                    $id = [string]$p.id; $seen = ConvertFrom-PlanTime (Get-JsonValue $p 'seen' 0)
                    $row = @{
                        Id = $id; Title = [string]$p.title; Group = [string](Get-JsonValue $p 'group' ''); Qty = Get-JsonValue $p 'qty' $null; Orders = $(if ($null -ne ($n = Get-JsonValue $p 'orders' $null)) { [int]$n } else { -1 }); GotQty = $(if ($null -ne ($n = Get-JsonValue $p 'gotQty' $null)) { [int]$n } else { -1 }); Seen = $seen
                        Names = @(@([string]$p.title) + @(Get-JsonValue $p 'names' @())); Packs = @(Get-JsonValue $p 'packs' @()); Folders = @(Get-JsonValue $p 'folders' @())
                        Trouble = [string](Get-JsonValue $p 'trouble' ''); Busy = [bool](Get-JsonValue $p 'busy' $false); Download = [string](Get-JsonValue $p 'download' '')
                    }
                    $old = $d.Plans[$id]
                    if ($old) {
                        $new = $(if ($row.Seen -ge $old.Seen) { $row } else { $old })
                        foreach ($k in 'Names', 'Packs', 'Folders') { $new[$k] = @(@($row[$k]) + @($old[$k]) | Where-Object { $_ } | Select-Object -Unique) }
                        # One browser fetched it, the other one does not know.
                        if (-not $row.Trouble -or -not $old.Trouble) { $new.Trouble = $(if ($new.Packs.Count) { '' } else { "$($row.Trouble)$($old.Trouble)" }) }
                        $row = $new
                    }
                    $d.Plans[$id] = $row
                }
            } catch { $bad += $n }
        }
    }
    $list = @($days.Values | Where-Object { $_.Plans.Count } | Sort-Object { $_.At } -Descending)
    return @{ Lists = $list; Bad = $bad }
}

# 八组, 丙组 ... in the order the other parts of the tool use; plans without a group last.
function Get-PlanGroups($plans) {
    $names = @($plans | ForEach-Object { $_.Group } | Select-Object -Unique)
    $at = 0
    return @(@(foreach ($n in $names) { [PSCustomObject]@{ Name = $n; At = $at++; Rank = $(if ($n -match '未标|^$') { 999 } else { Get-GroupRank $(if ($n -match '^[甲乙丙丁戊己庚辛壬癸]组$') { $n.Substring(0, 1) } else { $n }) }) } }) | Sort-Object Rank, At | ForEach-Object { $_.Name })
}
function Get-PlanGroupLabel([string]$g) { if (-not $g -or $g -match '未标') { return '没写组名的' }; return $g }
# Groups other people do: left out by the person, remembered. A group never seen before is always looked at.
function Get-PlanGroupsOff { try { return @([System.IO.File]::ReadAllText((Join-Path $script:DataDir 'plan_groups_off.txt')) -split '\r?\n' | Where-Object { $_ }) } catch { return @() } }
function Set-PlanGroupsOff([string[]]$groups) { Write-DataFile 'plan_groups_off.txt' (@($groups) -join "`r`n") }

# ---------- starting a look ----------
function Get-GuessedFolders { try { return @((Read-SharedText (Join-Path (Split-Path -Parent (Get-PlanFolder)) 'guessed_folders.txt')) -split '\r?\n' | Where-Object { $_ }) } catch { return @() } }

function Get-PlanPlaces {
    $near = @('Desktop', 'CommonDesktopDirectory', 'MyDocuments' | ForEach-Object { [Environment]::GetFolderPath($_) })
    foreach ($r in $env:USERPROFILE, $env:OneDrive) { if ($r) { foreach ($n in 'Desktop', '桌面', 'Downloads', '下载') { $near += (Join-Path $r $n) } } }
    try { $k = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction Stop).'{374DE290-123F-4565-9164-39C4925E467B}'; if ($k) { $near += [Environment]::ExpandEnvironmentVariables($k) } } catch { }
    # Folders the person has worked with in this tool.
    foreach ($g in $script:GroupDir, $script:SortDir) { if ($g) { $near += $g; $p = Split-Path -Parent $g; if ($p -and (Split-Path -Parent $p)) { $near += $p; $q = Split-Path -Parent $p; if (Split-Path -Parent $q) { $near += $q } } } }
    $d = @(try { [System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -or $_.DriveType -eq 'Network' } | ForEach-Object { $_.Name } } catch { })
    return @{ Near = [string[]]@($near | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') } | Select-Object -Unique); Drives = [string[]]$d }
}

function Wait-PlanTask($task, [int]$ms) { [void]$task.Wait($ms) }   # PlansUi.ps1 keeps its window alive here

# Looks for every plan of the list. $all: every list, to know the packs of other days.
function Start-PlanLook($list, $all, [string]$printFolder) {
    $plans = foreach ($r in $list.Plans.Values) {
        New-Object MtPlan -Property @{ Id = $r.Id; Title = $r.Title; Group = $r.Group; Trouble = $r.Trouble; Download = $r.Download; Busy = $r.Busy; Orders = $r.Orders; Qty = $(if ($null -ne $r.Qty) { [int]$r.Qty } else { -1 }); GotQty = $r.GotQty; Names = [string[]]@($r.Names); Packs = [string[]]@($r.Packs | Where-Object { $_ }); Folders = [string[]]@($r.Folders | Where-Object { $_ }) }
    }
    $others = @(foreach ($l in $all) { if ($l.Day -ne $list.Day) { foreach ($r in $l.Plans.Values) { $r.Packs } } })
    $was = New-Object 'System.Collections.Generic.Dictionary[string,string[]]' ([System.StringComparer]::OrdinalIgnoreCase)
    $map = Get-MovedPaths; foreach ($k in $map.Keys) { $was[$k] = [string[]]@(Get-FormerPaths $map $k) }
    $sent = [string[]]@((Get-SentLog).Keys)
    $where = Get-PlanPlaces
    $laid = [MtLaid]::Start($printFolder, $script:PlanDays, $script:LaidTimeout, [string[]]@(), [string[]]@(), [bool[]]@())
    Wait-PlanTask $laid.Done ($script:LaidTimeout + 5000)
    $look = [MtPlans]::Start($laid.PicPaths, $laid.PicFiles, $laid.PicTimes, [MtPlan[]]@($plans), $list.Day, $printFolder, $where.Near, $where.Drives, [string[]]@($others | Where-Object { $_ }), [string[]]@(Get-GuessedFolders), $was, $sent, $script:PlanSearch)
    Wait-PlanTask $look.Done ($script:PlanSearch + 30000)
    return @{ Laid = $laid; Look = $look; List = $list }
}

# ---------- what to say ----------
function Get-PlanAge([DateTime]$at, [DateTime]$now) {
    $m = [int][Math]::Floor(($now - $at).TotalMinutes)
    if ($at.Date -ne $now.Date) { return "$($at.Month)月$($at.Day)日 $($at.ToString('HH:mm'))" }
    if ($m -lt 1) { return "$($at.ToString('HH:mm'))，刚刚" }
    if ($m -lt 60) { return "$($at.ToString('HH:mm'))，$m 分钟前" }
    return "$($at.ToString('HH:mm'))，$([int][Math]::Floor($m / 60)) 小时前"
}
# Everything that keeps the list or the look from being complete. Empty = "nothing is missing" may be said.
function Get-PlanDoubts($list, $laid, $look, [DateTime]$now, [string]$printFolder, $badFiles = @()) {
    $t = @()
    if (($now - $list.At).TotalMinutes -gt $script:PlanFresh) { $t += "清单是 $(Get-PlanAge $list.At $now)读的，后来加的计划不在里面。在浏览器里点一次插件再查。" }
    if ($list.Filters.Count) { $t += "读清单时网页上还搜着「$($list.Filters -join '、')」，可能不是全部的计划。" }
    if ($null -eq $list.Total) { $t += '网页上没读到总件数，没法核对清单全不全。' }
    elseif ([int]$list.Total -ne $list.Sum) { $t += "网页写着 $($list.Total) 件，清单里只有 $($list.Sum) 件，可能有计划没读到。" }
    if ($list.NoQty -gt 0) { $t += "$($list.NoQty) 个计划没读到件数。" }
    if (-not $printFolder) { $t += '还没定「当天打印文件」在哪，看不到排过什么。' }
    elseif (-not $laid.Complete) {
        if ($laid.Unreadable.Count) { $t += "$($laid.Unreadable.Count) 个 .tpf 读不出来：$(@($laid.Unreadable | Select-Object -First 3 | ForEach-Object { Split-Path -Leaf $_ }) -join '、')。" }
        else { $t += '「当天打印文件」太慢或打不开，没看完。' }
    } elseif ($laid.FileCount -eq 0) { $t += '「当天打印文件」里最近 30 天没有 .tpf，看看文件夹选对了没有。' }
    if ($look.NoCount) { $t += "$($look.NoCount) 个计划的图比网页写的单数少，太多了，多半是单数对不上号，这次没按单数核对。" }
    if ($look.Error) { $t += "查的时候出错：$($look.Error)" }
    if (-not $look.Searched) { $t += '电脑里的文件夹没找完，写着「没下载」的可能其实有。' }
    if (@($badFiles).Count) { $t += "有清单文件读不出来：$(@($badFiles | Select-Object -First 2) -join '、')" }
    return $t
}

$script:PlanKinds = [ordered]@{ todo = '没排'; part = '没排全'; none = '没下载'; look = '拿不准'; done = '排过' }
function Get-PlanSum($plans) { $n = 0; foreach ($p in $plans) { if ($null -ne $p.Qty) { $n += [int]$p.Qty } }; return $n }

# The answers together with what the list says, only the groups that are looked at, what needs doing first.
function Get-PlanRows($run, [string[]]$off) {
    $rank = @{}; $i = 0; foreach ($k in $script:PlanKinds.Keys) { $rank[$k] = $i++ }
    $groups = @(Get-PlanGroups @($run.List.Plans.Values)); $n = 0
    $rows = foreach ($a in $run.Look.Plans) {
        $r = $run.List.Plans[$a.Id]; $n++
        $text = $a.Text
        if ($r.Seen -lt $run.List.At -and $a.Kind -ne 'done') { $text += "。最后一次读网页时没看到它，可能取消了" }
        [PSCustomObject]@{ Id = $a.Id; Title = $r.Title; Name = ($r.Title -replace '^\s*【[^】]*】\s*', ''); Group = $r.Group; Qty = $r.Qty; Kind = $a.Kind; Text = $text; Answer = $a; Off = ($off -contains $r.Group); Rank = $rank[$a.Kind]; GroupAt = [array]::IndexOf($groups, $r.Group); At = $n }
    }
    return @($rows | Sort-Object Rank, GroupAt, At)
}
# One line on top, and its colour: red = something to do, orange = nothing sure, green = nothing missing.
function Get-PlanHeadline($rows, $doubts) {
    $rows = @($rows)
    $open = @($rows | Where-Object { $_.Kind -in 'todo', 'part', 'none' }); $look = @($rows | Where-Object { $_.Kind -eq 'look' })
    if ($rows.Count -eq 0) { return @{ Color = 'orange'; Text = '一个组都没勾，什么都没查。' } }
    if ($open.Count) {
        $by = @(foreach ($k in 'todo', 'part', 'none') { $c = @($open | Where-Object { $_.Kind -eq $k }).Count; if ($c) { "$($script:PlanKinds[$k]) $c 个" } })
        $t = "还差 $($open.Count) 个计划，$(Get-PlanSum $open) 件：$($by -join '，')"
        if ($look.Count) { $t += "，另有 $($look.Count) 个拿不准" }
        return @{ Color = 'red'; Text = $t }
    }
    if ($look.Count) { return @{ Color = 'orange'; Text = "$($look.Count) 个计划拿不准，请看一眼。别的 $($rows.Count - $look.Count) 个都排过了" } }
    if (@($doubts).Count) { return @{ Color = 'orange'; Text = "清单里的 $($rows.Count) 个计划都排过了，但清单可能不全" } }
    $loose = @($rows | Where-Object { $_.Answer.Unchecked }).Count
    return @{ Color = 'green'; Text = "没有漏的：$($rows.Count) 个计划、$(Get-PlanSum $rows) 件都在 .tpf 里$(if ($loose) { "，其中 $loose 个没法核对张数" })" }
}

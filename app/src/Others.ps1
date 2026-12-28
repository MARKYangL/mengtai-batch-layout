# Which orders the other machines have laid out: read from the records that the stats page (print-meter-report) keeps in
# its private repo. Reads only, never writes there. Dot-source after Laid.ps1 and Update.ps1. The windows are in OthersUi.ps1.
# A record says for every .tpf of a machine which order folders are in it, how many pictures, and (page from feat/picture-ids
# on) a mark of 7 letters per picture. With these marks every picture is compared, like Laid.ps1 does with the files of
# this PC. Older records only have folder name and count: there the folder must be the very same pack (its name ends in six
# random digits) and the count must reach ours.
# What another machine did never takes a tick off by itself. That file cannot be opened from here, it may have been
# cancelled, and a wrong "already done" loses an order. It is shown in the row and asked about before a batch.

$script:ShareFile = 'share.dat'    # where and with what the records are read, protected for this Windows user
$script:Share = $null              # Repo, Token, Gid, Key; $null = not connected
$script:ShareLost = $false         # there is a connection file, but it cannot be read here
$script:OtherDays = 7              # records older than this are not read
$script:OtherEvery = 60            # seconds between two looks while the tool is open
$script:OtherWait = 4000           # ms a batch waits for the newest records at most
$script:OtherLook = $null; $script:OtherState = ''; $script:OtherOk = $null; $script:OtherTried = [DateTime]::MinValue; $script:OtherShown = 0; $script:OtherFresh = $false

if (-not ('MtShare' -as [type])) {
Add-Type -TypeDefinition @'
#pragma warning disable
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

// One order folder: what the other machines have of it.
public class MtOther {
    public string Folder; public int Total;
    public string Kind = "none";                 // none, full (every picture), part
    public int Hits, Good;                       // part: how many pictures; Good: of these in ordinary files, not only again
    public bool Exact = true;                    // compared picture by picture; false: only name and count
    public bool Newer;                           // a picture here was written after that .tpf was saved
    public bool OtherPack;                       // the same plan, but another pack: two PCs that download one plan always get two
    public bool OtherPlan;                       // the pictures lay in a folder with the name of another plan there
    public bool Reprint;                         // the folder here is for 补图, 故障 and the like
    public bool Odd;                             // only in files for 补图, 故障 and the like, or in one that does not count
    public string[] Machines = new string[0], Files = new string[0];   // best first
    public DateTime Time;                        // when the best file was saved
}
public class MtMachine {
    public string Name; public DateTime Day, Updated; public int Files;
    public bool Auto;     // a page reads the files of this machine by itself
    public bool Open;     // that page has shown itself in the last 15 minutes
    public bool Mine;     // this PC
}
public class MtLink { public string Problem = "", Gid = "", Key = ""; }

public class MtShare {
    public static string Api = "https://api.github.com";   // only the tests change it
    public Task Done; public string Trouble = "";          // "" ok, key, gone, busy, net, slow
    public static int Version;                             // goes up when a record has changed
    public static int Bad;                                 // records that could not be read
    public static bool PeersKnown;

    class TroubleEx : Exception { public string Kind; public TroubleEx(string k) : base(k) { Kind = k; } }
    class TpfRec { public string Name; public DateTime Time; public bool Odd, Mine; public MachineRec Rec; public Batch[] Batches; }
    class Batch { public string Folder; public int Count; public string[] Pics; public TpfRec File; }
    class MachineRec { public string Name; public DateTime Day, Updated; public string[] By; public TpfRec[] Files; }
    class Cached { public string Sha; public object Value; }
    class DayRec { public string Sha; public List<MachineRec> Machines = new List<MachineRec>(); public int Bad; }

    static readonly object gate = new object();
    static readonly SortedDictionary<string, DayRec> days = new SortedDictionary<string, DayRec>(StringComparer.Ordinal);
    static readonly Dictionary<string, Cached> cache = new Dictionary<string, Cached>(StringComparer.Ordinal);
    static readonly Dictionary<string, DateTime> peers = new Dictionary<string, DateTime>(StringComparer.Ordinal);
    static string peersSha = ""; static int round;
    static readonly DateTime epoch = new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc);

    string repo, token, gid; byte[] key; DateTime until; int myRound;

    public static void Forget() { lock (gate) { round++; days.Clear(); cache.Clear(); peers.Clear(); peersSha = ""; PeersKnown = false; Bad = 0; Version++; } }

    // ---------- reading ----------
    public static MtShare Start(string repo, string token, string gid, string key, int back, int milliseconds) {
        var s = new MtShare { repo = repo, token = token, gid = gid, key = Convert.FromBase64String(key), until = DateTime.UtcNow.AddMilliseconds(milliseconds) };
        lock (gate) s.myRound = round;
        s.Done = Task.Factory.StartNew(() => {
            try { s.Read(DateTime.Today.AddDays(-back)); }
            catch (TroubleEx e) { s.Trouble = e.Kind; }
            catch { s.Trouble = "net"; }
        }, TaskCreationOptions.LongRunning);
        return s;
    }

    void Read(DateTime since) {
        string top = "contents/data/" + gid, first = since.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
        var found = new List<KeyValuePair<string, string>>(); string peerSha = "";
        foreach (var it in ListDir(top)) {
            if (Text(it, "type") != "dir") continue;
            string name = Text(it, "name"); DateTime d;
            if (name == "peers") peerSha = Text(it, "sha");
            else if (IsDay(name, out d) && string.CompareOrdinal(name, first) >= 0) found.Add(new KeyValuePair<string, string>(name, Text(it, "sha")));
        }
        found.Sort((a, b) => string.CompareOrdinal(b.Key, a.Key));   // today first: it counts most when time runs out
        lock (gate) {
            Check();
            foreach (var old in new List<string>(days.Keys)) if (!found.Exists(f => f.Key == old)) { days.Remove(old); Version++; }
        }
        foreach (var f in found) {
            DayRec have; lock (gate) days.TryGetValue(f.Key, out have);
            if (have != null && have.Sha == f.Value) continue;
            var now = new DayRec { Sha = f.Value }; DateTime day; IsDay(f.Key, out day);
            foreach (var it in ListDir(top + "/" + f.Key)) {
                string name = Text(it, "name");
                if (name.Length == 0 || name[0] == '_' || !name.EndsWith(".json", StringComparison.Ordinal)) continue;
                var r = (MachineRec)Cache(top + "/" + f.Key + "/" + Uri.EscapeDataString(name), Text(it, "sha"), o => ToRecord(o, day, name.Substring(0, name.Length - 5)));
                if (r == null) now.Bad++; else now.Machines.Add(r);
            }
            lock (gate) { Check(); days[f.Key] = now; Version++; Bad = 0; foreach (var d in days.Values) Bad += d.Bad; }
        }
        try { ReadPeers(top + "/peers", peerSha); } catch (TroubleEx) { PeersKnown = false; }   // only says which pages are open
    }

    void ReadPeers(string path, string sha) {
        if (sha == "") { lock (gate) { Check(); peers.Clear(); peersSha = ""; PeersKnown = true; } return; }
        if (sha == peersSha) { PeersKnown = true; return; }
        var now = new Dictionary<string, DateTime>();
        foreach (var it in ListDir(path)) {
            string name = Text(it, "name"); if (!name.EndsWith(".json", StringComparison.Ordinal)) continue;
            var t = Cache(path + "/" + Uri.EscapeDataString(name), Text(it, "sha"), o => ToTime(Number(o, "t")));
            if (t != null) now[name.Substring(0, name.Length - 5)] = (DateTime)t;
        }
        lock (gate) { Check(); peers.Clear(); foreach (var p in now) peers[p.Key] = p.Value; peersSha = sha; PeersKnown = true; }
    }

    // Connected to something else meanwhile: what this look brings is not wanted any more.
    void Check() { if (myRound != round) throw new TroubleEx("net"); }

    // A record that has not changed is not read again. Null: it is there but cannot be read.
    object Cache(string path, string sha, Func<Dictionary<string, object>, object> make) {
        Cached c; lock (gate) if (cache.TryGetValue(path, out c) && c.Sha == sha) return c.Value;
        byte[] raw = Get(path, "application/vnd.github.raw+json");
        object v = null;
        try { v = make((Dictionary<string, object>)Json.Parse(Unseal(Encoding.UTF8.GetString(raw), key))); } catch { }
        lock (gate) { Check(); cache[path] = new Cached { Sha = sha, Value = v }; }
        return v;
    }

    List<Dictionary<string, object>> ListDir(string path) {
        var l = Json.Parse(Encoding.UTF8.GetString(Get(path, "application/vnd.github+json"))) as List<object>;
        if (l == null) throw new TroubleEx("net");
        var r = new List<Dictionary<string, object>>();
        foreach (var o in l) { var d = o as Dictionary<string, object>; if (d != null) r.Add(d); }
        return r;
    }

    byte[] Get(string path, string accept) {
        if (DateTime.UtcNow > until) throw new TroubleEx("slow");
        byte[] body; string why = Fetch(repo, token, path, accept, out body);
        if (why != "") throw new TroubleEx(why);
        return body;
    }

    // Only GET, only to GitHub's own address. Not redirected, so the key never goes anywhere else.
    static string Fetch(string repo, string token, string path, string accept, out byte[] body) {
        body = null;
        try {
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
            var q = (HttpWebRequest)WebRequest.Create(Api + "/repos/" + repo + (path == "" ? "" : "/" + path));
            q.Method = "GET"; q.Timeout = 10000; q.ReadWriteTimeout = 10000; q.AllowAutoRedirect = false;
            q.UserAgent = "mengtai-batch-layout"; q.Accept = accept; q.Headers["Authorization"] = "Bearer " + token;
            using (var r = (HttpWebResponse)q.GetResponse()) {
                if ((int)r.StatusCode != 200) return "gone";
                using (var s = r.GetResponseStream()) using (var m = new MemoryStream()) { s.CopyTo(m); body = m.ToArray(); return ""; }
            }
        } catch (WebException e) {
            var r = e.Response as HttpWebResponse; if (r == null) return "net";
            using (r) {
                int c = (int)r.StatusCode;
                if (c == 401) return "key";
                if (c == 429 || c == 403 && (r.Headers["Retry-After"] != null || r.Headers["X-RateLimit-Remaining"] == "0")) return "busy";
                return c == 403 ? "key" : c == 404 ? "gone" : "net";
            }
        } catch { return "net"; }
    }

    // ---------- connecting ----------
    // Problem: "" or net, busy, key, gone (no such repo for this key), pass (nobody of a group with this password there).
    public static Task<MtLink> Connect(string repo, string token, string pass) {
        return Task.Factory.StartNew(() => {
            var l = new MtLink(); byte[] b;
            l.Problem = Fetch(repo, token, "", "application/vnd.github+json", out b); if (l.Problem != "") return l;
            string g, k; Derive(pass, out g, out k);
            l.Problem = Fetch(repo, token, "contents/data/" + g, "application/vnd.github+json", out b);
            if (l.Problem == "gone") l.Problem = "pass";
            if (l.Problem == "") { l.Gid = g; l.Key = k; }
            return l;
        }, TaskCreationOptions.LongRunning);
    }

    // The same as groupOf() of the page: folder name from a hash of the password, key from PBKDF2-SHA256 (one block).
    // Written out, because Rfc2898DeriveBytes has SHA256 only from .NET 4.7.2 on.
    public static void Derive(string pass, out string gid, out string key) {
        using (var sha = SHA256.Create()) {
            var h = sha.ComputeHash(Encoding.UTF8.GetBytes("mishu-group:" + pass)); var s = new StringBuilder();
            for (int i = 0; i < 8; i++) s.Append(h[i].ToString("x2")); gid = s.ToString();
        }
        using (var mac = new HMACSHA256(Encoding.UTF8.GetBytes(pass))) {
            var salt = Encoding.UTF8.GetBytes("mishu-v1:" + gid); var first = new byte[salt.Length + 4];
            Array.Copy(salt, first, salt.Length); first[first.Length - 1] = 1;
            var u = mac.ComputeHash(first); var t = (byte[])u.Clone();
            for (int i = 1; i < 150000; i++) { u = mac.ComputeHash(u); for (int j = 0; j < 32; j++) t[j] ^= u[j]; }
            key = Convert.ToBase64String(t);
        }
    }

    // ---------- AES-GCM, opening only (Windows PowerShell 5.1 has no class for it) ----------
    static string Unseal(string text, byte[] key) {
        var o = (Dictionary<string, object>)Json.Parse(text);
        return Encoding.UTF8.GetString(Open(key, Convert.FromBase64String(Text(o, "iv")), Convert.FromBase64String(Text(o, "ct"))));
    }
    // data: the sealed text with its 16 byte tag at the end. Throws when the key is wrong or a single bit has changed.
    public static byte[] Open(byte[] key, byte[] iv, byte[] data) {
        int n = data.Length - 16; if (n < 0 || iv.Length != 12) throw new CryptographicException();
        using (var aes = SymmetricAlgorithm.Create("AES")) {   // by name: the class itself is in an assembly Add-Type does not load
            aes.KeySize = key.Length * 8; aes.Key = key; aes.Mode = CipherMode.ECB; aes.Padding = PaddingMode.None;
            using (var enc = aes.CreateEncryptor()) {
                // Block 0: the hash key, 1: hides the tag, 2...: the key stream.
                int blocks = (n + 15) / 16; var pad = new byte[16 * (blocks + 2)];
                for (int i = 1; i < blocks + 2; i++) {
                    Array.Copy(iv, 0, pad, 16 * i, 12);
                    pad[16 * i + 12] = (byte)(i >> 24); pad[16 * i + 13] = (byte)(i >> 16); pad[16 * i + 14] = (byte)(i >> 8); pad[16 * i + 15] = (byte)i;
                }
                pad = enc.TransformFinalBlock(pad, 0, pad.Length);
                ulong h1 = Big(pad, 0, 16), h2 = Big(pad, 8, 16), y1 = 0, y2 = 0;
                for (int i = 0; i < n; i += 16) { y1 ^= Big(data, i, n); y2 ^= Big(data, i + 8, n); Times(ref y1, ref y2, h1, h2); }
                y2 ^= (ulong)n * 8; Times(ref y1, ref y2, h1, h2);
                y1 ^= Big(pad, 16, 32); y2 ^= Big(pad, 24, 32);
                if (((y1 ^ Big(data, n, n + 16)) | (y2 ^ Big(data, n + 8, n + 16))) != 0) throw new CryptographicException();
                var plain = new byte[n]; for (int i = 0; i < n; i++) plain[i] = (byte)(data[i] ^ pad[32 + i]);
                return plain;
            }
        }
    }
    // Eight bytes, the first one highest; what lies at or behind end counts as 0.
    static ulong Big(byte[] b, int at, int end) { ulong v = 0; for (int i = 0; i < 8; i++) v = v << 8 | (at + i < end ? b[at + i] : (byte)0); return v; }
    static void Times(ref ulong x1, ref ulong x2, ulong h1, ulong h2) {
        ulong z1 = 0, z2 = 0;
        for (int i = 0; i < 128; i++) {
            if (((i < 64 ? x1 >> (63 - i) : x2 >> (127 - i)) & 1) != 0) { z1 ^= h1; z2 ^= h2; }
            bool low = (h2 & 1) != 0; h2 = h2 >> 1 | h1 << 63; h1 >>= 1; if (low) h1 ^= 0xE100000000000000UL;
        }
        x1 = z1; x2 = z2;
    }

    // ---------- what a record says ----------
    static bool IsDay(string s, out DateTime d) { return DateTime.TryParseExact(s, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out d); }
    static string Text(Dictionary<string, object> o, string k) { object v; return o.TryGetValue(k, out v) ? v as string ?? "" : ""; }
    static double Number(Dictionary<string, object> o, string k) { object v; return o.TryGetValue(k, out v) && v is double ? (double)v : 0; }
    static bool Yes(Dictionary<string, object> o, string k, bool other) { object v; return o.TryGetValue(k, out v) && v is bool ? (bool)v : other; }
    static List<object> Items(Dictionary<string, object> o, string k) { object v; return o.TryGetValue(k, out v) ? v as List<object> ?? new List<object>() : new List<object>(); }
    static DateTime ToTime(double ms) { return ms > 0 && ms < 4e12 ? epoch.AddMilliseconds(ms).ToLocalTime() : DateTime.MinValue; }

    static MachineRec ToRecord(Dictionary<string, object> o, DateTime day, string file) {
        var r = new MachineRec { Name = Text(o, "name"), Day = day, Updated = ToTime(Number(o, "updatedAt")) }; if (r.Name == "") r.Name = file;
        object by; var ids = o.TryGetValue("by", out by) ? by as Dictionary<string, object> : null;
        r.By = ids == null ? new string[0] : new List<string>(ids.Keys).ToArray();
        var files = new List<TpfRec>();
        foreach (var x in Items(o, "files")) {
            var f = x as Dictionary<string, object>; if (f == null || Text(f, "error") != "") continue;
            var t = new TpfRec { Name = Text(f, "name"), Time = ToTime(Number(f, "mtime")), Rec = r }; if (t.Time == DateTime.MinValue) t.Time = r.Updated;
            // Some pictures again, or a file somebody took out of the count (cancelled): no proof that an order is done.
            t.Odd = Text(f, "kind") == "bu" || Yes(f, "manual", false) && !Yes(f, "on", true);
            foreach (var tag in Items(f, "tags")) if (Array.IndexOf(OddTags, tag as string) >= 0) t.Odd = true;
            var bs = new List<Batch>();
            foreach (var y in Items(f, "batches")) {
                var b = y as Dictionary<string, object>; if (b == null || Text(b, "folder") == "") continue;
                var n = new Batch { Folder = Text(b, "folder"), Count = (int)Number(b, "count"), File = t }; string p = Text(b, "pics");
                if (p != "" && p.Length == 7 * n.Count) { n.Pics = new string[n.Count]; for (int i = 0; i < n.Count; i++) n.Pics[i] = p.Substring(7 * i, 7); }
                bs.Add(n);
            }
            t.Batches = bs.ToArray(); files.Add(t);
        }
        r.Files = files.ToArray(); return r;
    }
    static readonly string[] OddTags = { "补图", "故障", "重打", "换纸" };

    // picId() of the page: the picture's name without .psd and the like, as 7 letters.
    public static string PicId(string name) {
        string s = Stem(name).ToLowerInvariant(); uint a = 0xdeadbeef, b = 0x41c6ce57;
        unchecked {
            foreach (char c in s) { a = (a ^ c) * 2654435761; b = (b ^ c) * 1597334677; }
            a = (a ^ a >> 16) * 2246822507; a ^= (b ^ b >> 13) * 3266489909;
            b = (b ^ b >> 16) * 2246822507; b ^= (a ^ a >> 13) * 3266489909;
        }
        ulong v = 4294967296UL * (b & 2097151) + a; var r = new char[7];
        for (int i = 6; i >= 0; i--) { r[i] = "0123456789abcdefghijklmnopqrstuvwxyz"[(int)(v % 36)]; v /= 36; }
        return new string(r);
    }
    static readonly string[] Kinds = { ".psd", ".png", ".jpg", ".jpeg", ".tif", ".tiff" };
    static string Leaf(string p) { int i = p.LastIndexOfAny(new[] { '\\', '/' }); return i < 0 ? p : p.Substring(i + 1); }
    static string Parent(string p) { int i = p.LastIndexOfAny(new[] { '\\', '/' }); return i < 0 ? "" : p.Substring(0, i); }
    static string Stem(string n) { int i = n.LastIndexOf('.'); return i > 0 && Array.IndexOf(Kinds, n.Substring(i).ToLowerInvariant()) >= 0 ? n.Substring(0, i) : n; }
    // D2612150000001234: D, the day, ten more digits (see Laid.ps1). An item number (货号) is on many orders and is not one.
    static readonly System.Text.RegularExpressions.Regex orderNumber = new System.Text.RegularExpressions.Regex("(?<![A-Za-z0-9])[Dd][0-9]{2}(0[1-9]|1[0-2])(0[1-9]|[12][0-9]|3[01])[0-9]{6,14}(?![0-9])");
    public static bool HasOrderNumber(string s) { return orderNumber.IsMatch(s); }
    // GOFO-8，八组多件-2件-123456【某某仓库】: the six digits are made anew for every pack, so the same name is the same pack.
    public static bool IsPack(string folder) {
        int e = folder.IndexOf('【'); string s = (e < 0 ? folder : folder.Substring(0, e)).TrimEnd(); int d = 0;
        while (d < s.Length && s[s.Length - 1 - d] >= '0' && s[s.Length - 1 - d] <= '9') d++;
        return d >= 6 && d < s.Length && s[s.Length - 1 - d] == '-';
    }

    // GOFO-8，八组多件-2件: without the number of the pack and the warehouse.
    public static string PlanName(string folder) {
        int e = folder.IndexOf('【'); string s = (e < 0 ? folder : folder.Substring(0, e)).TrimEnd();
        return IsPack(folder) ? s.TrimEnd('0', '1', '2', '3', '4', '5', '6', '7', '8', '9').TrimEnd('-') : s;
    }
    // Pictures that are printed again on purpose lie in folders that say so, themselves or one or two levels up.
    static bool ForReprint(string folder) {
        for (int i = 0; i < 3 && folder != ""; i++, folder = Parent(folder)) foreach (var t in OddTags) if (Leaf(folder).Contains(t)) return true;
        return false;
    }

    // ---------- comparing ----------
    // Files of this PC (same name, saved at the same moment) are left to Laid.ps1. It knows more about them.
    static List<MachineRec> Records(string[] names, DateTime[] times) {
        var own = new Dictionary<string, List<DateTime>>(StringComparer.OrdinalIgnoreCase);
        for (int i = 0; i < names.Length; i++) {
            if (i > 0 && names[i] == names[i - 1]) continue;   // one entry per picture
            List<DateTime> l; string n = Leaf(names[i]); if (!own.TryGetValue(n, out l)) own[n] = l = new List<DateTime>(); l.Add(times[i]);
        }
        var all = new List<MachineRec>();
        lock (gate) foreach (var d in days.Values) all.AddRange(d.Machines);
        foreach (var r in all) foreach (var f in r.Files) {
            List<DateTime> l; f.Mine = own.TryGetValue(f.Name, out l) && l.Exists(t => Math.Abs((t - f.Time).TotalSeconds) < 2);
        }
        return all;
    }

    // folders in list order, psd: all PSD paths of all folders, newest: when the last PSD of each folder was written.
    // tpf, tpfTimes: the layout files of this PC.
    public static MtOther[] Compare(string[] folders, string[] psd, DateTime[] newest, string[] tpf, DateTime[] tpfTimes) {
        var byPic = new Dictionary<string, List<Batch>>(StringComparer.Ordinal); var byFolder = new Dictionary<string, List<Batch>>(StringComparer.OrdinalIgnoreCase);
        foreach (var r in Records(tpf, tpfTimes)) foreach (var f in r.Files) {
            if (f.Mine) continue;
            foreach (var b in f.Batches) {
                List<Batch> l;
                if (b.Pics == null) { if (!byFolder.TryGetValue(b.Folder, out l)) byFolder[b.Folder] = l = new List<Batch>(); l.Add(b); }
                else foreach (var p in b.Pics) { if (!byPic.TryGetValue(p, out l)) byPic[p] = l = new List<Batch>(1); l.Add(b); }
            }
        }
        var own = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);
        foreach (var f in folders) own[f] = new List<string>();
        foreach (var p in psd) { List<string> l; if (own.TryGetValue(Parent(p), out l)) l.Add(Leaf(p)); }

        var marks = new MtOther[folders.Length];
        for (int i = 0; i < folders.Length; i++) {
            var pics = own[folders[i]]; string leaf = Leaf(folders[i]); bool pack = IsPack(leaf);
            var m = marks[i] = new MtOther { Folder = folders[i], Total = pics.Count, Reprint = ForReprint(folders[i]) }; if (m.Total == 0) continue;
            int good = 0, odd = 0; var count = new Dictionary<TpfRec, int>(); DateTime oldest = DateTime.MaxValue;
            foreach (var p in pics) {
                List<Batch> hits; Batch best = null; if (!byPic.TryGetValue(PicId(p), out hits)) continue;
                bool order = HasOrderNumber(p);
                foreach (var h in hits) {
                    // 1.psd is in many folders: without an order number in its name it only counts from the same pack.
                    if (!order && !(pack && Same(h.Folder, leaf))) continue;
                    if (best == null || Worth(h, leaf) > Worth(best, leaf) || Worth(h, leaf) == Worth(best, leaf) && h.File.Time > best.File.Time) best = h;
                }
                if (best == null) continue;
                if (best.File.Odd) odd++; else good++;
                if (best.File.Time < oldest) oldest = best.File.Time;
                if (!Same(best.Folder, leaf)) { if (Same(PlanName(best.Folder), PlanName(leaf))) m.OtherPack = true; else m.OtherPlan = true; }
                int c; count.TryGetValue(best.File, out c); count[best.File] = c + 1;
            }
            List<Batch> old; Batch by = null;
            if (good < m.Total && pack && byFolder.TryGetValue(leaf, out old)) {
                foreach (var b in old) if (by == null || Rank(b, m.Total) > Rank(by, m.Total) || Rank(b, m.Total) == Rank(by, m.Total) && b.File.Time > by.File.Time) by = b;
                if (Rank(by, m.Total) == 2 || by.Count > good + odd && !(by.File.Odd && good > 0)) {
                    m.Exact = false; m.OtherPack = m.OtherPlan = false; count.Clear(); count[by.File] = by.Count; oldest = by.File.Time;
                    if (by.File.Odd) { good = 0; odd = Math.Min(by.Count, m.Total); } else { good = Math.Min(by.Count, m.Total); odd = 0; }
                }
            }
            if (good + odd == 0) continue;
            m.Kind = good == m.Total ? "full" : "part"; m.Hits = good + odd; m.Good = good; m.Odd = good == 0;
            var files = new List<TpfRec>(count.Keys);
            files.Sort((a, b) => a.Odd != b.Odd ? a.Odd.CompareTo(b.Odd) : count[a] != count[b] ? count[b].CompareTo(count[a]) : b.Time.CompareTo(a.Time));
            var names = new List<string>(); var who = new List<string>();
            foreach (var f in files) { if (!names.Contains(f.Name)) names.Add(f.Name); if (!who.Contains(f.Rec.Name)) who.Add(f.Rec.Name); }
            m.Files = names.ToArray(); m.Machines = who.ToArray(); m.Time = files[0].Time; m.Newer = newest[i] > oldest.AddSeconds(3);
        }
        return marks;
    }
    static bool Same(string a, string b) { return string.Equals(a, b, StringComparison.OrdinalIgnoreCase); }
    // An ordinary file before one for 补图 and the like, then this very pack before another one.
    static int Worth(Batch b, string leaf) { return (b.File.Odd ? 0 : 4) + (Same(b.Folder, leaf) ? 2 : Same(PlanName(b.Folder), PlanName(leaf)) ? 1 : 0); }
    // 2 the whole pack, 1 a part of it, 0 only again (补图, 故障...)
    static int Rank(Batch b, int total) { return b.File.Odd ? 0 : b.Count >= total ? 2 : 1; }

    // The machines of the last days, each with its newest record.
    public static MtMachine[] Machines(string[] tpf, DateTime[] tpfTimes, DateTime now) {
        var last = new Dictionary<string, MachineRec>();
        foreach (var r in Records(tpf, tpfTimes)) { MachineRec o; if (!last.TryGetValue(r.Name, out o) || r.Day > o.Day) last[r.Name] = r; }
        var list = new List<MtMachine>();
        foreach (var r in last.Values) {
            var m = new MtMachine { Name = r.Name, Day = r.Day, Updated = r.Updated, Files = r.Files.Length, Auto = r.By.Length > 0 }; int mine = 0;
            foreach (var f in r.Files) if (f.Mine) mine++;
            m.Mine = mine > 0 && mine * 2 >= r.Files.Length;
            lock (gate) foreach (var id in r.By) { DateTime t; if (peers.TryGetValue(id, out t) && Math.Abs((now - t).TotalMinutes) < 15) m.Open = true; }
            list.Add(m);
        }
        list.Sort((a, b) => a.Day != b.Day ? b.Day.CompareTo(a.Day) : string.CompareOrdinal(a.Name, b.Name));
        return list.ToArray();
    }

    // ---------- JSON, as much as is needed here (objects, lists, text, numbers) ----------
    class Json {
        string s; int i;
        public static object Parse(string t) { var j = new Json { s = t }; var v = j.Value(0); j.Space(); if (j.i < t.Length) throw new FormatException(); return v; }
        void Space() { while (i < s.Length && (s[i] == ' ' || s[i] == '\t' || s[i] == '\r' || s[i] == '\n')) i++; }
        bool Is(char c) { Space(); if (i < s.Length && s[i] == c) { i++; return true; } return false; }
        void Need(char c) { if (!Is(c)) throw new FormatException(); }
        bool Word(string w) { if (string.CompareOrdinal(s, i, w, 0, w.Length) != 0) return false; i += w.Length; return true; }
        object Value(int deep) {
            if (deep > 50) throw new FormatException();
            if (Is('{')) {
                var d = new Dictionary<string, object>(); if (Is('}')) return d;
                for (; ; ) { Need('"'); var k = Str(); Need(':'); d[k] = Value(deep + 1); if (Is('}')) return d; Need(','); }
            }
            if (Is('[')) { var l = new List<object>(); if (Is(']')) return l; for (; ; ) { l.Add(Value(deep + 1)); if (Is(']')) return l; Need(','); } }
            if (Is('"')) return Str();
            if (Word("true")) return true; if (Word("false")) return false; if (Word("null")) return null;
            int from = i; while (i < s.Length && "+-0123456789.eE".IndexOf(s[i]) >= 0) i++;
            return double.Parse(s.Substring(from, i - from), CultureInfo.InvariantCulture);
        }
        string Str() {
            var b = new StringBuilder();
            for (; ; ) {
                char c = s[i++];
                if (c == '"') return b.ToString();
                if (c != '\\') { b.Append(c); continue; }
                c = s[i++];
                if (c == 'u') { b.Append((char)int.Parse(s.Substring(i, 4), NumberStyles.HexNumber, CultureInfo.InvariantCulture)); i += 4; }
                else b.Append(c == 'n' ? '\n' : c == 't' ? '\t' : c == 'r' ? '\r' : c == 'b' ? '\b' : c == 'f' ? '\f' : c);
            }
        }
    }
}
'@
}

# ---------- the connection of this PC ----------
# Kept with Windows' own protection for this user (DPAPI): another user or another PC cannot open the file. The group
# password itself is not kept, only the key made from it.
function Protect-Text([string]$text) { return ConvertFrom-SecureString (ConvertTo-SecureString $text -AsPlainText -Force) }
function Unprotect-Text([string]$text) { return (New-Object System.Management.Automation.PSCredential 'x', (ConvertTo-SecureString $text)).GetNetworkCredential().Password }

function Read-Share {
    $script:Share = $null; $script:ShareLost = $false
    $f = Join-Path $script:DataDir $script:ShareFile
    if (-not (Test-Path -LiteralPath $f)) { return }
    try {
        $j = ConvertFrom-Json (Unprotect-Text ([System.IO.File]::ReadAllText($f).Trim()))
        if ($j.Repo -and $j.Token -and $j.Gid -and $j.Key) { $script:Share = @{ Repo = [string]$j.Repo; Token = [string]$j.Token; Gid = [string]$j.Gid; Key = [string]$j.Key } }
    } catch { }
    if ($null -eq $script:Share) { $script:ShareLost = $true }
}
function Reset-Others { [MtShare]::Forget(); $script:OtherLook = $null; $script:OtherState = ''; $script:OtherOk = $null; $script:OtherTried = [DateTime]::MinValue }
function Set-Share([string]$repo, [string]$token, $link) {
    $new = @{ Repo = $repo; Token = $token; Gid = $link.Gid; Key = $link.Key }
    Write-DataFile $script:ShareFile (Protect-Text (ConvertTo-Json $new -Compress))
    Reset-Others; $script:Share = $new; $script:ShareLost = $false
}
function Clear-Share {
    Remove-Item -LiteralPath (Join-Path $script:DataDir $script:ShareFile) -Force -ErrorAction SilentlyContinue
    Reset-Others; $script:Share = $null; $script:ShareLost = $false
}

# Repo and access key out of the page's invite link (...#join=...), also with other text around it. $null: not one.
function ConvertFrom-InviteLink([string]$text) {
    if ($text -notmatch '#join=([A-Za-z0-9+/=%]+)') { return $null }
    try {
        $b = [Uri]::UnescapeDataString($Matches[1]).TrimEnd('='); $b += '=' * ((4 - $b.Length % 4) % 4)
        $j = ConvertFrom-Json ([System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b)))
        if ([string]$j.r -match '^[\w.-]+/[\w.-]+$' -and [string]$j.t -match '^[\w-]+$') { return @{ Repo = [string]$j.r; Token = [string]$j.t } }
    } catch { }
    return $null
}
function Get-LinkProblem([string]$kind) {
    switch ($kind) {
        'net' { return '连不上 GitHub，看看这台电脑有没有网，再试一次。' }
        'busy' { return 'GitHub 说问得太频繁，过几分钟再试。' }
        'key' { return '链接里的密钥不能用了，多半是过期了。到统计网页复制新的邀请链接。' }
        'gone' { return '链接里的仓库打不开，链接可能没复制全，重新复制一次。' }
        'pass' { return '没找到这个组的记录，组密码多半不对（大小写、空格都要一样）。' }
    }
    return ''
}

# ---------- looking, in the background ----------
function Start-OtherLook {
    if ($null -eq $script:Share -or ($script:OtherLook -and -not $script:OtherLook.Done.IsCompleted)) { return }
    $script:OtherTried = Get-Date
    $script:OtherLook = [MtShare]::Start($script:Share.Repo, $script:Share.Token, $script:Share.Gid, $script:Share.Key, $script:OtherDays, 60000)
}
# Takes over the result of a finished look. Returns whether there is something new to show.
function Receive-OtherLook {
    if ($null -eq $script:OtherLook -or -not $script:OtherLook.Done.IsCompleted) { return $false }
    $script:OtherState = $(if ($script:OtherLook.Trouble) { $script:OtherLook.Trouble } else { 'ok' })
    if ($script:OtherState -eq 'ok') { $script:OtherOk = Get-Date }
    $script:OtherLook = $null
    return ([MtShare]::Version -ne $script:OtherShown)
}
# New records: the marks in the list, and the ticks nobody has touched (a copy may need one now, see Join-OtherState).
function Update-OtherMarks {
    if (-not $script:LaidShown -or $null -eq $script:LaidScan) { return }
    Show-LaidMarks $false
    if (Update-AutoTicks) { if ($txtName.Text -eq $script:LastSuggested) { Update-SuggestedName }; Update-Summary }
}
# Every second from the window, not during a batch.
function Invoke-OtherTick {
    if ($script:OtherFresh) { $script:OtherFresh = $false; Update-OtherMarks }
    if ($null -eq $script:Share) { return }
    if ($script:OtherLook) {
        if (-not $script:OtherLook.Done.IsCompleted) { return }
        $new = Receive-OtherLook
        if ($new) { Update-OtherMarks }
        Show-OtherLine
        return
    }
    $wait = $(if ($script:OtherState -in 'key', 'gone', 'busy') { 600 } else { $script:OtherEvery })
    if (((Get-Date) - $script:OtherTried).TotalSeconds -ge $wait) { Start-OtherLook; Show-OtherLine }
}
# Before a batch: the newest records, but never longer than a few seconds. Without them the batch goes on with what is known.
function Wait-OtherLook {
    if ($null -eq $script:Share -or $script:OtherState -in 'key', 'gone') { return }
    if ($script:OtherState -eq 'ok' -and $script:OtherOk -and ((Get-Date) - $script:OtherOk).TotalSeconds -lt 15) { return }
    Start-OtherLook
    $end = (Get-Date).AddMilliseconds($script:OtherWait)
    while (-not $script:OtherLook.Done.IsCompleted -and (Get-Date) -lt $end) { Wait-ForLaid }
    if (Receive-OtherLook) { $script:OtherFresh = $true }   # ticks stay as they are now, and follow after the batch
    Show-OtherLine
}
function Show-OtherLine { }   # OthersUi.ps1 writes the line in the window

# ---------- marks ----------
# Folder path -> what the other machines have of it. $scan: the look at the layout files of this PC, see Laid.ps1.
function Get-OtherMarks($folders, $scan) {
    $map = @{}; $script:OtherShown = [MtShare]::Version
    if ($null -eq $script:Share) { return $map }
    $folders = @($folders); $newest = @{}; foreach ($m in $scan.Marks) { $newest[$m.Folder] = $m.Newest }
    $psd = New-Object System.Collections.Generic.List[string]; foreach ($f in $folders) { foreach ($p in $f.PsdFiles) { $psd.Add($p) } }
    $times = [DateTime[]]@($folders | ForEach-Object { if ($newest.ContainsKey($_.Path)) { $newest[$_.Path] } else { [DateTime]::MinValue } })
    # Whatever is wrong with a record, the marks of this PC must still be shown.
    try { foreach ($o in [MtShare]::Compare([string[]]@($folders | ForEach-Object { $_.Path }), $psd.ToArray(), $times, $scan.PicFiles, $scan.PicTimes)) { $map[$o.Folder] = $o } } catch { }
    return $map
}

function Get-MomentText([DateTime]$t, [DateTime]$now) {
    if ($t -eq [DateTime]::MinValue) { return '' }
    return $(if ($t.Date -eq $now.Date) { $t.ToString('H:mm') } else { "$($t.Month).$($t.Day) $($t.ToString('H:mm'))" })
}
function Get-OtherText($o, [DateTime]$now) {
    # Machine and「排过」first: with large letters on a small screen the column shows only the beginning.
    $who = @($o.Machines | Select-Object -First 3) -join '、'; $at = Get-MomentText $o.Time $now; if ($at) { $at = "（$at）" }; $tpf = Get-TpfText $o.Files
    if ($o.Odd) { return "${who}只在「$tpf」里有 $($o.Hits)/$($o.Total) 张$at" }
    if ($o.Kind -eq 'part') { return "${who}只排过 $($o.Good)/$($o.Total) 张$at$(if ($o.Hits -gt $o.Good) { "，还有 $($o.Hits - $o.Good) 张只在补图、重打这类文件里" })：$tpf" }
    if ($o.Reprint) { return "${who}排过这些图$at，这边像是补图，要补就照排：$tpf" }
    if ($o.OtherPlan) { return "${who}排过这些图$at，不过是在别的单里：$tpf" }
    return "${who}排过$at$(if (-not $o.Exact) { '，按张数对的' })$(if ($o.Newer) { '，这边的图比它新' } elseif ($o.OtherPack) { '，那边是另一次打的包' })：$tpf"
}

# Both together, for one folder. $state: from Get-LaidState (this PC). The pictures decide, not the number of the pack:
# two PCs that download the same plan get two packs. Kinds added here:
#   other     every picture of this very pack is laid out on another machine, and none here was written later
#   othernew  the same plan and every picture, but from another pack or written later here: nearly always just downloaded
#             twice, now and then corrected. Nothing in the records tells which, so a person is asked.
# Both stay ticked. Pictures laid out under another plan's name, or a folder for 补图 here: maybe, laid out as always
# after a look. A second wave has other order numbers, so it is never found here at all.
function Join-OtherState($state, $o, [DateTime]$now) {
    if ($null -eq $o -or $o.Kind -eq 'none' -or $state.Kind -in 'done', 'sent', 'twin') { return $state }
    $text = Get-OtherText $o $now; if ($state.Text) { $text += "；这台$($state.Text)" }
    $kind = $state.Kind
    if ($o.Kind -ne 'full') { if ($kind -eq 'none') { $kind = 'part' } }
    elseif ($kind -eq 'changed' -and ($o.Newer -or $o.OtherPlan -or $o.Reprint)) { }
    elseif ($o.OtherPlan -or $o.Reprint) { $kind = 'maybe' }
    else { $kind = $(if ($o.Newer -or $o.OtherPack) { 'othernew' } else { 'other' }) }
    return @{ Kind = $kind; Text = $text }
}

# The same for all folders of the list: path -> Kind, Text, Twin. $marks, $local: path -> MtMark and state of this PC.
# Of several copies of one order Laid.ps1 lets the first stand for all. Once another machine has laid it out that may be
# the old one, so then the newest copy stands for all: it alone is ticked, and asked about.
$script:OtherCopies = @{}   # the copies it stands for; ticked by hand they are asked about too
function Join-OtherStates($folders, $marks, $others, $local, [DateTime]$now) {
    $out = @{}; $script:OtherCopies = @{}; $sets = @{}; $laid = @{}; $none = @{ Kind = 'none'; Text = '' }
    foreach ($f in $folders) {
        $p = $f.Path; $m = $marks[$p]; if ($null -eq $m) { continue }
        $s = Join-OtherState $local[$p] $others[$p] $now; $out[$p] = @{ Kind = $s.Kind; Text = $s.Text; Twin = $m.Twin }
        if ($local[$p].Kind -eq 'twin' -and $m.Kind -eq 'none') { $sets[$m.Twin] = @($sets[$m.Twin] | Where-Object { $_ }) + $p }
        # The copy that was ticked for all of them is laid out here by now.
        if ($local[$p].Kind -in 'done', 'sent' -and $m.TwinCount -gt 0 -and $m.TwinCount -eq $m.Total -and $marks[$m.Twin] -and $marks[$m.Twin].Total -eq $m.Total -and (-not $laid[$m.Twin] -or $m.Newest -gt $marks[$laid[$m.Twin]].Newest)) { $laid[$m.Twin] = $p }
    }
    foreach ($root in @($laid.Keys)) {
        $o = $others[$root]; if ($null -eq $o -or $o.Kind -ne 'full' -or $local[$root].Kind -notin 'none', 'again') { continue }
        $best = $laid[$root]; $old = @(@($root) + @($sets[$root] | Where-Object { $_ }) | Where-Object { $marks[$_].Newest -le $marks[$best].Newest })
        foreach ($p in $old) { $out[$p] = @{ Kind = 'twin'; Text = "和「$(Split-Path -Leaf $best)」一样，这台已经排了那份"; Twin = $best }; $script:OtherCopies[$p] = $true }
        if ($old -notcontains $root) { continue }   # the first one is newer: it stands for the rest, below
        $rest = @($sets[$root] | Where-Object { $_ -and $old -notcontains $_ } | Sort-Object { $marks[$_].Newest } -Descending); $sets.Remove($root)
        foreach ($p in $rest) {
            if ($p -eq $rest[0]) { $out[$p] = @{ Kind = 'othernew'; Text = "这台排过旧的一份「$(Split-Path -Leaf $best)」，这边的图比它新"; Twin = '' } }
            else { $out[$p].Twin = $rest[0]; $script:OtherCopies[$p] = $true }
        }
    }
    foreach ($root in @($sets.Keys)) {
        $o = $others[$root]; if ($null -eq $o -or $o.Kind -ne 'full' -or $local[$root].Kind -ne 'none') { continue }
        # What a copy is by itself. An old record only knows the pack of the first one: then this one is another pack.
        $alone = { param($p) $x = $others[$p]; if ($x -and $x.Kind -eq 'full') { Join-OtherState $none $x $now } else { @{ Kind = 'othernew'; Text = "$(Get-OtherText $o $now)，那边是另一次打的包" } } }
        $same = @($root)
        foreach ($p in $sets[$root]) {
            if ($marks[$p].Total -eq $marks[$root].Total) { $same += $p; continue }
            $s = & $alone $p; $out[$p] = @{ Kind = $s.Kind; Text = "$($s.Text)；$($local[$p].Text)，都勾上会排两遍"; Twin = $root }   # only a part of the first one
        }
        if ($same.Count -lt 2) { continue }
        $best = $root; foreach ($p in $same) { if ($marks[$p].Newest -ge $marks[$best].Newest) { $best = $p } }
        $sure = @($same | Where-Object { $_ -ne $best -and ($marks[$best].Newest - $marks[$_].Newest).TotalSeconds -lt 60 }).Count -eq 0
        $s = $(if ($best -eq $root) { $out[$root] } else { & $alone $best })
        $out[$best] = @{ Kind = $s.Kind; Text = "$($s.Text)；一样的有 $($same.Count) 份，$(if ($sure) { '只勾最新的这份' } else { '分不清哪份新，只勾这份' })"; Twin = '' }
        foreach ($p in $same) {
            if ($p -eq $best) { continue }
            $there = Split-Path -Parent $best
            $t = $(if ($there -ne (Split-Path -Parent $p)) { "「$(Split-Path -Leaf $there)」里也有一份" } else { "重复，和「$(Split-Path -Leaf $best)」一样" })
            $out[$p] = @{ Kind = 'twin'; Text = "$t$(if ($sure) { '，那份更新' })；别的机器排过"; Twin = $best }; $script:OtherCopies[$p] = $true
        }
    }
    return $out
}

# ---------- how far the records can be trusted ----------
function Get-OtherMachines([DateTime]$now) {
    $s = $script:LaidScan; $files = [string[]]@(); $times = [DateTime[]]@()
    if ($s -and $s.Done.IsCompleted) { $files = $s.PicFiles; $times = $s.PicTimes }
    return @([MtShare]::Machines($files, $times, $now))
}
# Why "nothing found on another machine" may be wrong, or ''. '' too when this PC is not connected at all.
function Get-OtherGap([DateTime]$now) {
    if ($script:ShareLost) { return '别的机器的记录要重新连一次才看得到' }
    if ($null -eq $script:Share) { return '' }
    $upTo = $(if ($script:OtherOk) { "，只看到 $(Get-MomentText $script:OtherOk $now) 为止的" } else { '，一条都没看到' })
    switch ($script:OtherState) {
        '' { return '别的机器的记录还没读完' }
        'key' { return "别的机器的记录读不了，密钥过期了$upTo" }
        'gone' { return "别的机器的记录找不到了$upTo" }
        'ok' {
            if ([MtShare]::Bad) { return "别的机器有 $([MtShare]::Bad) 份记录读不出来" }
            if (($now - $script:OtherOk).TotalMinutes -lt 5) { return '' }
        }
    }
    return "没连上别的机器的记录$upTo"
}
# The short line in the window: Text and Color (blue, grey, orange, red).
function Get-OtherLine([DateTime]$now) {
    if ($script:ShareLost) { return @{ Text = '别的机器：要重新连一次'; Color = 'orange' } }
    if ($null -eq $script:Share) { return @{ Text = '看别的机器排过哪些单'; Color = 'blue' } }
    $upTo = $(if ($script:OtherOk) { "，只到 $(Get-MomentText $script:OtherOk $now)" } else { '' })
    switch ($script:OtherState) {
        '' { return @{ Text = '别的机器：正在读…'; Color = 'grey' } }
        'key' { return @{ Text = '别的机器：密钥过期了'; Color = 'red' } }
        'ok' {
            $m = @(Get-OtherMachines $now | Where-Object { -not $_.Mine -and $_.Day -ge $now.Date.AddDays(-1) })
            if ([MtShare]::Bad) { return @{ Text = "别的机器：$([MtShare]::Bad) 份读不出来"; Color = 'orange' } }
            if ($m.Count -eq 0) { return @{ Text = '别的机器：这两天没有记录'; Color = 'orange' } }
            $shut = @($m | Where-Object { -not $_.Open }).Count
            if ([MtShare]::PeersKnown -and $shut) { return @{ Text = "别的机器：$($m.Count) 台，$shut 台网页没开"; Color = 'orange' } }
            return @{ Text = "别的机器：$($m.Count) 台"; Color = 'grey' }
        }
    }
    return @{ Text = "别的机器：没连上$upTo"; Color = 'orange' }
}

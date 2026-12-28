# Which order folders are already in a saved layout file (.tpf), and how sure that is. Dot-source after Scan.ps1.
# Reads only. Every picture record of a .tpf holds the full path the picture had when it was laid out; the picture's
# file name holds the order number, so it is the same piece even when the folder was moved or packed again.
# A wrong "already done" loses an order, a wrong "not done" only prints one twice. So only a folder whose pictures are
# all in a .tpf, unchanged since, loses its tick by itself; everything less certain is shown and asked about.

$script:LaidDays = 30           # layout files older than this are not looked at
$script:LaidTimeout = 20000     # ms for one look; a network folder can be slow
$script:LaidScan = $null        # the running or last look
$script:LaidWanted = $false     # a look has been asked for and not started yet
$script:LaidShown = $true       # the result of the last look is in the list

if (-not ('MtLaid' -as [type])) {
Add-Type -TypeDefinition @'
#pragma warning disable
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

// One order folder: how many of its pictures are in layout files, and in which.
public class MtMark {
    public string Folder;
    public int Total;       // PSD files in the folder
    public int Same;        // laid out from this place and not changed since (or the same file elsewhere, saved before the .tpf)
    public int Changed;     // laid out from this place, the PSD was written again after the .tpf was saved
    public int Again;       // the same order piece, laid out from another folder
    public int AgainNew;    // ... of these, how many were written after that .tpf was saved: packed again since, maybe corrected
    public int Maybe;       // the same names, but names that do not hold an order number
    public string[] Files = new string[0];     // the .tpf files, best first, without folder
    public string[] Missing = new string[0];   // PSD names that are in no .tpf
    public DateTime Newest;                    // when the last PSD of the folder was written
    public string Twin = "";                   // an earlier folder of the list with the same order pieces
    public int TwinCount;                      // how many pieces are the same
    public string Kind = "none";               // none, done, part, changed, again, maybe
}

public class MtLaid {
    public Task Done;
    public string Base = "";
    public static string[] Extra = new string[0];   // folders picked by hand for a day, see SaveTo.ps1; only the files right in them
    public bool Complete;                  // every layout file could be looked at in time
    public int FileCount;
    public string[] Unreadable = new string[0];
    public MtMark[] Marks = new MtMark[0];
    // Every picture of every layout file, for Plans.ps1: where it lay, in which .tpf, when that was saved.
    public string[] PicPaths = new string[0], PicFiles = new string[0]; public DateTime[] PicTimes = new DateTime[0];

    class Tpf { public string Path; public DateTime Time; public long Size; public string[] Pictures; }
    class Hit { public string Path; public Tpf File; }
    static readonly Dictionary<string, Tpf> cache = new Dictionary<string, Tpf>(StringComparer.OrdinalIgnoreCase);
    volatile bool stop;
    readonly object gate = new object();
    readonly List<Tpf> files = new List<Tpf>();
    readonly List<string> bad = new List<string>();

    // folders: in list order. psd: all PSD paths of all folders. can: folders that can be laid out at all.
    public static MtLaid Start(string baseDir, int days, int milliseconds, string[] folders, string[] psd, bool[] can) { return Start(baseDir, days, milliseconds, folders, psd, can, new string[folders.Length]); }
    // was: where each folder lay before the tool sorted it into its group, several places with | between them.
    public static MtLaid Start(string baseDir, int days, int milliseconds, string[] folders, string[] psd, bool[] can, string[] was) {
        var s = new MtLaid(); s.Base = baseDir ?? "";
        s.Done = Task.Factory.StartNew(() => {
            var look = Task.Factory.StartNew(() => s.Collect(DateTime.Now.AddDays(-days)), TaskCreationOptions.LongRunning);
            bool ended = false;
            try { ended = look.Wait(milliseconds); } catch { }
            s.stop = true;
            Tpf[] have;
            lock (s.gate) { have = s.files.ToArray(); s.Unreadable = s.bad.ToArray(); }
            s.FileCount = have.Length;
            s.Complete = ended && s.Base != "" && look.Result && s.Unreadable.Length == 0;
            var paths = new List<string>(); var from = new List<string>(); var times = new List<DateTime>();
            foreach (var t in have) foreach (var p in t.Pictures) { paths.Add(p); from.Add(t.Path); times.Add(t.Time); }
            s.PicPaths = paths.ToArray(); s.PicFiles = from.ToArray(); s.PicTimes = times.ToArray();
            s.Marks = Compare(have, folders, psd, can, was);
        }, TaskCreationOptions.LongRunning);
        return s;
    }

    // False when a folder could not be opened.
    bool Collect(DateTime since) {
        if (Base == "") return true;
        bool ok = !Directory.Exists(Base) || Walk(new DirectoryInfo(Base), 4, since);   // not there: nothing saved yet
        foreach (var e in Extra) { if (stop) return false; if (Directory.Exists(e) && !Walk(new DirectoryInfo(e), 0, since)) ok = false; }
        return ok;
    }

    // Newest folders first, so that running out of time costs the oldest ones.
    bool Walk(DirectoryInfo dir, int depth, DateTime since) {
        bool ok = true;
        var list = new List<FileInfo>(); var subs = new List<DirectoryInfo>();
        try {
            foreach (var f in dir.EnumerateFiles()) if (f.Extension.Equals(".tpf", StringComparison.OrdinalIgnoreCase) && f.LastWriteTime >= since) list.Add(f);
            if (depth > 0) subs.AddRange(dir.EnumerateDirectories());   // folders in OneDrive count as links, so links are followed too
        } catch { ok = false; }
        foreach (var f in list) { if (stop) return false; Open(f); }
        subs.Sort((a, b) => b.LastWriteTime.CompareTo(a.LastWriteTime));
        foreach (var d in subs) { if (stop) return false; if (!Walk(d, depth - 1, since)) ok = false; }
        return ok;
    }

    void Open(FileInfo f) {
        Tpf t = null;
        lock (cache) if (cache.TryGetValue(f.FullName, out t) && (t.Time != f.LastWriteTime || t.Size != f.Length)) t = null;
        if (t == null) {
            try {
                t = new Tpf { Path = f.FullName, Time = f.LastWriteTime, Size = f.Length };
                t.Pictures = ReadPictures(ReadShared(f.FullName));
                if (t.Pictures.Length == 0) t = null;   // empty, half written, or stored in a way we do not know
                else lock (cache) cache[f.FullName] = t;
            } catch { t = null; }
        }
        lock (gate) {
            if (stop) return;
            if (t == null) { if (!bad.Contains(f.FullName)) bad.Add(f.FullName); }
            else if (!files.Exists(x => string.Equals(x.Path, t.Path, StringComparison.OrdinalIgnoreCase))) files.Add(t);   // a picked folder can lie inside the base
        }
    }

    // Mengtai may have the file open.
    static byte[] ReadShared(string path) {
        for (int i = 0; ; i++) {
            try {
                using (var s = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) {
                    if (s.Length > 256L * 1024 * 1024) throw new InvalidDataException();
                    var b = new byte[(int)s.Length]; int n = 0, r;
                    while (n < b.Length && (r = s.Read(b, n, b.Length - n)) > 0) n += r;
                    if (n < b.Length) throw new EndOfStreamException();
                    return b;
                }
            } catch (InvalidDataException) { throw; }
            catch (IOException) { if (i >= 2) throw; Thread.Sleep(200); }
        }
    }

    // Same rule as the report page (print-meter-report): the path is in GBK, after the three numbers 16384, 65545
    // and the length of the path in bytes. Text without these numbers in front (fonts, the file's own name) is not a picture.
    public static string[] ReadPictures(byte[] b) {
        if (b.Length < 4 || b[0] != 'T' || b[1] != 'P' || b[2] != 'F' || b[3] != '3') throw new InvalidDataException();
        var gbk = Encoding.GetEncoding(936);
        var list = new List<string>();
        for (int p = 84; p < b.Length - 3; p++) {
            bool drive = b[p + 1] == 0x3A && b[p + 2] == 0x5C, share = b[p] == 0x5C && b[p + 1] == 0x5C;
            if (!drive && !share) continue;
            if (BitConverter.ToInt32(b, p - 8) != 65545) continue;
            int len = BitConverter.ToInt32(b, p - 4);
            if (len < 4 || len > 2000 || len > b.Length - p) continue;
            list.Add(gbk.GetString(b, p, len).TrimEnd('\0'));
            p += len - 1;
        }
        return list.ToArray();
    }

    // Path helpers of our own: .NET refuses to take apart a path with signs Windows does not allow.
    static string Leaf(string path) { int i = path.LastIndexOfAny(new[] { '\\', '/' }); return i < 0 ? path : path.Substring(i + 1); }
    static string Parent(string path) { int i = path.LastIndexOfAny(new[] { '\\', '/' }); return i < 0 ? "" : path.Substring(0, i); }
    // Name without a picture extension: a piece laid out as PNG is still the same piece.
    static string Stem(string path) {
        var n = Leaf(path); int i = n.LastIndexOf('.');
        return i > 0 && Array.IndexOf(Kinds, n.Substring(i).ToLowerInvariant()) >= 0 ? n.Substring(0, i) : n;
    }
    static readonly string[] Kinds = { ".psd", ".png", ".jpg", ".jpeg", ".tif", ".tiff" };
    static bool SamePath(string a, string b) { return string.Equals(a.Replace('/', '\\'), b.Replace('/', '\\'), StringComparison.OrdinalIgnoreCase); }

    // 1_L_D2612150000001234_69000_... holds an order number: D, the day it was made (261215) and ten more digits. A long
    // number of another kind is an item number (货号). Many orders have the same one, so it says nothing about the piece.
    // The same rule is in Others.ps1 and Plans.ps1.
    static readonly System.Text.RegularExpressions.Regex orderNumber = new System.Text.RegularExpressions.Regex("(?<![A-Za-z0-9])[Dd][0-9]{2}(0[1-9]|1[0-2])(0[1-9]|[12][0-9]|3[01])[0-9]{6,14}(?![0-9])");
    public static bool HasOrderNumber(string name) { return orderNumber.IsMatch(name); }
    static int DigitRun(string s) {
        int best = 0, now = 0;
        foreach (char c in s) { now = c >= '0' && c <= '9' ? now + 1 : 0; if (now > best) best = now; }
        return best;
    }

    static MtMark[] Compare(Tpf[] tpf, string[] folders, string[] psd, bool[] can, string[] was) {
        var index = new Dictionary<string, List<Hit>>(StringComparer.OrdinalIgnoreCase);
        foreach (var t in tpf) foreach (var p in t.Pictures) {
            List<Hit> l; var name = Stem(p);
            if (!index.TryGetValue(name, out l)) index[name] = l = new List<Hit>();
            l.Add(new Hit { Path = p, File = t });
        }
        var own = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);
        foreach (var f in folders) own[f] = new List<string>();
        foreach (var p in psd) { List<string> l; if (own.TryGetValue(Parent(p), out l)) l.Add(p); }

        var first = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);   // order piece -> first folder with it
        var marks = new MtMark[folders.Length];
        for (int i = 0; i < folders.Length; i++) {
            var m = marks[i] = new MtMark { Folder = folders[i] };
            var pics = own[folders[i]]; m.Total = pics.Count;
            var old = (was[i] ?? "").Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries);
            var count = new Dictionary<string, int>(); var missing = new List<string>();
            foreach (var p in pics) {
                DateTime time = DateTime.MaxValue;
                try { time = File.GetLastWriteTime(p); } catch { }
                if (time > m.Newest) m.Newest = time;
                List<Hit> hits; int best = 0; Hit by = null;
                if (index.TryGetValue(Stem(p), out hits)) foreach (var h in hits) {
                    int g = Grade(p, time, h, old);
                    if (g > best || (g == best && by != null && h.File.Time > by.File.Time)) { best = g; by = h; }
                }
                if (best == 4) m.Same++; else if (best == 3) m.Changed++; else if (best == 2) { m.Again++; if (time > by.File.Time.AddSeconds(3)) m.AgainNew++; } else if (best == 1) m.Maybe++;
                else missing.Add(Leaf(p));
                if (by != null) { var n = Leaf(by.File.Path); int c; count.TryGetValue(n, out c); count[n] = c + 1; }
            }
            m.Missing = missing.ToArray();
            var names = new List<string>(count.Keys);
            names.Sort((a, b) => count[a] != count[b] ? count[b].CompareTo(count[a]) : string.CompareOrdinal(a, b));
            m.Files = names.ToArray();
            int all = m.Same + m.Changed + m.Again + m.Maybe;
            m.Kind = m.Total == 0 || all == 0 ? "none" : all < m.Total ? "part" : m.Changed > 0 ? "changed" : m.Maybe > 0 ? "maybe" : m.Again > 0 ? "again" : "done";
            if (can[i]) FindTwin(m, pics, first);
        }
        return marks;
    }

    // 4 the same picture, 3 the same place but written again later, 2 the same order piece elsewhere, 1 only the names fit.
    static int Grade(string psd, DateTime time, Hit h, string[] old) {
        bool before = time <= h.File.Time.AddSeconds(3);
        if (SamePath(psd, h.Path)) return before ? 4 : 3;
        foreach (var o in old) if (SamePath(o + "\\" + Leaf(psd), h.Path)) return before ? 4 : 3;
        string folder = Leaf(Parent(psd));
        bool sameFolder = string.Equals(folder, Leaf(Parent(h.Path)), StringComparison.OrdinalIgnoreCase);
        if (!string.Equals(Leaf(psd), Leaf(h.Path), StringComparison.OrdinalIgnoreCase)) before = false;   // was not this PSD
        // The folder name ends in the plan's own number: 九组多件-123456【...】. Moved, or laid out on another PC.
        if (HasOrderNumber(Leaf(psd))) return sameFolder && before ? 4 : 2;
        if (sameFolder) return DigitRun(folder) >= 6 && before ? 4 : 1;
        return 0;   // 1.psd in some other folder says nothing
    }

    static void FindTwin(MtMark m, List<string> pics, Dictionary<string, string> first) {
        var same = new Dictionary<string, int>();
        foreach (var p in pics) {
            string f; if (!HasOrderNumber(Leaf(p)) || !first.TryGetValue(Leaf(p), out f)) continue;
            int c; same.TryGetValue(f, out c); same[f] = c + 1;
        }
        foreach (var k in same) if (k.Value > m.TwinCount) { m.TwinCount = k.Value; m.Twin = k.Key; }
        if (m.TwinCount > 0 && m.TwinCount == m.Total) return;   // a full copy; the first folder stands for it
        foreach (var p in pics) if (!first.ContainsKey(Leaf(p))) first[Leaf(p)] = m.Folder;
    }
}
'@
}

# "12-26 10:32" from the sent log. It has no year: the last time that date was not in the future.
function ConvertFrom-SentTime([string]$text, [DateTime]$now) {
    if ($text -notmatch '^(\d\d)-(\d\d) (\d\d):(\d\d)$') { return $null }
    foreach ($y in $now.Year, ($now.Year - 1)) {
        try { $t = New-Object DateTime $y, ([int]$Matches[1]), ([int]$Matches[2]), ([int]$Matches[3]), ([int]$Matches[4]), 0 } catch { continue }
        if ($t -le $now.AddDays(1)) { return $t }
    }
    return $null
}

function Get-TpfText($files) {
    $files = @($files)
    $t = (@($files | Select-Object -First 2 | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_) }) -join '；')
    if ($files.Count -gt 2) { $t += " 等 $($files.Count) 个" }
    return $t
}

# What is known about one folder. Kind: none, done, sent, twin (these three are not ticked by themselves), part, changed,
# again, maybe (ticked, asked about before a batch). $mark is $null while the layout files have not been looked at.
# $sent: time from the sent log or ''. $complete: every layout file was looked at, so "not found" may be said.
function Get-LaidState($mark, [string]$sent, [bool]$complete, [DateTime]$now) {
    $sentAt = $null; if ($sent) { $sentAt = ConvertFrom-SentTime $sent $now }
    if ($null -eq $mark) {
        if ($sent) { return @{ Kind = 'sent'; Text = "之前已发送（$sent）" } }
        return @{ Kind = 'none'; Text = '' }
    }
    $tpf = Get-TpfText $mark.Files
    $hits = $mark.Same + $mark.Changed + $mark.Again + $mark.Maybe
    if ($mark.Kind -eq 'done') { return @{ Kind = 'done'; Text = "排过：$tpf" } }
    if ($sent) {
        # The log only knows the minute.
        if ($null -ne $sentAt -and $mark.Newest -ge $sentAt.AddMinutes(1)) { return @{ Kind = 'changed'; Text = "发送过（$sent），之后图又改过或加过" } }
        if ($mark.Kind -eq 'part') { return @{ Kind = 'sent'; Text = "发送过（$sent），.tpf 里只有 $hits/$($mark.Total) 张：$tpf" } }
        if ($mark.Kind -in 'again', 'maybe') { return @{ Kind = 'sent'; Text = "发送过（$sent），.tpf 里也有：$tpf" } }
        if ($complete -and $null -ne $sentAt -and $sentAt -gt $now.AddDays(-$script:LaidDays)) { return @{ Kind = 'sent'; Text = "发送过（$sent），没看到之后存的 .tpf" } }
        return @{ Kind = 'sent'; Text = "之前已发送（$sent）" }
    }
    # Packed twice. When the other one has been laid out, this one has nothing newer to offer, unless it was made after that.
    if (($mark.Kind -eq 'none' -or ($mark.Kind -eq 'again' -and $mark.AgainNew -eq 0)) -and $mark.TwinCount -gt 0 -and $mark.TwinCount -eq $mark.Total) {
        # In the folder of a day the other one can lie in another group, which may not be laid out now; then this one is.
        $there = Split-Path -Parent $mark.Twin
        if ($there -ne (Split-Path -Parent $mark.Folder)) { return @{ Kind = 'twin'; Text = "「$(Split-Path -Leaf $there)」里也有一份$(if ($mark.Kind -eq 'again') { "，别的文件夹排过：$tpf" })" } }
        return @{ Kind = 'twin'; Text = "重复，和「$(Split-Path -Leaf $mark.Twin)」一样" }
    }
    switch ($mark.Kind) {
        'part' { return @{ Kind = 'part'; Text = "只排过 $hits/$($mark.Total) 张：$tpf" } }
        'changed' { return @{ Kind = 'changed'; Text = "排过，但 $($mark.Changed) 张后来改过：$tpf" } }
        'again' { return @{ Kind = 'again'; Text = "别的文件夹排过：$tpf" } }
        'maybe' { return @{ Kind = 'maybe'; Text = "可能排过（图片同名）：$tpf" } }
    }
    if ($mark.TwinCount -gt 0) { return @{ Kind = 'part'; Text = "有 $($mark.TwinCount) 张和「$(Split-Path -Leaf $mark.Twin)」一样" } }
    return @{ Kind = 'none'; Text = '' }
}

# Whether a folder is ticked when nobody has touched its tick.
function Test-LaidTick([string]$status, [string]$kind) {
    return ($status -eq 'ok' -or $status -eq 'warn') -and ($kind -notin 'done', 'sent', 'twin')
}

# The ticked folders to ask about before a batch. Again: laid out in full before, No = leave them out.
# Unsure: No = back to the list, because leaving out a folder that was only partly laid out would lose pictures.
function Get-LaidQuestions($folders) {
    $again = @(); $unsure = @()
    $picked = @{}; foreach ($f in $folders) { $picked[$f.Path] = $true }
    foreach ($f in $folders) {
        if ($f.LaidKind -in 'done', 'sent', 'again', 'other', 'othernew') { $again += $f }   # other, othernew: on another machine, see Others.ps1
        elseif ($f.LaidKind -eq 'twin') { if ($picked.ContainsKey($f.LaidTwin) -or ($f.Group -and $f.LaidMark.Kind -eq 'again') -or ($script:OtherCopies -and $script:OtherCopies[$f.Path])) { $again += $f } }   # only one of the two is ticked: fine
        elseif ($f.LaidKind -in 'part', 'changed', 'maybe') { $unsure += $f }
    }
    return @{ Again = $again; Unsure = $unsure }
}
# The name of an order in a question; with several groups in the list also the group, when the name does not say it.
function Get-OrderTitle($f) {
    if ($f.Group -and -not (Get-OrderGroup $f.Name)) { return "$($f.Group.Label) $($f.Name)" }
    return $f.Name
}
function Get-LaidLines($folders) {
    $folders = @($folders)
    $t = @($folders | Select-Object -First 12 | ForEach-Object { "$(Get-OrderTitle $_)`n    $($_.LaidText)" }) -join "`n"
    if ($folders.Count -gt 12) { $t += "`n…共 $($folders.Count) 个" }
    return $t
}
# Why the marks may not be complete, or ''.
function Get-LaidGap($scan) {
    if ($null -eq $scan -or -not $scan.Done.IsCompleted) { return '「当天打印文件」太慢，没等到结果' }
    if ($scan.Complete) { return '' }
    if ($scan.Unreadable.Count -gt 0) { return "这些排版文件读不出来：$(@($scan.Unreadable | Select-Object -First 5 | ForEach-Object { Split-Path -Leaf $_ }) -join '、')$(if ($scan.Unreadable.Count -gt 5) { " 等 $($scan.Unreadable.Count) 个" })" }
    return '「当天打印文件」太慢或打不开，没看完'
}

# ---------- where an order folder lay before it was sorted into its group (written by Sort.ps1) ----------
# A power cut between taking the old file away and naming the new one leaves only name.new.
function Read-WholeDataFile([string]$name) {
    $f = Join-Path $script:DataDir $name
    return [System.IO.File]::ReadAllText($(if (Test-Path -LiteralPath $f) { $f } else { "$f.new" }))
}
function Get-MovedPaths {
    $map = @{}
    try { foreach ($l in (Read-WholeDataFile 'moved.txt') -split '\r?\n') { $p = $l -split "`t"; if ($p.Count -eq 2) { $map[$p[0]] = @($map[$p[0]] | Where-Object { $_ }) + $p[1] } } } catch { }
    return $map
}
# All earlier places of a folder, the last one first.
function Get-FormerPaths($map, [string]$path) {
    $seen = @{ $path = $true }; $out = @(); $next = @($path)
    while ($next.Count) {
        $new = @()
        foreach ($p in $next) { $o = @($map[$p] | Where-Object { $_ }); [array]::Reverse($o); foreach ($q in $o) { if (-not $seen.ContainsKey($q)) { $seen[$q] = $true; $out += $q; $new += $q } } }
        $next = $new
    }
    return $out
}

# ---------- the look itself, in the background ----------
function Request-LaidScan { $script:LaidWanted = $true; $script:LaidShown = $false }

function Start-LaidScan([string]$base) {
    $folders = @($script:Folders)
    $psd = New-Object System.Collections.Generic.List[string]
    foreach ($f in $folders) { foreach ($p in $f.PsdFiles) { $psd.Add($p) } }
    $can = [bool[]]@($folders | ForEach-Object { $_.Status -eq 'ok' -or $_.Status -eq 'warn' })
    $script:LaidWanted = $false; $script:LaidShown = $false
    $map = Get-MovedPaths
    $was = [string[]]@($folders | ForEach-Object { (Get-FormerPaths $map $_.Path) -join '|' })
    $script:LaidScan = [MtLaid]::Start($base, $script:LaidDays, $script:LaidTimeout, [string[]]@($folders | ForEach-Object { $_.Path }), $psd.ToArray(), $can, $was)
}

# Every second from the window: starts a look when the print folder is known, puts the result in the list.
function Invoke-LaidTick {
    if (@($script:Folders).Count -eq 0) { return }
    if ($script:LaidWanted -and $script:FolderState -eq 'settled') { Start-LaidScan $script:PrintFolder }
    if (-not $script:LaidShown -and $script:LaidScan -and $script:LaidScan.Done.IsCompleted -and -not $script:LaidWanted) { $script:LaidShown = $true; Show-LaidMarks $true }
}

# Before a batch: looks once more, a file may have been saved since. Ticks stay as they are.
function Wait-LaidScan {
    try { Wait-OtherLook } catch { }   # the records of the other machines never hold up a batch
    Start-LaidScan $script:PrintFolder
    $end = (Get-Date).AddMilliseconds($script:LaidTimeout + 5000)
    while (-not $script:LaidScan.Done.IsCompleted -and (Get-Date) -lt $end) { Wait-ForLaid }
    $script:LaidShown = $true
    if ($script:LaidScan.Done.IsCompleted) { Show-LaidMarks $false }
}
function Wait-ForLaid { Start-Sleep -Milliseconds 50 }   # Main.ps1 keeps its window alive here

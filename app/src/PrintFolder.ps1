# Which folder on this PC is 当天打印文件, and today's folder inside it. Dot-source after Update.ps1 ($script:DataDir,
# Write-DataFile). Needs Show-FolderChoice (asks the person) and Show-PrintFolder from Main.ps1.
# The folder is looked for once and remembered in %APPDATA%\mengtai_batch\print_folder.txt. Nothing is moved or deleted.

$script:PrintFolder = ''     # the settled folder; empty until it is known
$script:FolderState = ''     # checking (remembered one), searching, found (a person has to choose), settled
$script:FolderGone = ''      # the remembered folder when it is not there any more
$script:FolderAsked = $false # asked once since the tool opened; after that only again before a batch
$script:FolderFound = @()
$script:FolderSearched = $null   # when the last search ended

if (-not ('MtFolders' -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.IO;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
public class MtFolder {
    public string Path; public bool Exact; public bool HasFiles; public int Days; public DateTime Changed;
}
public class MtSearch {
    public Task Done; public bool Complete;
    List<MtFolder> found = new List<MtFolder>();
    volatile bool stop;
    // Best first: with files, the exact name, the one changed last.
    public MtFolder[] Items { get { lock (found) {
        var a = found.ToArray();
        Array.Sort(a, (x, y) => x.HasFiles != y.HasFiles ? (x.HasFiles ? -1 : 1) : x.Exact != y.Exact ? (x.Exact ? -1 : 1) : y.Changed.CompareTo(x.Changed));
        return a;
    } } }

    static readonly string[] Skip = {
        "Windows", "Windows.old", "Program Files", "Program Files (x86)", "ProgramData", "AppData", "Recovery", "PerfLogs",
        "`$Recycle.Bin", "`$WinREAgent", "`$SysReset", "System Volume Information", "MSOCache", "node_modules", ".git" };
    // offline, recall on open, recall on data access: files that live in a cloud and would have to be fetched
    const int Cloud = 0x1000 | 0x40000 | 0x400000;

    // near: folders looked at first. drives: each gets a thread of its own, so a drive that does not answer holds up nothing.
    public static MtSearch Start(string[] near, string[] links, string[] drives, int[] depths, int milliseconds) {
        var s = new MtSearch();
        var work = new List<Action>();
        foreach (var l in links) { var p = l; work.Add(() => s.Look(new DirectoryInfo(p))); }
        foreach (var n in near) { var p = n; work.Add(() => s.Walk(p, 3)); }
        for (int i = 0; i < drives.Length; i++) { var p = drives[i]; var d = depths[i]; work.Add(() => s.Walk(p, d)); }
        s.Done = Task.Factory.StartNew(() => {
            var all = work.ConvertAll(a => Task.Factory.StartNew(() => { try { a(); } catch { } }, TaskCreationOptions.LongRunning)).ToArray();
            s.Complete = Task.WaitAll(all, milliseconds);
            s.stop = true;
        }, TaskCreationOptions.LongRunning);
        return s;
    }
    public static Task<bool> Exists(string path) { return Task.Factory.StartNew(() => Directory.Exists(path), TaskCreationOptions.LongRunning); }

    // Level by level, so folders near the top are found first.
    void Walk(string root, int depth) {
        var level = new List<DirectoryInfo> { new DirectoryInfo(root) };
        for (int d = 0; d < depth && level.Count > 0; d++) {
            var next = new List<DirectoryInfo>();
            foreach (var dir in level) {
                if (stop) return;
                try {
                    foreach (var c in dir.EnumerateDirectories()) {
                        if (stop) return;
                        if (Look(c)) continue;
                        var a = c.Attributes;
                        if (Array.Exists(Skip, n => string.Equals(n, c.Name, StringComparison.OrdinalIgnoreCase)) || ((int)a & Cloud) != 0) continue;
                        if ((a & (FileAttributes.ReparsePoint | FileAttributes.System)) != 0) continue;
                        next.Add(c);
                    }
                } catch { }   // no right to look inside
            }
            level = next;
        }
    }

    // Adds the folder when its name fits. True = it fits, no need to look inside for another one.
    bool Look(DirectoryInfo c) {
        var name = c.Name.Replace(" ", "");
        bool exact = name == "当天打印文件";
        if (!exact && !name.Contains("当天打印") && !name.Contains("打印文件")) return false;
        if (!c.Exists) return false;
        var f = new MtFolder { Path = c.FullName.TrimEnd(Path.DirectorySeparatorChar), Exact = exact, Changed = c.LastWriteTime };
        try { foreach (var x in c.EnumerateDirectories()) if (Regex.IsMatch(x.Name, @"^\D{0,2}(20\d\d\D?)?\d{1,2}\s*[.\-_月]\s*\d{1,2}|^(20\d\d)?\d{4}`$")) f.Days++; } catch { }
        if (!exact && !name.Contains("当天打印") && f.Days == 0) return false;
        int left = 500; f.HasFiles = AnyFile(c, 3, ref left);
        lock (found) if (!found.Exists(x => string.Equals(x.Path, f.Path, StringComparison.OrdinalIgnoreCase))) found.Add(f);
        return true;
    }
    static bool AnyFile(DirectoryInfo d, int depth, ref int left) {
        try {
            if (left-- <= 0) return true;
            foreach (var x in d.EnumerateFiles()) if (!x.Name.Equals("desktop.ini", StringComparison.OrdinalIgnoreCase)) return true;
            if (depth > 0) foreach (var c in d.EnumerateDirectories()) if (AnyFile(c, depth - 1, ref left)) return true;
        } catch { }
        return false;
    }
}
"@
}

# Desktop as Windows knows it, also when it was moved to another drive or into OneDrive.
function Get-DefaultPrintFolder { return Join-Path ([Environment]::GetFolderPath('Desktop')) '当天打印文件' }

function Get-SearchPlaces {
    $near = @('Desktop', 'CommonDesktopDirectory', 'MyDocuments' | ForEach-Object { [Environment]::GetFolderPath($_) }) +
        @($env:USERPROFILE, $env:OneDrive | Where-Object { $_ } | ForEach-Object { (Join-Path $_ 'Desktop'), (Join-Path $_ '桌面'), (Join-Path $_ 'Downloads') })
    $near = @($near | Where-Object { $_ } | Select-Object -Unique)
    # Local and network drives; a USB stick is not a place to remember.
    $d = @([System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -or $_.DriveType -eq 'Network' })
    return @{ Near = $near; Drives = @($d | ForEach-Object { $_.Name }); Depths = @($d | ForEach-Object { if ($_.DriveType -eq 'Fixed') { 6 } else { 3 } }) }
}

# On some PCs the 当天打印文件 on the desktop is a shortcut to another drive or PC.
function Get-DesktopLinks {
    $out = @()
    try {
        $sh = New-Object -ComObject WScript.Shell
        foreach ($desk in 'Desktop', 'CommonDesktopDirectory') {
            $dir = [Environment]::GetFolderPath($desk)
            if (-not $dir) { continue }
            foreach ($f in [System.IO.Directory]::GetFiles($dir, '*打印*.lnk')) { $t = $sh.CreateShortcut($f).TargetPath; if ($t) { $out += $t } }
        }
    } catch { }
    return $out
}

function Start-FolderSearch {
    $p = Get-SearchPlaces
    $script:FolderState = 'searching'
    $script:FolderSearch = [MtSearch]::Start([string[]]@($p.Near), [string[]]@(Get-DesktopLinks), [string[]]@($p.Drives), [int[]]@($p.Depths), 30000)
}
function Start-FolderCheck([string]$path) {
    $script:FolderState = 'checking'; $script:FolderChecked = $path; $script:FolderCheckEnd = (Get-Date).AddSeconds(5)
    $script:FolderCheck = [MtSearch]::Exists($path)
}

# Called when the tool opens: the remembered folder when it is still there, otherwise a search in the background.
function Start-PrintFolder {
    $saved = ''
    try { $saved = [System.IO.File]::ReadAllText((Join-Path $script:DataDir 'print_folder.txt')).Trim() } catch { }
    if ($saved) { Start-FolderCheck $saved } else { Start-FolderSearch }
}

# The folder to use without asking, or '' when a person has to say. An empty folder never wins over one with files.
function Select-PrintFolder($items, [bool]$complete) {
    $items = @($items)
    if (-not $complete -or $items.Count -eq 0) { return '' }
    $used = @($items | Where-Object { $_.HasFiles })
    if ($used.Count -eq 1 -and $used[0].Exact) { return $used[0].Path }
    if ($used.Count -eq 0 -and $items.Count -eq 1 -and $items[0].Exact) { return $items[0].Path }
    return ''
}

function Set-PrintFolder([string]$path) {
    [void][System.IO.Directory]::CreateDirectory($path)   # does nothing when it is there
    $script:PrintFolder = $path; $script:FolderState = 'settled'; $script:FolderGone = ''
    try { Write-DataFile 'print_folder.txt' $path } catch { }   # used now, looked for again next time
    Show-PrintFolder $true
}

function Request-PrintFolder {
    $script:FolderAsked = $true
    # None on this PC: straight to picking or making one.
    if (@($script:FolderFound).Count -eq 0 -and -not $script:FolderGone) { $p = Show-FolderPicker 'base' ([Environment]::GetFolderPath('Desktop')) '当天打印文件' }
    else { $p = Show-FolderChoice $script:FolderFound $script:FolderGone }
    if ($p) { try { Set-PrintFolder $p } catch { Show-Info "这个文件夹用不了：$p`n$($_.Exception.Message)" } }
}

# Moves on when the background work is done.
function Step-PrintFolder {
    if ($script:FolderState -eq 'checking') {
        if ($script:FolderCheck.IsCompleted -and $script:FolderCheck.Result) {
            $script:PrintFolder = $script:FolderChecked; $script:FolderState = 'settled'; $script:FolderGone = ''; Show-PrintFolder $false
        } elseif ($script:FolderCheck.IsCompleted -or (Get-Date) -gt $script:FolderCheckEnd) {
            $script:FolderGone = $script:FolderChecked; $script:PrintFolder = ''
            # A drive that is off makes a search slow, so the last result is used while it is fresh.
            if ($script:FolderSearched -and ((Get-Date) - $script:FolderSearched).TotalMinutes -lt 10 -and $script:FolderFromGone) { $script:FolderState = 'found' }
            else { Start-FolderSearch }
        }
    } elseif ($script:FolderState -eq 'searching' -and $script:FolderSearch.Done.IsCompleted) {
        $script:FolderFound = @($script:FolderSearch.Items)
        $script:FolderState = 'found'; $script:FolderSearched = Get-Date; $script:FolderFromGone = [bool]$script:FolderGone
        if ($script:FolderGone) { return }   # never moves to another place by itself
        $p = Select-PrintFolder $script:FolderFound $script:FolderSearch.Complete
        if ($p) { Set-PrintFolder $p }
    }
}

# Every second from the window. Several folders: asked once. None: not asked before it is needed.
function Invoke-FolderTick([bool]$free) {
    if (-not $free) { return }
    Step-PrintFolder
    if ($script:FolderState -eq 'found' -and ($script:FolderFound.Count -gt 0 -or $script:FolderGone) -and -not $script:FolderAsked) { Request-PrintFolder }
}

# Before a batch: settles the folder now, so nothing has to be asked when the batch is done. $false = do not start.
function Confirm-PrintFolder {
    if ($script:FolderState -eq 'settled') { Start-FolderCheck $script:PrintFolder }   # still there?
    elseif ($script:FolderState -eq 'found' -and $script:FolderGone) { Start-FolderCheck $script:FolderGone }   # back again?
    elseif (-not $script:FolderState) { Start-PrintFolder }
    Wait-PrintFolder
    if ($script:FolderState -eq 'found') { Request-PrintFolder }
    return ($script:FolderState -eq 'settled')
}
function Wait-PrintFolder {
    while ($script:FolderState -in 'checking', 'searching') {
        Step-PrintFolder
        if ($script:FolderState -in 'checking', 'searching') { Wait-ForFolder }
    }
}
function Wait-ForFolder { Start-Sleep -Milliseconds 50 }   # Main.ps1 keeps its window alive here

# A folder picked by hand: the date folder inside means the one around it, the one around it means the one inside.
function Get-PickedFolder([string]$path) {
    if (Get-FolderDate (Split-Path -Leaf $path) (Get-Date)) { return (Split-Path -Parent $path) }
    $inner = Join-Path $path '当天打印文件'
    if (Test-Path -LiteralPath $inner) { return $inner }
    return $path
}

# ---------- today's folder inside it ----------
# 12.26, 12-26, 12_26, 12月26日, 1226, 2026-12-26 ... -> '12.26'. '' when the name is not just a date, or of another year.
function Get-FolderDate([string]$name, [DateTime]$today) {
    $n = $name.Trim()
    if ($n -match '^(?:(20\d\d)\s*[.\-_/年]?\s*)?(\d{1,2})\s*[.\-_月]\s*(\d{1,2})\s*[日号]?$' -or $n -match '^(20\d\d)?(\d\d)(\d\d)$') {
        $m = [int]$Matches[2]; $d = [int]$Matches[3]
        if ($Matches[1] -and [int]$Matches[1] -ne $today.Year) { return '' }
        if ($m -ge 1 -and $m -le 12 -and $d -ge 1 -and $d -le 31) { return "$m.$d" }
    }
    return ''
}

# Today's folder however it was written; when there is none yet, the 1.5 style the user prefers (not made here).
function Get-DayFolderIn([string]$base, [DateTime]$today) {
    $want = '{0}.{1}' -f $today.Month, $today.Day
    $have = @()
    try { $have = @([System.IO.Directory]::GetDirectories($base) | Where-Object { (Get-FolderDate ([System.IO.Path]::GetFileName($_)) $today) -eq $want } | Sort-Object) } catch { }
    if ($have.Count -gt 1) {
        $full = @($have | Where-Object { @([System.IO.Directory]::GetFileSystemEntries($_)).Count -gt 0 })
        if ($full.Count -gt 0) { $have = $full }
    }
    if ($have.Count -gt 0) { return $have[0] }
    return Join-Path $base $want
}

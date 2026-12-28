# Where today's layout and print files go. Without a choice: today's date folder inside 当天打印文件 (PrintFolder.ps1).
# A folder picked by hand is used exactly as picked, and only for the day it was picked on, so that the files of tomorrow
# never end up in it without a word. Dot-source after PrintFolder.ps1, needs Laid.ps1. The window for picking is in SaveToUi.ps1.

$script:SaveTo = $null       # @{ Day = '2026-12-28'; Path = ... } while a folder was picked by hand

if (-not ('MtDirs' -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.IO;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
public class MtDir1 { public string Name; public string Path; public string Note; }
// The folders inside one folder, read in the background: a drive that does not answer must not hang the window.
public class MtDirs {
    public Task Done; public string Path; public string Error = ""; public MtDir1[] Items = new MtDir1[0];
    // path "" = the drives of this PC. A folder that is not there: the nearest one around it.
    public static MtDirs Start(string path) {
        var s = new MtDirs { Path = path };
        s.Done = Task.Factory.StartNew(() => { try {
            while (path != "" && !Directory.Exists(path)) path = System.IO.Path.GetDirectoryName(path) ?? "";
            s.Path = path; s.Items = path == "" ? Drives() : Inside(path);
        } catch (Exception e) { s.Error = e.Message; } }, TaskCreationOptions.LongRunning);
        return s;
    }
    static MtDir1[] Drives() {
        var l = new List<MtDir1>();
        foreach (var d in DriveInfo.GetDrives()) {
            var note = d.DriveType == DriveType.Network ? "网络盘" : d.DriveType == DriveType.Removable ? "U 盘或移动硬盘" : d.DriveType == DriveType.CDRom ? null : "本机";
            if (note != null) l.Add(new MtDir1 { Name = d.Name, Path = d.Name, Note = note });
        }
        return l.ToArray();
    }
    static MtDir1[] Inside(string path) {
        var l = new List<MtDir1>();
        foreach (var d in new DirectoryInfo(path).EnumerateDirectories()) {
            try {
                if ((d.Attributes & (FileAttributes.Hidden | FileAttributes.System)) != 0) continue;
                l.Add(new MtDir1 { Name = d.Name, Path = d.FullName, Note = d.LastWriteTime.ToString("M月d日 HH:mm") });
            } catch { }
        }
        l.Sort((a, b) => { int c = string.Compare(Key(a.Name), Key(b.Name), StringComparison.CurrentCultureIgnoreCase); return c != 0 ? c : string.CompareOrdinal(a.Name, b.Name); });
        return l.ToArray();
    }
    // 12.9 before 12.10
    static string Key(string n) { return Regex.Replace(n, "[0-9]+", m => m.Value.PadLeft(12, '0')); }

    // '' when files can be written there. Makes the folder when it is not there yet.
    public static Task<string> Try(string path) {
        return Task.Factory.StartNew(() => {
            try {
                Directory.CreateDirectory(path);
                using (new FileStream(System.IO.Path.Combine(path, "~mt" + Guid.NewGuid().ToString("N").Substring(0, 8) + ".tmp"), FileMode.CreateNew, FileAccess.Write, FileShare.None, 1, FileOptions.DeleteOnClose)) { }
                return "";
            } catch (Exception e) { return e.Message; }
        }, TaskCreationOptions.LongRunning);
    }
}
"@
}

function Get-DayKey([DateTime]$day = (Get-Date)) { return $day.ToString('yyyy-MM-dd') }
function Test-SamePath([string]$a, [string]$b) { return $a.TrimEnd('\') -eq $b.TrimEnd('\') }

# The folder picked by hand, or ''.
function Get-SaveTo {
    if ($null -eq $script:SaveTo -or $script:SaveTo.Day -ne (Get-DayKey)) { return '' }
    return $script:SaveTo.Path
}
# '' = back to the date folder.
function Set-SaveTo([string]$path) {
    if (-not $path) {
        $script:SaveTo = $null
        try { [System.IO.File]::Delete((Join-Path $script:DataDir 'save_to.txt')) } catch { }
        return
    }
    $script:SaveTo = @{ Day = (Get-DayKey); Path = $path }
    try { Write-DataFile 'save_to.txt' "$($script:SaveTo.Day)`t$path" } catch { }   # used now, only not after closing the tool
    Add-SavePlace $path
}
function Read-SaveTo {
    try { $p = [System.IO.File]::ReadAllText((Join-Path $script:DataDir 'save_to.txt')).Trim() -split "`t"; if ($p.Count -eq 2) { $script:SaveTo = @{ Day = $p[0]; Path = $p[1] } } } catch { }
    Set-LaidExtra
}

# ---------- folders picked in the last weeks: looked at for the 排过 marks and 查漏单, like 当天打印文件 itself ----------
function Get-SavePlaces([DateTime]$now = (Get-Date)) {
    $since = Get-DayKey $now.AddDays(-31); $out = @()
    try { foreach ($l in [System.IO.File]::ReadAllLines((Join-Path $script:DataDir 'save_places.txt'))) { $p = $l -split "`t"; if ($p.Count -eq 2 -and $p[0] -ge $since) { $out += [PSCustomObject]@{ Day = $p[0]; Path = $p[1] } } } } catch { }
    return $out
}
function Add-SavePlace([string]$path) {
    $all = @([PSCustomObject]@{ Day = (Get-DayKey); Path = $path }) + @(Get-SavePlaces | Where-Object { -not (Test-SamePath $_.Path $path) })
    try { Write-DataFile 'save_places.txt' (@($all | Select-Object -First 60 | ForEach-Object { "$($_.Day)`t$($_.Path)" }) -join "`r`n") } catch { }
    Set-LaidExtra
}
function Set-LaidExtra { [MtLaid]::Extra = [string[]]@(Get-SavePlaces | ForEach-Object { $_.Path }) }

# ---------- names and warnings ----------
# The day a folder name speaks of, the way the report page (print-meter-report) reads it: 12.28, 12.28 补图, 提前打印12.29.
function Get-NameDay([string]$name) {
    $n = $name.Trim()
    $m = [regex]::Matches($n, '(?:^|\D)(\d{1,2})\s*[.\-_/月]\s*(\d{1,2})(?:\s*日)?(?!\d)')
    if ($m.Count) { $g = $m[$m.Count - 1].Groups; $a = [int]$g[1].Value; $b = [int]$g[2].Value } elseif ($n -match '^(?:20\d\d)?(\d\d)(\d\d)$') { $a = [int]$Matches[1]; $b = [int]$Matches[2] } else { return '' }
    if ($a -ge 1 -and $a -le 12 -and $b -ge 1 -and $b -le 31) { return "$a.$b" }
    return ''
}
# Whether the report page finds files there by itself: it reads the folders with today's date directly inside 当天打印文件.
function Test-ReportSees([string]$path, [string]$base, [DateTime]$today) {
    if (-not $base) { return $false }
    $b = $base.TrimEnd('\') + '\'
    if (-not $path.StartsWith($b, [System.StringComparison]::OrdinalIgnoreCase)) { return $false }
    return (Get-NameDay ($path.Substring($b.Length) -split '\\')[0]) -eq ('{0}.{1}' -f $today.Month, $today.Day)
}
# What picking this folder means; said in the window before it is picked.
function Get-SaveNote([string]$path, [string]$base, [DateTime]$today) {
    if (Test-ReportSees $path $base $today) { return @{ Warn = $false; Text = '只管今天，明天自动存回当天的日期文件夹。统计网页也会自动读到这里。' } }
    return @{ Warn = $true; Text = "只管今天，明天自动存回当天的日期文件夹。`n统计网页不会自动读这里（它只读「$(Split-Path -Leaf $base)」里今天的文件夹），要算米数就把 .tpf 拖进网页。" }
}

# Why a folder cannot be called that, or ''.
function Get-NameProblem([string]$name) {
    $n = $name.Trim()
    if (-not $n) { return '先写个名字。' }
    if ($n.IndexOfAny([char[]]'\/:*?"<>|') -ge 0 -or $n -match '[\x00-\x1f]') { return '名字里不能有 \ / : * ? " < > |' }
    if ($n.EndsWith('.')) { return '名字最后不能是点。' }
    if ($n -match '^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$') { return "Windows 不让用「$n」这个名字，换一个。" }
    return ''
}
# Why Mengtai could not save there, or ''. It is an old program: no signs outside GBK, no very long paths.
function Get-PathProblem([string]$path) {
    $gbk = [System.Text.Encoding]::GetEncoding(936)
    if ($gbk.GetString($gbk.GetBytes($path)) -cne $path) { return '名字里有蒙泰认不出的字，换个名字。' }
    if ($path.Length -gt 180) { return '这个文件夹太深、名字太长，蒙泰可能存不进去。' }
    return ''
}
# '' when the folder is there (made now when it was not) and takes files.
function Test-SaveFolder([string]$path) {
    $why = Get-PathProblem $path; if ($why) { return $why }
    $t = [MtDirs]::Try($path); $end = (Get-Date).AddSeconds(15)
    while (-not $t.IsCompleted -and (Get-Date) -lt $end) { Wait-ForSaveFolder }
    if (-not $t.IsCompleted) { return '等了 15 秒没有反应，可能是网络盘没连上。' }
    return $t.Result
}
function Wait-ForSaveFolder { Start-Sleep -Milliseconds 30 }   # SaveToUi.ps1 keeps the window alive here

# The path for a narrow place: the end says which folder it is, so the front is cut. $fits: whether a text has room.
function Get-ShortPath([string]$path, [scriptblock]$fits) {
    if (& $fits $path) { return $path }
    $p = @($path.TrimEnd('\') -split '\\')
    for ($i = 1; $i -lt $p.Count; $i++) { $t = '…\' + ($p[$i..($p.Count - 1)] -join '\'); if (& $fits $t) { return $t } }
    $last = $p[$p.Count - 1]
    for ($i = 1; $i -lt $last.Length; $i++) { $t = '…' + $last.Substring($i); if (& $fits $t) { return $t } }
    return '…'
}

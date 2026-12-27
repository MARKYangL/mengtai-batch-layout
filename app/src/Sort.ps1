# Splits a folder in which the order folders of several groups lie together into one folder per group. Dot-source after
# Scan.ps1 and Update.ps1 ($script:DataDir, Write-DataFile). Nothing is touched before Invoke-Sort.
# An order folder is only ever renamed into its new place on the same drive. Windows does that in one step for the whole
# folder, so an order is either here or there, never half; what cannot be moved whole stays where it is.
# Nothing is copied, overwritten, merged or deleted (only a group folder this file made itself, and only when empty).

$script:SortDepth = 2          # the picked folder, the folders in it, and those in them
$script:SortMaxFolders = 400   # more than this: not an order folder but a whole disk or desktop

if (-not ('MtSort' -as [type])) {
Add-Type -TypeDefinition @'
#pragma warning disable
using System;
using System.Collections.Generic;
using System.IO;
using System.Threading;

public static class MtSort {
    // Every file (relative path -> size) and every sub folder (relative path with \ at the end -> -1), hidden ones too.
    public static Dictionary<string, long> List(string root) {
        var all = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase);
        Walk(new DirectoryInfo(root), "", 0, all);
        return all;
    }
    static void Walk(DirectoryInfo dir, string rel, int depth, Dictionary<string, long> all) {
        if (depth > 20) throw new IOException("文件夹套得太深");
        foreach (var e in dir.GetFileSystemInfos()) {
            var f = e as FileInfo;
            if (f != null) { all[rel + e.Name] = f.Length; continue; }
            all[rel + e.Name + "\\"] = -1;
            Walk((DirectoryInfo)e, rel + e.Name + "\\", depth + 1, all);
        }
    }

    static readonly string[] Unfinished = { ".downloading", ".crdownload", ".part", ".partial", ".!ut", ".td", ".xltd", ".baiduyun" };

    // Moves one folder. Returns "" when it is in its new place with everything in it, otherwise why it was left alone.
    public static string Move(string from, string to) {
        if (!Directory.Exists(from)) return "找不到了，可能已经被挪走";
        if (Directory.Exists(to) || File.Exists(to)) return "那边已经有同名的，没动";
        Dictionary<string, long> before;
        try { before = List(from); } catch (Exception x) { return "里面有文件看不全，没动（" + x.Message.Trim() + "）"; }
        foreach (var k in before.Keys) {
            var low = k.ToLowerInvariant();
            foreach (var u in Unfinished) if (low.EndsWith(u) || low.Contains(".baiduyun.")) return "还没下载完，没动（" + k + "）";
            bool dir = k.EndsWith("\\"); int limit = dir ? 248 : 260;
            if (to.Length + 1 + k.Length >= limit && from.Length + 1 + k.Length < limit) return "放过去路径太长，蒙泰会打不开，没动";
        }
        try { Directory.CreateDirectory(Path.GetDirectoryName(to)); } catch (Exception x) { return "组文件夹建不了，没动（" + x.Message.Trim() + "）"; }
        for (int i = 0; ; i++) {
            try { Directory.Move(from, to); break; }
            catch (Exception x) {
                if (Directory.Exists(to) && !Directory.Exists(from)) break;   // done, only the answer went wrong
                if (i < 3) { Thread.Sleep(250); continue; }                   // a virus scanner or the Explorer lets go again
                return "挪不动，没动，可能里面有文件正开着（" + x.Message.Trim() + "）";
            }
        }
        return Compare(before, to);
    }
    // "" when the folder holds exactly what was there before.
    public static string Compare(Dictionary<string, long> before, string to) {
        Dictionary<string, long> after;
        try { after = List(to); } catch (Exception x) { return "放过去了，但没法核对：" + x.Message.Trim(); }
        foreach (var k in before) {
            long n;
            if (!after.TryGetValue(k.Key, out n)) return "放过去了，但少了 " + k.Key;
            if (n != k.Value) return "放过去了，但大小不一样：" + k.Key;
        }
        return "";
    }
}
'@
}

# ---------- which group ----------
function Get-GroupLabel([string]$key) { if ($key.Length -eq 1) { return $key + '组' }; return $key }

# The groups a text names, each once: 九组十组混合 -> 九组, 十组. Not 1001组 (a long number) and not 组合, 组装 and the like.
function Get-GroupKeys([string]$text) {
    $found = [regex]::Matches($text, '(?<!\d)\d{1,2}组(?![装合件成])|[一二三四五六七八九十]{1,3}组(?![装合件成])|特殊组|[大小甲乙丙丁戊己庚辛壬癸红橙黄绿青蓝紫白黑粉金银]组(?![装合件成])')
    return @($found | ForEach-Object { Get-GroupKey $_.Value } | Select-Object -Unique)
}

# What an order folder says about its group. Key '' = cannot tell. Stay = why it is not sorted, or ''.
# Same rules as the plugin that unpacks the orders: the words after the comma first, then the letter in the code.
function Get-SortGroup([string]$name) {
    $parts = @($name -split '[，,]', 2)
    $code = $(if ($parts.Count -gt 1) { $parts[0] } else { '' }); $words = $parts[-1]
    $letter = ''; if ($code -match '(?:^|-)([甲乙丙丁戊己庚辛壬癸])-\d+\s*$' -or ($parts.Count -eq 1 -and $name -match '^[A-Za-z]+-([甲乙丙丁戊己庚辛壬癸])-\d+')) { $letter = $Matches[1] }
    $keys = @(Get-GroupKeys $words)
    if ($letter -in '丙', '丁') { return @{ Key = $letter; Stay = '丙、丁不用分' } }
    if ($keys.Count -gt 1) { return @{ Key = ''; Stay = "名字里写了几个组（$($keys -join '、')），认不准" } }
    if ($keys.Count -eq 1) { return @{ Key = $keys[0]; Stay = $(if ($keys[0] -in '丙', '丁') { '丙、丁不用分' } else { '' }) } }
    return @{ Key = ''; Stay = '名字里没写是哪个组' }
}

# 八组, 丙8-10、18-20, 2 红组 name a group folder; 八组补单 does not. Returns the group or ''.
function Get-GroupFolderKey([string]$leaf) {
    $n = (Get-GroupPart $leaf @()) -replace '\s', ''
    if ($n -match '^([甲乙丙丁戊己庚辛壬癸]组?|\d{1,2}组|[一二三四五六七八九十]{1,3}组|特殊组|[大小红橙黄绿青蓝紫白黑粉金银]组)$') { return Get-GroupKey $n }
    return ''
}

# GOFO-18，… / CBS-丁-3，… / 甲-9，…
function Test-OrderCode([string]$name) { return (($name -split '[，,]', 2)[0] -match '^\s*([A-Za-z]+-([甲乙丙丁戊己庚辛壬癸]-)?|[甲乙丙丁戊己庚辛壬癸]-)\d+\s*$') }

# ---------- what is there ----------
function Get-SubFolders([string]$dir) {
    return @((New-Object System.IO.DirectoryInfo $dir).GetDirectories() | Where-Object { -not ($_.Attributes -band [System.IO.FileAttributes]::Hidden) } | Sort-Object Name)
}
$script:SortPictures = @('.psd', '.png', '.jpg', '.jpeg', '.tif', '.tiff')
function Test-OrderFolder($dir) {
    if (Test-OrderCode $dir.Name) { return $true }
    if (Get-GroupFolderKey $dir.Name) { return $false }
    if (@(Get-SubFolders $dir.FullName | Where-Object { Test-OrderCode $_.Name }).Count) { return $false }
    return @($dir.GetFiles() | Where-Object { $script:SortPictures -contains $_.Extension.ToLowerInvariant() }).Count -gt 0
}

# Where the orders of a folder go. In a mix (混单, 12.27) every group gets a folder inside it. In a folder that already is
# one group (八组) only the orders of other groups leave, into the folders beside it: 12.27\八组\红组单 -> 12.27\红组.
# Returns one item per order folder: Name, Path, In (folder it lies in), Key, To ('' = stays) and Why it stays.
function Get-SortPlan([string]$root) {
    $script:SortSeen = 0
    $plan = @{ Root = $root; Items = New-Object System.Collections.Generic.List[object]; Loose = New-Object System.Collections.Generic.List[string]; Closed = New-Object System.Collections.Generic.List[string]; TooMany = $false }
    Add-SortFolder $plan (New-Object System.IO.DirectoryInfo $root) 0
    if ($script:SortSeen -gt $script:SortMaxFolders) { $plan.TooMany = $true }
    # Two orders of the same name from two places: only the first can go there.
    $taken = @{}
    foreach ($i in $plan.Items) {
        if (-not $i.To) { continue }
        $k = $i.To.ToLowerInvariant()
        if ($taken.ContainsKey($k) -or (Test-Path -LiteralPath $i.To)) { $i.Why = "「$(Split-Path -Leaf (Split-Path -Parent $i.To))」里已经有同名的"; $i.To = '' } else { $taken[$k] = $true }
    }
    return $plan
}
function Add-SortFolder($plan, $dir, [int]$depth) {
    try { $subs = @(Get-SubFolders $dir.FullName) } catch { $plan.Closed.Add($dir.FullName); return }
    $script:SortSeen += $subs.Count
    if ($script:SortSeen -gt $script:SortMaxFolders) { return }
    $orders = @(); $others = @()
    foreach ($s in $subs) {
        $is = $false; try { $is = Test-OrderFolder $s } catch { $plan.Closed.Add($s.FullName); continue }
        if ($is) { $orders += $s } else { $others += $s }
    }
    if ($orders.Count) {
        $own = Get-GroupFolderKey $dir.Name
        $said = @($orders | ForEach-Object { $g = Get-SortGroup $_.Name; [PSCustomObject]@{ Name = $_.Name; Path = $_.FullName; In = $dir.FullName; Key = $g.Key; To = ''; Why = $g.Stay } })
        # Group folders that are there already count too, so a run that was cut off can be finished later.
        $there = @{}; foreach ($o in $others) { $k = Get-GroupFolderKey $o.Name; if ($k) { $there[$k] = $true } }
        $all = @{}; foreach ($i in $said) { if ($i.Key) { $all[$i.Key] = $true } }
        if (-not $own) { foreach ($k in $there.Keys) { $all[$k] = $true } }
        $mixed = $all.Count -ge 2
        $base = $(if ($own) { $dir.Parent } else { $dir })
        foreach ($i in $said) {
            if ($i.Why) { }
            elseif (-not $mixed) { $i.Why = '已经分好，不用分' }
            elseif ($i.Key -eq $own) { $i.Why = "已经在「$($dir.Name)」里" }
            elseif ($null -eq $base) { $i.Why = '上面没有文件夹可以放' }
            else { $i.To = Join-Path (Get-GroupTarget $base $i.Key) $i.Name }
            $plan.Items.Add($i)
        }
        foreach ($f in $dir.GetFiles()) { if ($f.Name -notin 'desktop.ini', 'Thumbs.db', '.DS_Store') { $plan.Loose.Add($f.FullName) } }
    }
    if ($depth -lt $script:SortDepth) { foreach ($o in $others) { Add-SortFolder $plan $o ($depth + 1) } }
}
# The folder of a group inside $base: one that is there under any spelling (8组, 八组), else a new one.
function Get-GroupTarget($base, [string]$key) {
    $label = Get-GroupLabel $key
    foreach ($n in @($label) + @(Get-SubFolders $base.FullName | ForEach-Object { $_.Name } | Where-Object { $_ -match '组$|^[甲乙丙丁戊己庚辛壬癸]$' -and $_ -notmatch '\s|、' -and (Get-GroupFolderKey $_) -eq $key })) {
        if (Test-Path -LiteralPath (Join-Path $base.FullName $n)) { return (Join-Path $base.FullName $n) }
    }
    return Join-Path $base.FullName $label
}

# ---------- moving ----------
$script:SortFile = 'sort_last.json'
# Written beside the old one first: a full disk never leaves half a list.
function Write-WholeDataFile([string]$name, [string]$text) {
    Write-DataFile "$name.new" $text
    $f = Join-Path $script:DataDir $name
    if (Test-Path -LiteralPath $f) { [System.IO.File]::Delete($f) }
    [System.IO.File]::Move("$f.new", $f)
}
function Write-SortJournal($j) { Write-WholeDataFile $script:SortFile (ConvertTo-Json $j -Depth 4) }
function Read-SortJournal {
    try {
        $j = ConvertFrom-Json ((Read-WholeDataFile $script:SortFile))
        return @{ Root = [string]$j.Root; Time = [string]$j.Time; Done = [bool]$j.Done; Made = @($j.Made | Where-Object { $_ }); Moves = @($j.Moves | Where-Object { $_ } | ForEach-Object { @{ From = [string]$_.From; To = [string]$_.To } }) }
    } catch { return $null }
}
# What the last sorting moved and still lies there.
function Get-SortUndo {
    $j = Read-SortJournal
    if ($null -eq $j) { return $null }
    $j.Moves = @($j.Moves | Where-Object { (Test-Path -LiteralPath $_.To) -and -not (Test-Path -LiteralPath $_.From) })
    if ($j.Moves.Count -eq 0) { return $null }
    return $j
}

# Every file under these folders, by full path; folders inside one another are only read once.
function Get-SortFiles([string[]]$dirs) {
    $all = New-Object 'System.Collections.Generic.Dictionary[string,long]' ([System.StringComparer]::OrdinalIgnoreCase)
    $read = @()
    foreach ($d in @($dirs | Select-Object -Unique | Sort-Object Length)) {
        if (@($read | Where-Object { "$d\".StartsWith("$_\", [System.StringComparison]::OrdinalIgnoreCase) }).Count -or -not (Test-Path -LiteralPath $d)) { continue }
        $read += $d
        foreach ($e in [MtSort]::List($d).GetEnumerator()) { if ($e.Value -ge 0) { $all["$d\$($e.Key)"] = $e.Value } }
    }
    return , $all
}

# Moves the given folders (From, To) and checks that every file is still there. Used both ways: sorting and undoing.
# $onStep is called with the index and the result ('' or a reason) after each one.
function Move-Orders($moves, [scriptblock]$onStep) {
    $moves = @($moves)
    $dirs = @($moves | ForEach-Object { Split-Path -Parent $_.From; Split-Path -Parent $_.To } | Select-Object -Unique)
    $before = $null; $note = ''
    try { $before = Get-SortFiles $dirs } catch { $note = "没法核对全部文件：$($_.Exception.Message)" }
    $moved = @(); $left = @(); $bad = @()
    for ($n = 0; $n -lt $moves.Count; $n++) {
        $m = $moves[$n]
        $why = [MtSort]::Move($m.From, $m.To)
        if ((Test-Path -LiteralPath $m.To) -and -not (Test-Path -LiteralPath $m.From)) { $moved += $m; if ($why) { $bad += "$(Split-Path -Leaf $m.To)：$why" } } else { $left += @{ From = $m.From; Why = $why } }
        if ($onStep) { & $onStep $n $why }
    }
    $lost = @(); $count = 0; $now = 0
    if ($before) {
        $count = $before.Count
        try {
            $after = Get-SortFiles $dirs
            foreach ($e in $before.GetEnumerator()) {
                $p = $e.Key
                foreach ($m in $moved) { if ($p.StartsWith("$($m.From)\", [System.StringComparison]::OrdinalIgnoreCase)) { $p = $m.To + $p.Substring($m.From.Length); break } }
                if (-not $after.ContainsKey($p)) { $lost += "少了：$p" } elseif ($after[$p] -ne $e.Value) { $lost += "大小变了：$p" } else { $now++ }
            }
        } catch { $note = "没法核对全部文件：$($_.Exception.Message)" }
    }
    return @{ Moved = $moved; Left = $left; Bad = $bad; Lost = $lost; Files = $count; Same = $now; Note = $note }
}

# Sorts as planned. The list of moves is written down before the first one, so it can be undone even after a power cut.
function Invoke-Sort($plan, [scriptblock]$onStep) {
    $moves = @($plan.Items | Where-Object { $_.To } | ForEach-Object { @{ From = $_.Path; To = $_.To } })
    $made = @($moves | ForEach-Object { Split-Path -Parent $_.To } | Select-Object -Unique | Where-Object { -not (Test-Path -LiteralPath $_) })
    # The rest of an earlier run in the same folder: one undo takes everything back.
    $old = Get-SortUndo
    $keep = $(if ($old -and $old.Root -eq $plan.Root -and $old.Time -gt (Get-Date).AddHours(-12).ToString('yyyyMMddHHmmss')) { $old } else { @{ Moves = @(); Made = @() } })
    $j = @{ Root = $plan.Root; Time = (Get-Date).ToString('yyyyMMddHHmmss'); Done = $false; Moves = @($keep.Moves) + $moves; Made = @($keep.Made) + $made }
    Write-SortJournal $j
    Add-MovedPaths $moves
    $r = Move-Orders $moves $onStep
    Remove-MadeFolders $made
    $j.Done = $true; try { Write-SortJournal $j } catch { }
    return $r
}
function Undo-Sort([scriptblock]$onStep) {
    $j = Get-SortUndo
    if ($null -eq $j) { return $null }
    $back = @($j.Moves | ForEach-Object { @{ From = $_.To; To = $_.From } }); [array]::Reverse($back)
    Add-MovedPaths $back
    $r = Move-Orders $back $onStep
    Remove-MadeFolders $j.Made
    if ($r.Left.Count -eq 0) { foreach ($n in $script:SortFile, "$($script:SortFile).new") { try { [System.IO.File]::Delete((Join-Path $script:DataDir $n)) } catch { } } }
    return $r
}
# Group folders made by the sorting, when nothing is in them.
function Remove-MadeFolders($dirs) {
    foreach ($d in @($dirs)) { try { if ((Test-Path -LiteralPath $d) -and @([System.IO.Directory]::GetFileSystemEntries($d)).Count -eq 0) { [System.IO.Directory]::Delete($d) } } catch { } }
}

# ---------- where a folder lay before ----------
# The marks of orders already laid out go by path (.tpf files, sent log), so the old places are kept: "new<TAB>old" lines,
# read by Get-MovedPaths in Laid.ps1.
function Add-MovedPaths($moves) {
    $lines = @(); try { $lines = @((Read-WholeDataFile 'moved.txt') -split '\r?\n' | Where-Object { $_ } | Select-Object -Last 3000) } catch { }
    Write-WholeDataFile 'moved.txt' ((@($lines) + @($moves | ForEach-Object { "$($_.To)`t$($_.From)" }) -join "`r`n") + "`r`n")
}

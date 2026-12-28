# Splits a folder in which the order folders of several groups lie together into one folder per group. Dot-source after
# Scan.ps1 and Update.ps1 ($script:DataDir, Write-DataFile), with Groups.ps1 (Test-DayName). Nothing is touched before
# Invoke-Sort. Dividing the groups evenly is in Split.ps1 and moves with the same code (Invoke-SortMoves).
# An order folder is only ever renamed into its new place on the same drive. Windows does that in one step for the whole
# folder, so an order is either here or there, never half; what cannot be moved whole stays where it is.
# Nothing is copied, overwritten or merged. Deleted are only folders with nothing in them: a group folder this file made
# itself, and the mixed folder once all its orders have left it.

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

# ---------- beside the mixed folder or in it ----------
# Folders that are never emptied and taken away: a drive, the desktop, the downloads and the like.
$script:FixedFolders = '^(桌面|Desktop|下载|Downloads|文档|我的文档|Documents|OneDrive.*|百度网盘|BaiduNetdiskDownload|BaiduNetdiskWorkspace|BaiduSyncdisk|当天打印文件)$'
function Test-FixedFolder($dir) {
    if ($null -eq $dir.Parent -or $dir.Name -match $script:FixedFolders) { return $true }
    foreach ($n in 'Desktop', 'CommonDesktopDirectory', 'MyDocuments', 'MyPictures', 'UserProfile') {
        $p = [Environment]::GetFolderPath($n); if ($p -and $dir.FullName.TrimEnd('\') -eq $p.TrimEnd('\')) { return $true }
    }
    return $false
}
# Does this folder, or one around it, say which day it is (12.28, 提前打印12.28)?
function Test-InDay($dir) {
    for ($d = $dir; $null -ne $d; $d = $d.Parent) { if (Test-DayName $d.Name) { return $true } }
    return $false
}
# 第1份, 第2份, and 第1份（2） when the first names were taken.
function Get-PartNumber([string]$name) { if ($name -match '^第(\d{1,2})份(（\d{1,2}）)?$') { return [int]$Matches[1] }; return 0 }

# Where the group folders of a mixed folder go: beside it, so that it can go away once it is empty. In it, when it is a
# folder people go on using: it holds group folders already, it is the desktop or a drive, or it is the folder of a day and
# nothing around it says that day (the groups would lose their date). For the last one the person can choose: Ask.
# $want: 'out' or 'in' = chosen by the person. $others: the folders in it that are not orders.
function Get-SortBase($dir, $others, [string]$want) {
    $in = @{ Dir = $dir; Out = $false; Ask = $false }
    if (Test-FixedFolder $dir) { return $in }
    $up = $dir.Parent
    if ($null -eq $up.Parent -and $env:SystemDrive -and $up.FullName.TrimEnd('\') -eq $env:SystemDrive) { return $in }
    if (@($others | Where-Object { (Get-GroupFolderKey $_.Name) -or (Get-PartNumber $_.Name) }).Count -or (Get-GroupFolderKey $up.Name)) { return $in }
    $ask = (Test-DayName $dir.Name) -and -not (Test-InDay $up)
    if ($ask -and $want -ne 'out') { return @{ Dir = $dir; Out = $false; Ask = $true } }
    return @{ Dir = $up; Out = $true; Ask = $ask }
}

# Where the orders of a folder go. In a mix (混单) every group gets a folder beside it, or in it, see Get-SortBase. In a
# folder that already is one group (八组) only the orders of other groups leave, into the folders beside it:
# 12.27\八组\红组单 -> 12.27\红组.
# Returns one item per order folder: Name, Path, In (folder it lies in), Key, To ('' = stays) and Why it stays.
# Gone: the mixed folders that are taken away when nothing is left in them. $want: see Get-SortBase, for $root itself.
function Get-SortPlan([string]$root, [string]$want = '') {
    $script:SortSeen = 0; $script:SortWant = $want; $script:SortLast = Get-RecentJournal
    $plan = @{ Root = $root; Out = $false; Ask = $false; Gone = @(); Items = New-Object System.Collections.Generic.List[object]; Loose = New-Object System.Collections.Generic.List[string]; Closed = New-Object System.Collections.Generic.List[string]; TooMany = $false }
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
        $base = $(if ($own) { $dir.Parent } else { $dir }); $out = $false; $rest = $false
        if (-not $own) {
            $b = Get-SortBase $dir $others $(if ($depth -eq 0) { $script:SortWant } else { '' })
            $base = $b.Dir; $out = $b.Out
            # The rest of a run that was cut off or left something behind: its group folders lie outside by now.
            $rest = @($script:SortLast.Moves | Where-Object { $_ -and (Split-Path -Parent $_.From) -eq $dir.FullName }).Count -gt 0
            if ($rest) { $mixed = $true }
            if ($depth -eq 0) { $plan.Ask = $b.Ask -and $mixed; $plan.Out = $out }
        }
        # 丙 and 丁 need no sorting. But when the mixed folder is to go away they leave it too, each into its own folder.
        if ($out -and $mixed -and ($rest -or @($all.Keys | Where-Object { $_ -notin '丙', '丁' }).Count)) { foreach ($i in $said) { if ($i.Key -in '丙', '丁') { $i.Why = '' } } }
        foreach ($i in $said) {
            if ($i.Why) { }
            elseif (-not $mixed) { $i.Why = '已经分好，不用分' }
            elseif ($i.Key -eq $own) { $i.Why = "已经在「$($dir.Name)」里" }
            elseif ($null -eq $base) { $i.Why = '上面没有文件夹可以放' }
            else { $i.To = Join-Path (Get-GroupTarget $base $i.Key) $i.Name }
            $plan.Items.Add($i)
        }
        if ($out -and @($said | Where-Object { $_.To }).Count) { $plan.Gone += $dir.FullName }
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
        return @{ Root = [string]$j.Root; Time = [string]$j.Time; Done = [bool]$j.Done; Rest = [bool]$j.Rest; Parts = [int]$j.Parts; Tail = [string]$j.Tail; Made = @($j.Made | Where-Object { $_ }); Moves = @($j.Moves | Where-Object { $_ } | ForEach-Object { @{ From = [string]$_.From; To = [string]$_.To; Whole = [bool]$_.Whole } }) }
    } catch { return $null }
}
# The last run when it was today's work; a folder of the same name tomorrow has nothing to do with it.
function Get-RecentJournal {
    $j = Read-SortJournal
    if ($j -and $j.Time -gt (Get-Date).AddHours(-12).ToString('yyyyMMddHHmmss')) { return $j }
    return @{ Root = ''; Moves = @(); Made = @(); Parts = 0; Tail = ''; Done = $true }
}
# Where something lies after these moves (old place -> new place). An order can move twice: into its group folder, and
# with that folder into a part. The innermost folder moved first.
function Get-NewPlace($map, [string]$path) {
    for ($hop = 0; $hop -lt 5; $hop++) {
        $at = $path; $hit = $false
        while ($at.Length -gt 3) {
            if ($map.ContainsKey($at)) { $path = $map[$at] + $path.Substring($at.Length); $hit = $true; break }
            $i = $at.LastIndexOf('\'); if ($i -lt 0) { break }
            $at = $at.Substring(0, $i)
        }
        if (-not $hit) { break }
    }
    return $path
}
function Get-MoveMap($moves) { $map = @{}; foreach ($m in @($moves)) { if ($m) { $map[$m.From] = $m.To } }; return $map }
# What the last sorting moved and still lies there.
function Get-SortUndo {
    $j = Read-SortJournal
    if ($null -eq $j) { return $null }
    $map = Get-MoveMap $j.Moves
    $j.Moves = @($j.Moves | Where-Object { ((Test-Path -LiteralPath $_.To) -or (Test-Path -LiteralPath (Get-NewPlace $map $_.To))) -and -not (Test-Path -LiteralPath $_.From) })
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
# Whole: a group folder with all its orders, not a single order.
# $onStep is called with the index and the result ('' or a reason) after each one.
function Move-Orders($moves, [scriptblock]$onStep) {
    $moves = @($moves)
    $dirs = @($moves | ForEach-Object { if ($_.Whole) { $_.From; $_.To } else { Split-Path -Parent $_.From; Split-Path -Parent $_.To } } | Select-Object -Unique)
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
            $after = Get-SortFiles $dirs; $map = Get-MoveMap $moved
            foreach ($e in $before.GetEnumerator()) {
                $p = Get-NewPlace $map $e.Key
                if (-not $after.ContainsKey($p)) { $lost += "少了：$p" } elseif ($after[$p] -ne $e.Value) { $lost += "大小变了：$p" } else { $now++ }
            }
        } catch { $note = "没法核对全部文件：$($_.Exception.Message)" }
    }
    return @{ Moved = $moved; Left = $left; Bad = $bad; Lost = $lost; Files = $count; Same = $now; Note = $note }
}

# Sorts as planned.
function Invoke-Sort($plan, [scriptblock]$onStep) {
    $moves = @($plan.Items | Where-Object { $_.To } | ForEach-Object { @{ From = $_.Path; To = $_.To } })
    return Invoke-SortMoves $plan.Root $moves $plan.Gone $onStep
}
# The list of moves is written down before the first one, so it can be undone even after a power cut. $gone: folders taken
# away when they are empty afterwards. $parts, $tail: what Split.ps1 needs to go on after a power cut.
function Invoke-SortMoves([string]$root, $moves, $gone, [scriptblock]$onStep, [int]$parts = 0, [string]$tail = '') {
    $moves = @($moves)
    $made = @()
    foreach ($m in $moves) { for ($d = Split-Path -Parent $m.To; $d -and -not (Test-Path -LiteralPath $d); $d = Split-Path -Parent $d) { if ($made -notcontains $d) { $made += $d } } }
    # Going on with a run that was cut off or left something behind: one undo takes everything back.
    $old = Get-SortUndo
    $keep = $(if ($old -and $old.Root -eq $root -and ($old.Rest -or -not $old.Done) -and $old.Time -eq (Get-RecentJournal).Time) { $old } else { @{ Moves = @(); Made = @() } })
    $j = @{ Root = $root; Time = (Get-Date).ToString('yyyyMMddHHmmss'); Done = $false; Rest = $false; Parts = $parts; Tail = $tail; Moves = @($keep.Moves) + $moves; Made = @($keep.Made) + $made }
    Write-SortJournal $j
    Add-MovedPaths $moves
    $r = Move-Orders $moves $onStep
    Remove-MadeFolders $made
    $r.Gone = @(); $r.Kept = @()
    foreach ($d in @($gone | Where-Object { $_ } | Sort-Object Length -Descending)) {
        if (-not (Test-Path -LiteralPath $d)) { continue }
        $why = $(if ($r.Bad.Count -or @($r.Lost | Where-Object { $_ }).Count -or $r.Note) { '文件没核对上，先不删' } else { Remove-EmptyFolder $d })
        if ($why) { $r.Kept += @{ Path = $d; Why = $why } } else { $r.Gone += $d }
    }
    $j.Done = $true; $j.Rest = $r.Left.Count -gt 0; try { Write-SortJournal $j } catch { }
    return $r
}
# Files Windows and macOS put into folders by themselves.
$script:FolderDust = @('desktop.ini', 'Thumbs.db', '.DS_Store')
# Takes a folder away when nothing is in it. Returns '' or what keeps it.
function Remove-EmptyFolder([string]$path) {
    try {
        $dir = New-Object System.IO.DirectoryInfo $path
        $in = @($dir.GetFileSystemInfos()); $dust = @($in | Where-Object { $_ -is [System.IO.FileInfo] -and $script:FolderDust -contains $_.Name })
        $real = @($in | Where-Object { $dust -notcontains $_ })
        if ($real.Count) { return "里面还有 $(@($real | Select-Object -First 3 | ForEach-Object { $_.Name }) -join '、')$(if ($real.Count -gt 3) { " 等 $($real.Count) 样" })" }
        if ("$([Environment]::CurrentDirectory)\".StartsWith("$path\", [System.StringComparison]::OrdinalIgnoreCase)) { [Environment]::CurrentDirectory = [System.IO.Path]::GetTempPath() }
        foreach ($f in $dust) { $f.Attributes = 'Normal'; $f.Delete() }
        $dir.Attributes = 'Directory'
        for ($i = 0; ; $i++) { try { [System.IO.Directory]::Delete($path); return '' } catch { if ($i -ge 3) { throw }; Start-Sleep -Milliseconds 250 } }   # never with what is in it
    } catch { return "已经空了，但删不掉，可能正开着（$($_.Exception.GetBaseException().Message.Trim())）" }
}
function Undo-Sort([scriptblock]$onStep) {
    $j = Get-SortUndo
    if ($null -eq $j) { return $null }
    $back = @($j.Moves | ForEach-Object { @{ From = $_.To; To = $_.From; Whole = $_.Whole } }); [array]::Reverse($back)
    Add-MovedPaths $back
    $r = Move-Orders $back $onStep
    Remove-MadeFolders $j.Made
    if ($r.Left.Count -eq 0) { foreach ($n in $script:SortFile, "$($script:SortFile).new") { try { [System.IO.File]::Delete((Join-Path $script:DataDir $n)) } catch { } } }
    return $r
}
# Group folders made by the sorting, when nothing is in them.
function Remove-MadeFolders($dirs) {
    foreach ($d in @($dirs | Where-Object { $_ } | Sort-Object Length -Descending)) { try { if ((Test-Path -LiteralPath $d) -and @([System.IO.Directory]::GetFileSystemEntries($d)).Count -eq 0) { [System.IO.Directory]::Delete($d) } } catch { } }
}

# ---------- where a folder lay before ----------
# The same moves order by order: a whole group folder stands for the orders in it, and for those put into it just before.
function Get-OrderMoves($moves) {
    $put = @{}
    foreach ($m in @($moves)) {
        if (-not $m.Whole) { $m; $d = Split-Path -Parent $m.To; $put[$d] = @($put[$d] | Where-Object { $_ }) + (Split-Path -Leaf $m.To); continue }
        $names = @($put[$m.From] | Where-Object { $_ })
        try { $names += @([System.IO.Directory]::GetDirectories($m.From) | ForEach-Object { Split-Path -Leaf $_ }) } catch { }
        $put[$m.To] = @($names | Select-Object -Unique)
        foreach ($n in $put[$m.To]) { @{ From = "$($m.From)\$n"; To = "$($m.To)\$n" } }
    }
}
# The marks of orders already laid out go by path (.tpf files, sent log), so the old places are kept: "new<TAB>old" lines,
# read by Get-MovedPaths in Laid.ps1.
function Add-MovedPaths($moves) {
    $moves = @(Get-OrderMoves $moves)
    $lines = @(); try { $lines = @((Read-WholeDataFile 'moved.txt') -split '\r?\n' | Where-Object { $_ } | Select-Object -Last 3000) } catch { }
    Write-WholeDataFile 'moved.txt' ((@($lines) + @($moves | ForEach-Object { "$($_.To)`t$($_.From)" }) -join "`r`n") + "`r`n")
}

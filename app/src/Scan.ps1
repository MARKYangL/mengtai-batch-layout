# Reads a group folder and checks every GOFO order folder in it. Read-only. Dot-source this file.

$script:ImageExtensions = @('.png', '.jpg', '.jpeg')

function Get-GofoFolders([string]$groupDir) {
    $rows = foreach ($d in Get-ChildItem -LiteralPath $groupDir -Directory) {
        $number = $null
        # The folder number is the last "-<digits>" before the first comma: GOFO-18，… / CBS-3，… / GOFO-丙-10，…
        $head = ($d.Name -split '[，,]', 2)[0]
        if ($head -match '-(\d+)\s*$') { $number = [int]$Matches[1] }

        $files = @(Get-ChildItem -LiteralPath $d.FullName -File | Sort-Object Name)
        $psd = @($files | Where-Object { $_.Extension -ieq '.psd' })
        $psdStems = @{}
        foreach ($f in $psd) { $psdStems[[IO.Path]::GetFileNameWithoutExtension($f.Name).ToLowerInvariant()] = $true }

        $leftover = New-Object System.Collections.Generic.List[string]
        $missing = New-Object System.Collections.Generic.List[string]
        foreach ($f in $files) {
            if ($script:ImageExtensions -notcontains $f.Extension.ToLowerInvariant()) { continue }
            if ($psdStems.ContainsKey([IO.Path]::GetFileNameWithoutExtension($f.Name).ToLowerInvariant())) { $leftover.Add($f.Name) }
            else { $missing.Add($f.Name) }
        }

        $status = 'ok'
        if ($null -eq $number) { $status = 'nonumber' }
        elseif ($psd.Count -eq 0) { $status = 'empty' }
        elseif ($missing.Count -gt 0) { $status = 'error' }
        elseif ($leftover.Count -gt 0) { $status = 'warn' }

        [PSCustomObject]@{
            Name       = $d.Name
            Path       = $d.FullName
            Number     = $number
            PsdFiles   = [string[]]@($psd | ForEach-Object { $_.FullName })
            PsdCount   = $psd.Count
            Leftover   = [string[]]$leftover.ToArray()
            MissingPsd = [string[]]$missing.ToArray()
            BrokenPsd  = [string[]]@()   # names, see Set-BrokenPsd
            Status     = $status
            LaidKind   = 'none'   # already laid out? see Laid.ps1
            LaidText   = ''
            LaidTwin   = ''
            Touched    = $false   # the person set the tick
            SentNow    = $false   # sent in this run
        }
    }
    $withNumber = @($rows | Where-Object { $null -ne $_.Number } | Sort-Object Number)
    $without = @($rows | Where-Object { $null -eq $_.Number } | Sort-Object Name)
    return @($withNumber + $without)
}

# The group as an order folder says it: GOFO-丙-18，... -> 丙, GOFO-18，八组... -> 八组, '' when it does not say.
function Get-OrderGroup([string]$name) {
    if ($name -match '-([甲乙丙丁戊己庚辛壬癸])-\d') { return $Matches[1] }
    if ($name -match '[，,]\s*([一二三四五六七八九十百大小红橙黄绿青蓝紫白黑粉金银甲乙丙丁特殊]{1,3}组|\d{1,2}组)') { return $Matches[1] }
    return ''
}

# The ticked numbers as text. A run (18-20) says that everything in between is in the file, so only numbers that really
# follow each other are drawn together: one apart, or ten apart in a numbered group, which counts by tens (八组 8, 18, 28 -> 8-28). 丙, 红组 and the like count by ones,
# so 丙 8 and 18 stays 8、18. The report page (print-meter-report) uses the same rule.
# Any other gap is written out: 1、3、5. A folder that is there but not ticked always breaks a run.
# $all: every folder number of the group folder. $folders: the order folders; with 九组 and 十组 in one folder each group
# counts for itself (9-29 and 10-30) and runs that overlap are written as one (9-30).
function Get-RangeText([int[]]$all, [int[]]$selected, $folders = @()) {
    $groups = @{}   # number -> groups that have it
    foreach ($f in $folders) {
        if ($null -eq $f.Number) { continue }
        $n = [int]$f.Number
        if (-not $groups.ContainsKey($n)) { $groups[$n] = @{} }
        $groups[$n][(Get-OrderGroup $f.Name)] = $true
    }
    $sel = @{}; foreach ($n in $selected) { $sel[$n] = $true }
    return Get-RangeOf @(foreach ($n in @(@($all) + @($selected) | Sort-Object -Unique)) {
        foreach ($g in $(if ($groups.ContainsKey($n)) { @($groups[$n].Keys) } else { '' })) { @{ Number = $n; Group = $g; On = $sel.ContainsKey($n) } }
    })
}
# The same for a list of orders: Number, Group, On (ticked). Two groups can have the same number, only one of them ticked.
function Get-RangeOf($orders) {
    $runs = New-Object System.Collections.Generic.List[object]
    foreach ($g in @($orders | ForEach-Object { $_.Group } | Select-Object -Unique)) {
        $on = @{}; foreach ($o in $orders) { if ($o.Group -eq $g) { $on[$o.Number] = $o.On -or $on[$o.Number] } }
        $mine = @($on.Keys | Sort-Object)
        $tens = $g -match '^([一二三四五六七八九十]+组|\d+组|)$' -and @($mine | Where-Object { $on[$_] } | ForEach-Object { $_ % 10 } | Select-Object -Unique).Count -eq 1
        $run = $null
        foreach ($n in $mine) {
            if (-not $on[$n]) { $run = $null; continue }
            if ($run -and ($n - $run.To -eq 1 -or ($tens -and $n - $run.To -eq 10))) { $run.To = $n }
            else { $run = @{ From = $n; To = $n }; $runs.Add($run) }
        }
    }
    $out = New-Object System.Collections.Generic.List[object]
    foreach ($r in @($runs | Sort-Object { $_.From }, { $_.To })) {
        $last = $(if ($out.Count) { $out[$out.Count - 1] } else { $null })
        if ($last -and $r.From -le $last.To) { if ($r.To -gt $last.To) { $last.To = $r.To } } else { $out.Add($r) }
    }
    return (@($out | ForEach-Object { if ($_.From -eq $_.To) { "$($_.From)" } else { "$($_.From)-$($_.To)" } }) -join '、')
}

# Next day-sequence number from the names already in the day folder ("4 七组 77.prn" -> 5).
function Get-NextSequence([string[]]$names) {
    $max = 0
    foreach ($n in $names) { if ($n -match '^(\d+)\s') { $v = [int]$Matches[1]; if ($v -gt $max) { $max = $v } } }
    return $max + 1
}

# The group part of a group folder's name. People also name these folders after everything inside, like 丙8-10、18-20;
# the document must only list what is ticked, so those numbers are left out. 丙8-10、18-20 -> 丙, 红组6-8 -> 红组.
# Kept: 10组, dates (提前打12.27, 12-27 when no order folder has these numbers), long numbers, 2件 and the like.
# $folders: the order folders inside; when the name is nothing but numbers they tell the group.
function Get-GroupPart([string]$leaf, $folders) {
    $have = @{}; foreach ($f in $folders) { if ($null -ne $f.Number) { $have[[int]$f.Number] = $true } }
    $one = '\d{1,3}(?:\s*[-~～—–－至到]+\s*\d{1,3})?'
    $runs = '(?<date>20\d\d[-_.年/]\d{1,2}[-_.月/]\d{1,2}日?)|(?<![\dA-Za-z.年月(（第])(?:' + $one + ')(?:\s*[、，,;；+&和/\s]\s*(?:' + $one + '))*号?(?!\s*[\d组件张单个米批月年日)）]|[A-Za-z.])'
    $name = [regex]::Replace($leaf, $runs, {
        param($m)
        if ($m.Groups['date'].Success) { return $m.Value }
        # A lone 12-27 can be a date.
        if ($m.Value -match '^(\d{1,2})-(\d{1,2})号?$') {
            $a = [int]$Matches[1]; $b = [int]$Matches[2]
            if ($a -ge 1 -and $a -le 12 -and $b -ge 1 -and $b -le 31 -and $leaf.Substring(0, $m.Index) -match '(提前(打印|打)?\s*|^)$' -and -not ($have.ContainsKey($a) -or $have.ContainsKey($b))) { return $m.Value }
        }
        return ' '
    })
    $name = ($name -replace '\s+', ' ').Trim(' 、，,;；+&-~_'.ToCharArray())
    $name = $name -replace '(?<=组) (?=[^\s\d]{1,3}组)', '-'   # 九组-十组, as the report page reads it
    if ($name) { return $name }
    # Only numbers: the group as the order folders say it, GOFO-丙-18，... or GOFO-18，八组...
    $said = @($folders | ForEach-Object { Get-OrderGroup $_.Name } | Where-Object { $_ } | Select-Object -Unique)
    if ($said.Count -ge 1 -and $said.Count -le 4) { return ($said -join '-') }
    return $leaf
}

# Is this group printed ahead of its day? Looks at the group folder and the folders around it; the nearest one that has
# a date decides. The plugin calls every folder 提前打印12.27, also when it is laid out on the 27th, so a dated folder
# only counts while its day has not come. 提前打印 without a date always counts; a plain date folder of a later day too.
# Returns $null (no), '' (yes) or the day, 12.28, when it is not simply tomorrow.
function Get-EarlyPrint([string]$path, $folders, [DateTime]$today) {
    $have = @{}; foreach ($f in $folders) { if ($null -ne $f.Number) { $have[[int]$f.Number] = $true } }
    $leaf = $true
    $parts = @($path -split '[\\/]' | Where-Object { $_ }); [array]::Reverse($parts)
    foreach ($part in $parts) {
        $m = 0; $d = 0; $early = $part -match '提前'
        if ($part -match '^\s*(?:20\d\d\s*[.\-_年]\s*)?(\d{1,2})\s*[.\-_月]\s*(\d{1,2})\s*[日号]?\s*$' -or
            ($early -and $part -match '(?:^|[^\d.])(?:20\d\d\s*[.\-_年]\s*)?(\d{1,2})\s*[.月]\s*(\d{1,2})(?![\d.])')) { $m = [int]$Matches[1]; $d = [int]$Matches[2] }
        elseif ($part -match '提前(?:打印|打)?\s*(\d{1,2})[-_](\d{1,2})(?!\d)') {
            $m = [int]$Matches[1]; $d = [int]$Matches[2]
            if ($leaf -and ($have.ContainsKey($m) -or $have.ContainsKey($d))) { $m = 0 }   # 提前打印 8-10: folder numbers
        }
        if ($leaf -and -not $early -and ($have.ContainsKey($m) -or $have.ContainsKey($d)) -and $part -match '-') { $m = 0 }
        $leaf = $false
        if ($m -ge 1 -and $m -le 12 -and $d -ge 1 -and $d -le 31) {
            $day = $null   # the year in which that day is nearest
            foreach ($y in ($today.Year - 1), $today.Year, ($today.Year + 1)) {
                try { $t = New-Object DateTime $y, $m, $d } catch { continue }
                if ($null -eq $day -or [Math]::Abs(($t - $today.Date).TotalDays) -lt [Math]::Abs(($day - $today.Date).TotalDays)) { $day = $t }
            }
            if ($null -ne $day) {
                if ($day -le $today.Date) { return $null }
                return $(if ($day -eq $today.Date.AddDays(1)) { '' } else { "$m.$d" })
            }
        }
        if ($early) { return '' }
    }
    return $null
}

# One spelling for a group: 8组 -> 八组, 丙组 -> 丙.
function Get-GroupKey([string]$text) {
    $t = $text -replace '\s', ''
    if ($t -match '^([甲乙丙丁戊己庚辛壬癸])组?$') { return $Matches[1] }
    if ($t -match '^(\d{1,2})组$' -and [int]$Matches[1] -gt 0) {
        $n = [int]$Matches[1]; $c = '零一二三四五六七八九'; $s = ''
        if ($n -ge 20) { $s = [string]$c[[int][Math]::Floor($n / 10)] }
        if ($n -ge 10) { $s += '十' }
        if ($n % 10) { $s += $c[$n % 10] }
        return $s + '组'
    }
    return $t
}
# 一组, 二组 ... first, then 甲乙丙丁, then the others in the order they came. The report page sorts the same way.
function Get-GroupRank([string]$key) {
    $c = '零一二三四五六七八九'
    if ($key -match '^([一二三四五六七八九]?)(十?)([一二三四五六七八九]?)组$' -and $key -ne '组') {
        if (-not $Matches[2]) { return $c.IndexOf($Matches[1]) }
        return $(if ($Matches[1]) { $c.IndexOf($Matches[1]) } else { 1 }) * 10 + $(if ($Matches[3]) { $c.IndexOf($Matches[3]) } else { 0 })
    }
    if ($key.Length -eq 1 -and '甲乙丙丁戊己庚辛壬癸'.Contains($key)) { return 100 + '甲乙丙丁戊己庚辛壬癸'.IndexOf($key) }
    return 200
}
function Get-SortedKeys($keys) {
    $at = 0
    return @(foreach ($k in $keys) { [PSCustomObject]@{ Key = $k; Rank = (Get-GroupRank $k); At = $at++ } }) | Sort-Object Rank, At | ForEach-Object { $_.Key }
}

# Makes the group part of a name say the groups of the ticked orders: with 九组 and 十组 ticked, 九组 -> 九组-十组;
# with only 九组 ticked, 九组十组混合 -> 九组. A name that already says just these groups stays as it is.
# $says: what each ticked order says (Get-OrderGroup), '' when it says nothing; then the groups of the name stay too.
function Get-TickedPart([string]$part, [string[]]$says) {
    $label = @{}; $want = @()
    foreach ($t in $says) { if ($t) { $k = Get-GroupKey $t; if (-not $label.ContainsKey($k)) { $label[$k] = $t; $want += $k } } }
    if ($want.Count -eq 0) { return $part }
    $one = '(?:[一二三四五六七八九十百大小红橙黄绿青蓝紫白黑粉金银]{1,3}组|特殊组|(?<!\d)\d{1,2}组|[甲乙丙丁戊己庚辛壬癸]组?)'
    $have = @()
    foreach ($m in [regex]::Matches($part, $one)) { $k = Get-GroupKey $m.Value; if ($have -notcontains $k) { $have += $k }; $label[$k] = $m.Value }
    if ($have.Count -eq 0) {
        # A date, 补图 and the like. A date says nothing about the group; other words stay in front.
        if ($part -match '补') { return $part }
        $text = @(Get-SortedKeys $want | ForEach-Object { $label[$_] }) -join '-'
        if (-not $part -or $part -match '^(20\d\d\s*[.\-_年]\s*)?\d{1,2}\s*[.\-_月]\s*\d{1,2}\s*[日号]?$') { return $text }
        return "$part $text"
    }
    if (@($says | Where-Object { -not $_ }).Count) { foreach ($k in $have) { if ($want -notcontains $k) { $want += $k } } }
    if ($want.Count -eq $have.Count -and @($want | Where-Object { $have -notcontains $_ }).Count -eq 0) { return $part }
    $text = @(Get-SortedKeys $want | ForEach-Object { $label[$_] }) -join '-'
    $script:TickedFirst = $true
    $new = [regex]::Replace($part, "$one(?:[\s\-、，,;；+&和/]*$one)*(?:\s*(?:混合|混|拼))?", { if ($script:TickedFirst) { $script:TickedFirst = $false; return $text }; return ' ' })
    return ($new -replace '\s+', ' ').Trim()
}

# Group part with 提前打印 in front when it is printed ahead, the way the report page reads it. 提前 and its date in the
# folder's own name are taken out first, so they are neither said twice nor said on the day itself.
# $says: the groups of the ticked orders, see Get-TickedPart; left out = the folder's own name is used.
function Get-NameGroup([string]$path, $folders, [DateTime]$today, [string[]]$says = @()) {
    $early = Get-EarlyPrint $path $folders $today
    $leaf = Split-Path -Leaf $path
    if ($leaf -match '提前' -or $null -ne $early) {
        $have = @{}; foreach ($f in $folders) { if ($null -ne $f.Number) { $have[[int]$f.Number] = $true } }
        $leaf = [regex]::Replace($leaf, '(?:20\d\d\s*[.\-_年]\s*)?(?<![\d.])\d{1,2}\s*[.月]\s*\d{1,2}(?![\d.])\s*[日号]?', ' ')
        $leaf = [regex]::Replace($leaf, '提前(?:打印|打)?(?:\s*(\d{1,2})[-_](\d{1,2})(?!\d))?', {
            param($m)
            if ($m.Groups[1].Success -and ($have.ContainsKey([int]$m.Groups[1].Value) -or $have.ContainsKey([int]$m.Groups[2].Value))) { return ' ' + $m.Value.Substring($m.Groups[1].Index - $m.Index) }
            return ' '
        }).Trim()
    }
    $group = Get-TickedPart (Get-GroupPart $leaf $folders) $says
    if ($null -eq $early) { return $(if ($group) { $group } else { Split-Path -Leaf $path }) }
    return "提前打印$early $group".Trim()
}

function Get-SuggestedName([int]$sequence, [string]$groupName, [string]$rangeText) {
    return '{0} {1} {2}' -f $sequence, $groupName, $rangeText
}

# Numbers between the first and last selected folder that were not selected.
function Get-SkippedNumbers($all, [int[]]$selected) {
    if (-not $selected -or $selected.Count -eq 0) { return @() }
    $lo = ($selected | Measure-Object -Minimum).Minimum
    $hi = ($selected | Measure-Object -Maximum).Maximum
    return @($all | Where-Object { $null -ne $_.Number -and $_.Number -gt $lo -and $_.Number -lt $hi -and $selected -notcontains $_.Number } |
        ForEach-Object { $_.Number } | Sort-Object)
}

# ---------- PSD files that were only written in part ----------
# The PC went off or the disk was full while the PSD was saved: the file is there but empty or cut off, and 蒙泰 would
# leave the picture out or print half of it. The file says how long each of its parts is; the end must be there.
# A file that cannot be opened right now is not called bad.
if (-not ('MtPsd' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.IO;
using System.Threading.Tasks;
public static class MtPsd {
    static readonly ConcurrentDictionary<string, bool> known = new ConcurrentDictionary<string, bool>(StringComparer.OrdinalIgnoreCase);
    // For each path: true when the file is not whole. Read side by side, a network folder would be slow otherwise.
    public static bool[] Broken(string[] paths) {
        var r = new bool[paths.Length];
        Parallel.For(0, paths.Length, new ParallelOptions { MaxDegreeOfParallelism = 8 }, i => { r[i] = Broken(paths[i]); });
        return r;
    }
    static bool Broken(string path) {
        try {
            var f = new FileInfo(path); if (!f.Exists) return false;
            var key = path + "|" + f.Length + "|" + f.LastWriteTimeUtc.Ticks; bool b;
            if (known.TryGetValue(key, out b)) return b;
            if (f.Length == 0) b = true; else using (var s = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 4096)) b = !Whole(s);
            known[key] = b; return b;
        } catch { return false; }
    }
    static bool Whole(Stream s) {
        long all = s.Length; if (all < 26) return false;
        var h = Take(s, 26);
        if (h[0] != '8' || h[1] != 'B' || h[2] != 'P' || h[3] != 'S') return false;
        int v = h[5]; if (v != 1 && v != 2) return true;       // not a kind this code knows: no opinion
        long channels = Num(h, 12, 2), height = Num(h, 14, 4), width = Num(h, 18, 4), depth = Num(h, 22, 2);
        long at = 26;
        for (int part = 0; part < 3; part++) {                 // colours, resources, layers: each starts with its length
            int n = part == 2 && v == 2 ? 8 : 4;
            if (at + n > all) return false;
            s.Position = at; at += n + Num(Take(s, n), 0, n);
            if (at > all) return false;
        }
        if (at + 2 > all) return false;                        // the picture itself
        s.Position = at; long how = Num(Take(s, 2), 0, 2); at += 2;
        if (how == 0) return at + channels * height * ((width * depth + 7) / 8) <= all;
        if (how == 1) {
            int n = v == 2 ? 4 : 2; long rows = channels * height;
            if (rows <= 0 || rows > 20000000) return true;
            if (at + rows * n > all) return false;
            var t = Take(s, (int)(rows * n)); long sum = 0; for (int i = 0; i < t.Length; i += n) sum += Num(t, i, n);
            return at + rows * n + sum <= all;
        }
        return true;
    }
    static long Num(byte[] b, int at, int n) { long x = 0; for (int i = 0; i < n; i++) x = x << 8 | b[at + i]; return x; }
    static byte[] Take(Stream s, int n) { var b = new byte[n]; int k = 0, r; while (k < n && (r = s.Read(b, k, n - k)) > 0) k += r; if (k < n) throw new EndOfStreamException(); return b; }
}
'@
}
# Takes the bad ones out of the folders' PSD files and counts them as missing.
function Set-BrokenPsd($folders) {
    $all = @(foreach ($f in $folders) { $f.PsdFiles }); if (-not $all.Count) { return }
    $bad = [MtPsd]::Broken([string[]]$all); $at = 0
    foreach ($f in $folders) {
        $good = @(); $out = @(); foreach ($p in $f.PsdFiles) { if ($bad[$at++]) { $out += (Split-Path -Leaf $p) } else { $good += $p } }
        if (-not $out.Count) { continue }
        $stems = @($out | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_) })
        $f.PsdFiles = [string[]]$good; $f.PsdCount = $good.Count; $f.BrokenPsd = [string[]]$out
        $f.Leftover = [string[]]@($f.Leftover | Where-Object { $stems -notcontains [IO.Path]::GetFileNameWithoutExtension($_) })
        $f.MissingPsd = [string[]]@(@($f.MissingPsd) + @($out | ForEach-Object { "$_（没存完，是坏的，要重新转）" }))
        if ($f.Status -ne 'nonumber') { $f.Status = 'error' }
    }
}
# The check may be wrong about a file, so the person can lay such a folder out all the same, unless pictures are really missing.
function Test-OnlyBroken($f) { return ($f.BrokenPsd -and @($f.BrokenPsd).Count -eq @($f.MissingPsd).Count) }
function Get-BrokenLines($folders) {
    $folders = @($folders)
    $t = @($folders | Select-Object -First 12 | ForEach-Object { "$(Get-OrderTitle $_)`n    $(@($_.BrokenPsd | Select-Object -First 20) -join '、')$(if ($_.BrokenPsd.Count -gt 20) { " 等 $($_.BrokenPsd.Count) 张（双击那一行看全部）" })" }) -join "`n"
    if ($folders.Count -gt 12) { $t += "`n…共 $($folders.Count) 个" }
    return $t
}
function Use-BrokenPsd($f) {
    $f.PsdFiles = [string[]]@(@($f.PsdFiles) + @($f.BrokenPsd | ForEach-Object { [IO.Path]::Combine($f.Path, $_) }) | Where-Object { $_ } | Sort-Object { Split-Path -Leaf $_ } -Unique); $f.PsdCount = $f.PsdFiles.Count
    $f.MissingPsd = [string[]]@($f.BrokenPsd | ForEach-Object { "$_（像没存完，你选了照样排）" })
}

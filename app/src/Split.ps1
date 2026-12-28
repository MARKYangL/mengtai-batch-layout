# Divides the groups of a folder into parts of about the same size (第1份, 第2份 …), a group always whole. Dot-source after
# Sort.ps1 and Groups.ps1. Nothing is touched before Invoke-Split; moving, checking and undoing are in Sort.ps1.
# Size = the PSD files of the orders, because only those are laid out; leftover pictures and zips do not count. How long
# a print gets is only known after laying out.

$script:SplitMost = 8   # parts to choose from

if (-not ('MtSplit' -as [type])) {
Add-Type -TypeDefinition @'
#pragma warning disable
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;

public class MtSplit {
    // Of an order folder: bytes of its PSD files, bytes of its pictures, and how many pictures have no PSD.
    // The files lie right in it; a folder with the same order once more inside is looked through.
    public static long[] Measure(string dir) {
        var d = new DirectoryInfo(dir);
        var files = d.GetFiles();
        if (!Array.Exists(files, IsPsd)) { var all = d.GetFiles("*", SearchOption.AllDirectories); if (Array.Exists(all, IsPsd) || !Array.Exists(files, IsPicture)) files = all; }
        long psd = 0, pictures = 0, missing = 0;
        var stems = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var f in files) if (IsPsd(f)) { psd += f.Length; stems.Add(Path.GetFileNameWithoutExtension(f.Name)); }
        foreach (var f in files) if (IsPicture(f)) { pictures += f.Length; if (!stems.Contains(Path.GetFileNameWithoutExtension(f.Name))) missing++; }
        return new long[] { psd, pictures, missing };
    }
    static bool Is(FileInfo f, string e) { return string.Equals(f.Extension, e, StringComparison.OrdinalIgnoreCase); }
    static bool IsPsd(FileInfo f) { return Is(f, ".psd"); }
    static bool IsPicture(FileInfo f) { return Is(f, ".png") || Is(f, ".jpg") || Is(f, ".jpeg"); }

    // Which part each group goes to. at: the part a group is in already (0 ...), or -1. The sum of the squares is made as
    // small as possible: with one huge group the others are still spread evenly. All ways are tried, the largest groups
    // first; with very many groups the best one found in the given time is taken.
    public static int[] Divide(double[] size, int[] at, int parts, int milliseconds) {
        var s = new MtSplit { size = size, load = new double[parts], cur = (int[])at.Clone(), clock = Stopwatch.StartNew(), limit = milliseconds };
        var free = new List<int>();
        for (int i = 0; i < size.Length; i++) if (at[i] >= 0) s.load[at[i]] += size[i]; else free.Add(i);
        free.Sort((a, b) => size[a] != size[b] ? size[b].CompareTo(size[a]) : a.CompareTo(b));
        s.free = free.ToArray(); s.rest = new double[free.Count + 1];
        for (int i = free.Count - 1; i >= 0; i--) s.rest[i] = s.rest[i + 1] + size[free[i]];
        s.best = (int[])at.Clone(); s.least = double.MaxValue;
        s.Try(0);
        return s.best;
    }
    double[] size, load, rest; int[] cur, best, free; double least; Stopwatch clock; int limit, steps; bool late;

    void Try(int k) {
        if (late) return;
        if ((++steps & 1023) == 0 && least < double.MaxValue && clock.ElapsedMilliseconds > limit) { late = true; return; }
        if (k == free.Length) {
            double c = 0; foreach (var l in load) c += l * l;
            if (c < least) { least = c; best = (int[])cur.Clone(); }
            return;
        }
        if (Bound(rest[k]) >= least * (1 - 1e-9)) return;
        // The emptiest part first, so the very first way is already a good one. Parts with the same load are the same.
        var order = new int[load.Length]; for (int i = 0; i < order.Length; i++) order[i] = i;
        Array.Sort(order, (a, b) => load[a] != load[b] ? load[a].CompareTo(load[b]) : a.CompareTo(b));
        double w = size[free[k]], seen = -1;
        foreach (var p in order) {
            if (load[p] == seen) continue;
            double was = load[p]; seen = was;
            cur[free[k]] = p; load[p] = was + w;
            Try(k + 1);
            load[p] = was; cur[free[k]] = -1;
        }
    }
    // The least that can come out when the rest could be poured in like water.
    double Bound(double water) {
        var l = (double[])load.Clone(); Array.Sort(l);
        double sum = 0, c = 0; int n = 0;
        for (n = 0; n < l.Length; n++) { if (n > 0 && l[n] * n - sum >= water) break; sum += l[n]; }
        double level = (sum + water) / n;
        c = level * level * n; for (int i = n; i < l.Length; i++) c += l[i] * l[i];
        return c;
    }
}
'@
}

function Get-SizeText([double]$bytes) {
    if ($bytes -ge 1GB) { return "$([Math]::Round($bytes / 1GB, 2).ToString('0.##', [Globalization.CultureInfo]::InvariantCulture)) GB" }
    if ($bytes -ge 1MB) { return "$([Math]::Round($bytes / 1MB).ToString('0')) MB" }
    if ($bytes -gt 0) { return "$([Math]::Max(1, [Math]::Round($bytes / 1KB)).ToString('0')) KB" }
    return '0'
}

# ---------- what there is to divide ----------
# One group, with everything that belongs to it: Wholes (its group folder, 八组补单 …), Loose (single orders from the picked
# folder or a mix) and Home (the part it is in already, with HomeDir).
function Get-SplitGroup($plan, [string]$key, [string]$label) {
    foreach ($g in $plan.Groups) { if ($g.Key -eq $key) { return $g } }
    $g = [PSCustomObject]@{ Key = $key; Label = $label; On = $true; Psd = 0.0; Pictures = 0.0; Size = 0.0; Missing = 0; Orders = 0; Wholes = @(); Loose = @(); Home = 0; HomeDir = ''; Beside = ''; Part = 0; Moves = 0; Stuck = 0 }
    $plan.Groups += $g
    return $g
}
function Add-SplitSize($plan, $g, [string]$path) {
    $g.Orders++
    try { $m = [MtSplit]::Measure($path); $g.Psd += $m[0]; $g.Pictures += $m[1]; $g.Missing += $m[2] } catch { $plan.Closed += $path }
}
# The one group all orders of a folder say, or ''.
function Get-SaidKey($orders) {
    $k = @($orders | ForEach-Object { (Get-SortGroup $_.Name).Key } | Where-Object { $_ } | Select-Object -Unique)
    return @{ Key = $(if ($k.Count -eq 1) { $k[0] } else { '' }); Count = $k.Count }
}

# Reads the picked folder: group folders in it, orders lying loose (each goes with its group), mixes, parts made earlier.
# 丙 and 丁 are groups like the others here. $want: see Get-SortBase.
function Get-SplitPlan([string]$root, [string]$want = '') {
    $top = New-Object System.IO.DirectoryInfo $root
    $plan = @{ Root = $root; Base = $root; Out = $false; Ask = $false; Tail = ''; Groups = @(); Left = @(); Loose = @(); Closed = @(); Gone = @(); Parts = 0; From = 0; TooMany = $false; ByPictures = $false; Moves = @(); Count = 0 }
    if (Get-GroupFolderKey $top.Name) { return $plan }
    $script:GroupSeen = 0
    $own = Get-FolderParts $top; $last = Get-RecentJournal
    if ($script:GroupSeen -gt $script:GroupMaxFolders) { $plan.TooMany = $true; return $plan }
    $base = $top
    if ($own.Orders.Count) {
        $b = Get-SortBase $top $own.Others $want
        $base = $b.Dir; $plan.Base = $base.FullName; $plan.Out = $b.Out; $plan.Ask = $b.Ask
        if ($b.Out) { $plan.Gone += $root }
    }
    # Parts that are there: their groups stay where they are, later orders of the same group join them. On the desktop
    # 第1份 may be yesterday's, so there only the parts of a run that was cut off count, and new ones get another name.
    $going = $last.Parts -and $last.Root -eq $root -and @($last.Made | Where-Object { Test-Path -LiteralPath $_ }).Count
    $old = @(Get-SubFolders $base.FullName | Where-Object { Get-PartNumber $_.Name })
    if ($going) { $plan.Tail = $last.Tail; if (-not $last.Done) { $plan.From = $last.Parts } }
    elseif ($old.Count -and $plan.Out -and -not (Test-InDay $base)) { for ($i = 2; @($old | Where-Object { $_.Name.EndsWith("（$i）") }).Count; $i++) { }; $plan.Tail = "（$i）" }
    foreach ($p in $old) {
        if (($p.Name -replace '^第\d{1,2}份', '') -ne $plan.Tail) { continue }
        $n = Get-PartNumber $p.Name
        foreach ($c in Get-SubFolders $p.FullName) {
            try { $in = Get-FolderParts $c } catch { $plan.Closed += $c.FullName; continue }
            if (-not $in.Orders.Count) { continue }
            $named = Get-GroupFolderKey $c.Name; $key = $(if ($named) { $named } else { (Get-SaidKey $in.Orders).Key })
            $g = $(if ($key) { Get-SplitGroup $plan $key (Get-GroupLabel $key) } else { Get-SplitGroup $plan "\$($c.Name)" $c.Name })
            if (-not $g.Home) { $g.Home = $n }
            if ($g.Home -eq $n -and ($named -or -not $g.HomeDir)) { $g.HomeDir = $c.FullName; $g.Label = $c.Name }
            foreach ($o in $in.Orders) { Add-SplitSize $plan $g $o.FullName }
            $plan.Parts = [Math]::Max($plan.Parts, $n)
        }
    }
    $loose = @($own.Orders | ForEach-Object { @{ Dir = $_; In = $root } })
    foreach ($c in $own.Others) {
        if (-not $plan.Out -and (Get-PartNumber $c.Name)) { continue }
        try { $in = Get-FolderParts $c } catch { $plan.Closed += $c.FullName; continue }
        if (-not $in.Orders.Count) {
            $deep = @($in.Others | Where-Object { try { (Get-FolderParts $_).Orders.Count -gt 0 } catch { $false } }).Count
            $plan.Left += @{ Name = $c.Name; Path = $c.FullName; Why = $(if ($deep) { "里面还有 $deep 个组，要分就单独选它" } else { '里面没看到单' }) }
            continue
        }
        $key = Get-GroupFolderKey $c.Name; $said = Get-SaidKey $in.Orders
        if (-not $key -and $said.Count -gt 1) {   # a mix: every order goes with its group
            $loose += @($in.Orders | ForEach-Object { @{ Dir = $_; In = $c.FullName } }); $plan.Gone += $c.FullName
            continue
        }
        $main = [bool]$key; if (-not $key) { $key = $said.Key }
        $g = $(if ($key) { Get-SplitGroup $plan $key (Get-GroupLabel $key) } else { Get-SplitGroup $plan "\$($c.Name)" $c.Name })
        $stay = @()
        foreach ($o in $in.Orders) {
            $k = (Get-SortGroup $o.Name).Key
            if ($main -and $k -and $k -ne $key -and $k -notin '丙', '丁') { $loose += @{ Dir = $o; In = $c.FullName } } else { $stay += $o; Add-SplitSize $plan $g $o.FullName }
        }
        $g.Wholes += @{ Path = $c.FullName; Name = $c.Name; Main = $main; Orders = @($stay | ForEach-Object { @{ Path = $_.FullName; Name = $_.Name } }) }
    }
    foreach ($l in $loose) {
        $s = Get-SortGroup $l.Dir.Name
        if (-not $s.Key) { $plan.Left += @{ Name = $l.Dir.Name; Path = $l.Dir.FullName; Why = $s.Stay; Order = $true }; continue }
        $g = Get-SplitGroup $plan $s.Key (Get-GroupLabel $s.Key)
        $g.Loose += @{ Path = $l.Dir.FullName; Name = $l.Dir.Name }
        Add-SplitSize $plan $g $l.Dir.FullName
    }
    foreach ($g in $plan.Groups) { if (-not $g.HomeDir) { $w = @($g.Wholes | Where-Object { $_.Main }) + @(if ($g.Wholes.Count -and -not $g.Loose.Count) { $g.Wholes[0] }); if ($w.Count) { $g.Label = $w[0].Name } } }
    if ($own.Orders.Count) { $plan.Loose = @($top.GetFiles() | Where-Object { $script:FolderDust -notcontains $_.Name } | ForEach-Object { $_.FullName }) }
    # 12.28\八组 from before beside 12.28\混单 with more of 八组: said, not touched.
    if ($plan.Out) { foreach ($c in Get-SubFolders $base.FullName) { $k = Get-GroupFolderKey $c.Name; foreach ($g in $plan.Groups) { if ($k -and $g.Key -eq $k -and -not $g.Home -and -not $g.Beside) { $g.Beside = $c.Name } } } }
    $plan.ByPictures = -not @($plan.Groups | Where-Object { $_.Psd -gt 0 }).Count
    foreach ($g in $plan.Groups) { $g.Size = $(if ($plan.ByPictures) { $g.Pictures } else { $g.Psd }) }
    $plan.Groups = @($plan.Groups | Sort-Object @{ Expression = { Get-GroupRank $_.Key } }, @{ Expression = { $_.Label } })
    return $plan
}
# Is there anything to divide: two groups or more, and one of them not in a part yet.
function Test-CanSplit($plan) { return $plan.Groups.Count -ge 2 -and @($plan.Groups | Where-Object { $_.Wholes.Count -or $_.Loose.Count }).Count -gt 0 }
# How many parts can be chosen: never fewer than there are.
function Get-SplitChoices($plan) {
    $lo = [Math]::Max(2, $plan.Parts); $hi = [Math]::Max($lo, [Math]::Min($script:SplitMost, $plan.Groups.Count))
    return @($lo..$hi)
}

# ---------- the parts ----------
# Gives every ticked group its part (Part, 0 = stays) and lists the moves. A group of which something is left to move
# into the part it is in already goes there, whatever is chosen.
function Set-SplitParts($plan, [int]$count) {
    $plan.Count = $count
    $in = @($plan.Groups | Where-Object { $_.On -or $_.Home })
    foreach ($g in $plan.Groups) { $g.Part = 0; $g.Moves = 0; $g.Stuck = 0 }
    $plan.Moves = @(); $plan.Stuck = @()
    if ($in.Count) {
        # In whole KB, so that equal is equal; an empty group still counts as something.
        $sizes = [double[]]@($in | ForEach-Object { [Math]::Max(1, [Math]::Ceiling($_.Size / 1KB)) })
        $got = [MtSplit]::Divide($sizes, [int[]]@($in | ForEach-Object { $_.Home - 1 }), $count, 600)
        # The first group is in the first part, and so on; parts that are there keep their number.
        $name = @{}; foreach ($g in $in) { if ($g.Home) { $name[$g.Home - 1] = $g.Home } }
        $free = New-Object System.Collections.Generic.Queue[int]; 1..$count | Where-Object { $name.Values -notcontains $_ } | ForEach-Object { $free.Enqueue($_) }
        for ($i = 0; $i -lt $in.Count; $i++) { if (-not $name.ContainsKey($got[$i])) { $name[$got[$i]] = $free.Dequeue() }; $in[$i].Part = $name[$got[$i]] }
    }
    # Single orders first, then the group folders with them in it: if one order cannot be moved, its group stays together
    # with the rest, and if a group folder cannot be moved, the whole group is still in one place.
    $one = @(); $whole = @(); $taken = @{}
    foreach ($g in $in) {
        if (-not $g.On) { continue }
        $part = Join-Path $plan.Base "第$($g.Part)份$($plan.Tail)"; $orders = @($g.Loose); $folders = @()
        if ($g.HomeDir) { $to = $g.HomeDir; foreach ($w in $g.Wholes) { $orders += $w.Orders } }
        else {
            $folders = @($g.Wholes); $main = @($folders | Where-Object { $_.Main })
            $to = $(if ($main.Count) { $main[0].Path } else { Join-Path $part (Get-GroupLabel $g.Key) })
        }
        foreach ($o in $orders) {
            $m = @{ From = $o.Path; To = Join-Path $to $o.Name; Group = $g }
            if ($taken.ContainsKey($m.To) -or (Test-Path -LiteralPath $m.To)) { $g.Stuck++; $plan.Stuck += @{ Name = $o.Name; Path = $o.Path; Why = "「$(Split-Path -Leaf $to)」里已经有同名的"; Order = $true } }
            else { $taken[$m.To] = $true; $one += $m; $g.Moves++ }
        }
        foreach ($w in $folders) {
            $m = @{ From = $w.Path; To = Join-Path $part $w.Name; Whole = $true; Group = $g }
            if ($taken.ContainsKey($m.To) -or (Test-Path -LiteralPath $m.To)) { $g.Stuck++; $plan.Stuck += @{ Name = $w.Name; Path = $w.Path; Why = "「$(Split-Path -Leaf $part)」里已经有同名的" } }
            else { $taken[$m.To] = $true; $whole += $m; $g.Moves++ }
        }
    }
    $plan.Moves = @($one) + @($whole)
}
# Each part: Number, Size, Orders, Groups.
function Get-SplitParts($plan) {
    foreach ($n in 1..$plan.Count) {
        $g = @($plan.Groups | Where-Object { $_.Part -eq $n }); $size = 0.0; $orders = 0
        foreach ($x in $g) { $size += $x.Size; $orders += $x.Orders }
        [PSCustomObject]@{ Number = $n; Name = "第$($n)份$($plan.Tail)"; Size = $size; Orders = $orders; Groups = $g }
    }
}
# How even it is. Text for the line on top, Uneven = why it cannot be more even, or ''.
function Get-SplitBalance($plan) {
    $parts = @(Get-SplitParts $plan); $all = ($parts | Measure-Object Size -Sum).Sum; $most = ($parts | Measure-Object Size -Maximum).Maximum; $least = ($parts | Measure-Object Size -Minimum).Minimum
    $r = @{ Text = "分成 $($plan.Count) 份，每份大约 $(Get-SizeText ($all / $plan.Count))"; Uneven = '' }
    if ($most - $least -gt 0) { $r.Text = "分成 $($plan.Count) 份，最多的和最少的差 $(Get-SizeText ($most - $least))" }
    if ($all -gt 0 -and $most - $least -gt 0.15 * $all / $plan.Count) {
        $big = @($plan.Groups | Where-Object { $_.Part } | Sort-Object Size -Descending)[0]
        $r.Uneven = $(if ($big.Size -gt 1.05 * $all / $plan.Count) { "「$($big.Label)」一个组就有 $(Get-SizeText $big.Size)，比平均每份的 $(Get-SizeText ($all / $plan.Count)) 还多，不拆组只能分成这样。" } else { '不拆组的话，最匀就是这样。' })
    }
    return $r
}

# Moves everything as listed. $onStep gets the group and the result ('' or a reason) after each move.
function Invoke-Split($plan, [scriptblock]$onStep) {
    $moves = $plan.Moves; $gone = @($plan.Gone)
    # A second wave (八组 again) went into the part its group is in: its folder is empty now.
    foreach ($g in $plan.Groups) { if ($g.On -and $g.HomeDir) { $gone += @($g.Wholes | ForEach-Object { $_.Path }) } }
    $from = @{}; foreach ($m in $moves) { if (-not $m.Whole) { $from[(Split-Path -Parent $m.From)] = $true } }
    $gone = @($gone | Where-Object { $from.ContainsKey($_) })
    $plain = @($moves | ForEach-Object { @{ From = $_.From; To = $_.To; Whole = [bool]$_.Whole } })
    # With its own copy of the variables: the code that calls it has a $moves and an $onStep too.
    $tell = { param($n, $why) if ($onStep) { & $onStep $moves[$n].Group $why $n } }.GetNewClosure()
    return Invoke-SortMoves $plan.Root $plain $gone $tell $plan.Count $plan.Tail
}

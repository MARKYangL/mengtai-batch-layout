# The whole folder of a day (提前打印12.28) with one folder per group in it: finds the groups, says which orders a ticked
# group stands for, and names a document that holds orders of several groups. Dot-source after Scan.ps1, Laid.ps1 and
# Sort.ps1. Reads only: nothing is moved or copied.
# Order numbers repeat between groups (红组 1, 九组 1), so here an order is always meant by its path, never by its number.

$script:GroupMaxFolders = 1500   # more than this: a whole disk, not the folder of a day

# The number an order folder carries, as Get-GofoFolders reads it.
function Test-OrderNumber([string]$name) { return (($name -split '[，,]', 2)[0] -match '-(\d+)\s*$') }

# What lies directly in a folder: Orders, Others, and Count = orders with a number (only those can be laid out).
function Get-FolderParts($dir) {
    $orders = @(); $others = @()
    foreach ($s in Get-SubFolders $dir.FullName) {
        $script:GroupSeen++
        if ($script:GroupSeen -gt $script:GroupMaxFolders) { break }
        $is = $false; try { $is = Test-OrderFolder $s } catch { }
        if ($is) { $orders += $s } else { $others += $s }
    }
    return @{ Dir = $dir; Orders = $orders; Others = $others; Count = @($orders | Where-Object { Test-OrderNumber $_.Name }).Count }
}
# Looks at one folder and the folders in it. Kind: group (orders in it), deep (group folders in it), none, closed.
function Get-FolderKind($dir) {
    try {
        $p = Get-FolderParts $dir
        if ($p.Count) { return @{ Kind = 'group'; Dir = $dir; Orders = $p.Count } }
        $in = @(foreach ($o in $p.Others) { try { $q = Get-FolderParts $o; if ($q.Count) { @{ Kind = 'group'; Dir = $o; Orders = $q.Count } } } catch { } })
        return @{ Kind = $(if ($in.Count) { 'deep' } else { 'none' }); Dir = $dir; Groups = $in }
    } catch { return @{ Kind = 'closed'; Dir = $dir } }
}
# How many orders a folder holds that stands in the list as an order without a number and without pictures (晚上补的\GOFO-8).
function Get-NestedOrders([string]$path) {
    $k = Get-FolderKind (New-Object System.IO.DirectoryInfo $path); $n = 0
    if ($k.Kind -eq 'group') { return $k.Orders }
    if ($k.Kind -eq 'deep') { foreach ($g in $k.Groups) { $n += $g.Orders } }
    return $n
}
function New-Group($dir, [string]$label, [bool]$loose = $false) {
    return [PSCustomObject]@{ IsGroup = $true; Path = $dir.FullName; Label = $label; Key = Get-GroupFolderKey $dir.Name; Loose = $loose; Open = $false }
}
function Get-SortedGroups($groups) {
    return @($groups | Sort-Object @{ Expression = { Split-Path -Parent $_.Path } }, @{ Expression = { if ($_.Key) { Get-GroupRank $_.Key } else { 999 } } }, @{ Expression = { $_.Label } })
}
function Test-DayName([string]$name) {
    return $name -match '(?:^|[^\d.])\d{1,2}\s*[.月]\s*\d{1,2}(?![\d.])' -or $name -match '^\s*(20\d\d[-_])?\d{1,2}[-_]\d{1,2}\s*$' -or $name -match '提前(?:打印|打)?\s*\d{1,2}[-_]\d{1,2}(?!\d)'
}

# Groups: the group folders in $root, empty = a folder with orders in it, to be listed as always (one group, or several
# mixed by hand). Left: what lies beside the groups and is not listed, with the reason. Days: several days in one folder,
# one has to be picked.
function Find-OrderGroups([string]$root) {
    $script:GroupSeen = 0
    $r = @{ Root = $root; Groups = @(); Left = @(); Days = @(); TooMany = $false }
    $top = New-Object System.IO.DirectoryInfo $root
    $own = Get-FolderParts $top
    $kids = @($own.Others | ForEach-Object { Get-FolderKind $_ })
    if ($script:GroupSeen -gt $script:GroupMaxFolders) { $r.TooMany = $true }
    $groups = @($kids | Where-Object { $_.Kind -eq 'group' }); $deep = @($kids | Where-Object { $_.Kind -eq 'deep' })
    if ($own.Orders.Count -and ((Get-GroupFolderKey $top.Name) -or -not @($groups | Where-Object { Get-GroupFolderKey $_.Dir.Name }).Count)) {
        return $r
    }
    if ($groups.Count) {
        $r.Groups = @(Get-SortedGroups @($groups | ForEach-Object { New-Group $_.Dir $_.Dir.Name }))
        $r.Left += @($deep | ForEach-Object { @{ Name = $_.Dir.Name; Path = $_.Dir.FullName; Why = "里面还有 $($_.Groups.Count) 个组，要排就单独选它" } })
    } elseif ($deep.Count) {
        $days = @($deep | Where-Object { Test-DayName $_.Dir.Name })
        if ($days.Count -gt 1) { $r.Days = @($days | ForEach-Object { $_.Dir.Name }); return $r }
        $r.Groups = @(Get-SortedGroups @(foreach ($k in $deep) { foreach ($g in $k.Groups) { New-Group $g.Dir "$($k.Dir.Name)\$($g.Dir.Name)" } }))
    } else { return $r }
    if ($own.Orders.Count) { $r.Groups += New-Group $top '没放进组的单' $true }
    $r.Left += @($kids | Where-Object { $_.Kind -eq 'closed' } | ForEach-Object { @{ Name = $_.Dir.Name; Path = $_.Dir.FullName; Why = '打不开，没看里面' } })
    $none = @($kids | Where-Object { $_.Kind -eq 'none' })
    if ($none.Count -gt 5) { $r.Left += @{ Name = "另外 $($none.Count) 个文件夹"; Path = (@($none | ForEach-Object { $_.Dir.Name }) -join "`n"); Why = '里面没看到单' } }
    else { $r.Left += @($none | ForEach-Object { @{ Name = $_.Dir.Name; Path = $_.Dir.FullName; Why = '里面没看到单' } }) }
    return $r
}

# Every order of every group, group after group, each one as Get-GofoFolders gives it. Group: where it belongs.
# Wanted: its group is ticked. (Whether the order itself is ticked also depends on whether it was laid out before.)
function Get-GroupOrders($found) {
    $known = @{}; foreach ($g in $found.Groups) { $known[$g.Path] = $true }
    foreach ($g in $found.Groups) {
        foreach ($f in Get-GofoFolders $g.Path) {
            if ($g.Loose -and -not (Test-OrderFolder (New-Object System.IO.DirectoryInfo $f.Path))) { continue }   # the groups themselves, and what is in Left
            $f | Add-Member -NotePropertyName Group -NotePropertyValue $g
            $f | Add-Member -NotePropertyName Wanted -NotePropertyValue $false
            $f
        }
    }
}

# ---------- ticks ----------
# Whether an order is ticked when nobody has touched its own tick. $twin: the order with the same pieces, or $null.
# In one folder the first of two copies stands for both. In another group it only does when it is laid out too.
function Test-GroupTick($f, $twin, [bool]$twinTicked) {
    if (-not $f.Wanted) { return $false }
    if (Test-LaidTick $f.Status $f.LaidKind) { return $true }
    if ($f.LaidKind -ne 'twin' -or $f.Status -notin 'ok', 'warn' -or $null -eq $twin -or $twin.Group.Label -eq $f.Group.Label) { return $false }
    # With copies another machine has laid out, the twin can stand further down and gets its tick only after this one (Join-OtherStates).
    return -not ($twinTicked -or $twin.LaidKind -in 'done', 'sent' -or ($script:OtherCopies -and $script:OtherCopies[$f.Path] -and $twin.Wanted -and -not $twin.Touched -and (Test-LaidTick $twin.Status $twin.LaidKind)))
}

# What the row of a group says about its orders ($rows).
function Get-GroupState($rows) {
    $rows = @($rows); $s = @{ Tick = 'off'; Text = ''; Status = 'ok'; Psd = 0; Leftover = 0; Missing = 0; Ticked = 0; Count = $rows.Count }
    $laid = 0; $free = 0; $bad = 0; $none = 0; $look = 0
    foreach ($r in $rows) {
        $f = $r.Tag; $on = $r.Cells['pick'].Value -eq $true
        $s.Psd += $f.PsdCount; $s.Leftover += @($f.Leftover).Count; $s.Missing += @($f.MissingPsd).Count
        if ($on) { $s.Ticked++; if ($f.LaidKind -and $f.LaidKind -ne 'none') { $look++ } }
        elseif ($f.Status -eq 'nonumber') { $none++ }
        elseif ($f.Status -in 'error', 'empty') { $bad++ }
        elseif ($f.SentNow -or $f.LaidKind -in 'done', 'sent') { $laid++ }
        elseif ($f.LaidKind -ne 'twin') { $free++ }
        if ($f.Status -in 'error', 'empty') { $s.Status = 'error' }
        elseif ($s.Status -ne 'error' -and $f.Status -eq 'nonumber') { $s.Status = 'nonumber' }
        elseif ($s.Status -eq 'ok' -and $f.Status -eq 'warn') { $s.Status = 'warn' }
    }
    if ($s.Ticked) { $s.Tick = $(if ($free) { 'part' } else { 'on' }) }
    if ($laid -and $laid -eq $rows.Count) { $s.Text = '都排过了'; return $s }
    $t = @()
    if ($s.Ticked) { $t += "勾了 $($s.Ticked) 个" }
    if ($bad) { $t += "缺 PSD $bad 个" }
    if ($laid) { $t += "排过 $laid 个" }
    if ($look) { $t += "$look 个要看一下" }
    if ($none) { $t += "没编号排不了 $none 个" }
    $s.Text = $t -join '，'
    return $s
}

# ---------- the order of a run ----------
# The rows in the order they go into Mengtai: by number, whatever group they belong to (八组 8, 九组 9, 十组 10, 八组 18),
# small ones first, so that no group waits for its pictures until another one is done. The same number: as in the list.
function Get-LayRows($rows) {
    $i = 0
    $all = @(foreach ($r in $rows) { $i++; [PSCustomObject]@{ Row = $r; At = $i; Number = $(if ($null -eq $r.Tag.Number) { [int]::MaxValue } else { [int]$r.Tag.Number }) } })
    return @($all | Sort-Object Number, At | ForEach-Object { $_.Row })
}

# ---------- names ----------
# The group an order counts for in a name: what its own name says, else the name of the folder it lies in.
function Get-SaidGroup($f) {
    $g = Get-OrderGroup $f.Name; if ($g) { return $g }
    $leaf = Split-Path -Leaf (Split-Path -Parent $f.Path)
    $k = Get-GroupFolderKey $leaf; if ($k) { return $k }
    return Get-GroupPart $leaf @()
}

# 提前打印 九组-十组 9-30 for the picked orders. $orders: all orders of the list. Orders of one group folder: the very name
# they get when that folder is picked. Of several: the name of a folder with just these groups, beside the group folders.
function Get-GroupedName([string]$root, $orders, $picks, [DateTime]$today) {
    $picks = @($picks); if ($picks.Count -eq 0) { return '' }
    $dirs = @($picks | ForEach-Object { Split-Path -Parent $_.Path } | Select-Object -Unique)
    $here = @{}; foreach ($d in $dirs) { $here[$d] = $true }
    # Picked orders that are no longer in the list (already in the open document) count as well.
    $listed = @{}; foreach ($f in $orders) { $listed[$f.Path] = $true }
    $all = @(@($orders | Where-Object { $here.ContainsKey((Split-Path -Parent $_.Path)) }) + @($picks | Where-Object { -not $listed.ContainsKey($_.Path) }))
    if ($dirs.Count -eq 1) {
        $says = [string[]]@($picks | ForEach-Object { Get-OrderGroup $_.Name } | Select-Object -Unique)
        $nums = @($all | Where-Object { $null -ne $_.Number } | ForEach-Object { $_.Number })
        return "$(Get-NameGroup $dirs[0] $all $today $says) $(Get-RangeText $nums @($picks | ForEach-Object { $_.Number }) $all)"
    }
    $label = @{}; $keys = @()
    foreach ($f in $picks) { $g = Get-SaidGroup $f; $k = Get-GroupKey $g; if (-not $label.ContainsKey($k)) { $label[$k] = $g; $keys += $k } }
    $text = @(Get-SortedKeys $keys | ForEach-Object { $label[$_] }) -join '-'
    $above = @($dirs | ForEach-Object { if ($_ -eq $root) { $root } else { Split-Path -Parent $_ } } | Select-Object -Unique)
    $name = Get-NameGroup (Join-Path $(if ($above.Count -eq 1) { $above[0] } else { $root }) $text) $all $today
    $on = @{}; foreach ($f in $picks) { $on[$f.Path] = $true }
    return "$name $(Get-RangeOf @($all | Where-Object { $null -ne $_.Number } | ForEach-Object { @{ Number = [int]$_.Number; Group = Get-GroupKey (Get-SaidGroup $_); On = $on.ContainsKey($_.Path) } }))"
}

# Numbers between the first and the last picked one of each group that were not picked: 八组 18；红组 3
function Get-GroupedSkips($orders, $picks) {
    $t = foreach ($g in @($picks | ForEach-Object { $_.Group.Label } | Select-Object -Unique)) {
        $n = @(Get-SkippedNumbers @($orders | Where-Object { $_.Group.Label -eq $g }) @($picks | Where-Object { $_.Group.Label -eq $g } | ForEach-Object { $_.Number }))
        if ($n.Count) { "$g $($n -join ', ')" }
    }
    return (@($t) -join '；')
}

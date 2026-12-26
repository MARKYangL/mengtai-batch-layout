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

# Selected numbers written as runs over the folder order, e.g. 18-28、58-78. $all = every folder number in order.
function Get-RangeText([int[]]$all, [int[]]$selected) {
    $order = @($all | Sort-Object -Unique)
    $sel = @{}; foreach ($n in $selected) { $sel[$n] = $true }
    $parts = New-Object System.Collections.Generic.List[string]
    $runStart = $null; $runEnd = $null
    foreach ($n in $order) {
        if ($sel.ContainsKey($n)) {
            if ($null -eq $runStart) { $runStart = $n }
            $runEnd = $n
        } elseif ($null -ne $runStart) {
            $parts.Add($(if ($runStart -eq $runEnd) { "$runStart" } else { "$runStart-$runEnd" }))
            $runStart = $null
        }
    }
    if ($null -ne $runStart) { $parts.Add($(if ($runStart -eq $runEnd) { "$runStart" } else { "$runStart-$runEnd" })) }
    return ($parts -join '、')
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
    $said = @($folders | ForEach-Object {
        if ($_.Name -match '-([甲乙丙丁戊己庚辛壬癸])-\d') { $Matches[1] }
        elseif ($_.Name -match '[，,]\s*([一二三四五六七八九十百大小红橙黄绿青蓝紫白黑粉金银甲乙丙丁特殊]{1,3}组|\d{1,2}组)') { $Matches[1] }
    } | Select-Object -Unique)
    if ($said.Count -eq 1) { return $said[0] }
    return $leaf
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

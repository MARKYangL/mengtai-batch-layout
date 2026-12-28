. (Join-Path $PSScriptRoot '..\src\Scan.ps1')
. (Join-Path $PSScriptRoot '..\src\Laid.ps1')
. (Join-Path $PSScriptRoot '..\src\Sort.ps1')
. (Join-Path $PSScriptRoot '..\src\Groups.ps1')
. (Join-Path $PSScriptRoot '..\src\Split.ps1')

function Write-DataFile([string]$name, [string]$text) {
    if ($script:FullDisk) { throw '磁盘空间不足' }
    [void][System.IO.Directory]::CreateDirectory($script:DataDir); [System.IO.File]::WriteAllText((Join-Path $script:DataDir $name), $text)
}
# A folder with orders in it: path in the folder -> KB of PSD.
$script:World = 0
function New-Day($orders, [string]$leaf = '提前打印12.28') {
    $script:World++; $script:FullDisk = $false; $script:DataDir = Join-Path $TestDrive "data$($script:World)"
    $root = Join-Path (Join-Path $TestDrive "s$($script:World)") $leaf; [void][System.IO.Directory]::CreateDirectory($root)
    foreach ($o in $orders.Keys) { New-Order (Join-Path $root $o) $orders[$o] }
    return $root
}
function New-Order([string]$dir, [int]$kb) {
    [void][System.IO.Directory]::CreateDirectory((Join-Path $dir '小图'))
    [System.IO.File]::WriteAllBytes((Join-Path $dir '1_左.psd'), (New-Object byte[] ($kb * 1024)))
    [System.IO.File]::WriteAllText((Join-Path $dir '1_左.png'), $dir); [System.IO.File]::WriteAllText((Join-Path $dir '小图\a.png'), 'small')
}
# Every file under a folder with its size and, for the small ones, its text; the order of folders above an order left out.
function Get-Files([string]$root) {
    return (@([System.IO.Directory]::GetFiles($root, '*', 'AllDirectories') | ForEach-Object {
        $p = $_.Substring($root.Length + 1) -split '\\'; $i = 0; while ($i -lt $p.Count - 1 -and $p[$i] -notmatch '[，,]|补单$') { $i++ }
        $f = New-Object System.IO.FileInfo $_; "$($p[$i..($p.Count - 1)] -join '\')|$($f.Length)|$(if ($f.Length -lt 900) { [System.IO.File]::ReadAllText($_) })" } | Sort-Object) -join "`n")
}
function Get-Tree([string]$root) { return (@([System.IO.Directory]::GetDirectories($root, '*', 'AllDirectories') | ForEach-Object { $_.Substring($root.Length + 1) } | Where-Object { $_ -notmatch '小图' } | Sort-Object) -join '|') }
function Get-Dirs([string]$dir) { return (@([System.IO.Directory]::GetDirectories($dir) | ForEach-Object { Split-Path -Leaf $_ } | Sort-Object) -join '|') }
function Sorted($a) { return (@($a | Sort-Object) -join '|') }
function Get-Ready([string]$root, [int]$n, [string]$want = '') { $p = Get-SplitPlan $root $want; Set-SplitParts $p $n; return $p }
# 八组 九组+红组
function Get-Said($plan) { return (@(Get-SplitParts $plan | ForEach-Object { @($_.Groups | ForEach-Object { $_.Label }) -join '+' }) -join ' ') }
$day = [ordered]@{ '八组\GOFO-8，八组-1' = 300; '八组\GOFO-18，八组-2' = 100; '九组\GOFO-9，九组-1' = 200; '红组\CBS-1，红组-1' = 150; '丙\GOFO-丙-8，混款' = 50 }

Describe '怎么分最匀' {
    function Div([double[]]$s, [int]$n) { $g = [MtSplit]::Divide($s, [int[]]@($s | ForEach-Object { -1 }), $n, 2000); $l = New-Object 'double[]' $n; for ($i = 0; $i -lt $s.Count; $i++) { $l[$g[$i]] += $s[$i] }; return @($l | Sort-Object) -join ' ' }
    It '找得到正好一样多的分法' { Div @(8, 7, 6, 5, 4) 2 | Should Be '15 15'; Div @(5, 5, 4, 3, 3) 2 | Should Be '10 10'; Div @(9, 8, 7, 6, 5, 4, 3, 2, 1) 3 | Should Be '15 15 15' }
    It '一个组特别大：它自己一份，别的照样匀' { Div @(100, 10, 9, 8, 7, 6) 3 | Should Be '19 21 100' }
    It '组数和份数一样：每份一个' { Div @(5, 1, 1) 3 | Should Be '1 1 5' }
    It '和一个个试出来的一样好（200 次）' {
        $rnd = New-Object Random 3
        foreach ($k in 1..200) {
            $n = 2 + $rnd.Next(2); $s = [double[]]@(1..(3 + $rnd.Next(4)) | ForEach-Object { $rnd.Next(1, 60) }); $least = [double]::MaxValue
            for ($w = 0; $w -lt [Math]::Pow($n, $s.Count); $w++) { $l = New-Object 'double[]' $n; $x = $w; foreach ($v in $s) { $l[$x % $n] += $v; $x = [Math]::Floor($x / $n) }; $c = 0; foreach ($v in $l) { $c += $v * $v }; if ($c -lt $least) { $least = $c } }
            $c = 0; foreach ($v in (Div $s $n) -split ' ') { $c += [double]$v * [double]$v }; $c | Should Be $least
        }
    }
    It '40 个组分 8 份：不会卡住' { $rnd = New-Object Random 5; $t = [Diagnostics.Stopwatch]::StartNew(); [void][MtSplit]::Divide([double[]]@(1..40 | ForEach-Object { $rnd.Next(1000, 9000000) }), [int[]]@(1..40 | ForEach-Object { -1 }), 8, 600); $t.ElapsedMilliseconds -lt 3000 | Should Be $true }
}

Describe '均分预览' {
    It '组都分好的总文件夹：整个组分，丙也算一个组' {
        $r = New-Day $day; $p = Get-Ready $r 2; Test-CanSplit $p | Should Be $true
        Get-Said $p | Should Be '八组 九组+丙+红组'; @(Get-SplitParts $p | ForEach-Object { $_.Size / 1KB }) -join ' ' | Should Be '400 400'
        @($p.Moves | ForEach-Object { $_.To.Substring($r.Length + 1) }) -join ' ' | Should Be '第1份\八组 第2份\九组 第2份\丙 第2份\红组'; (Get-SplitBalance $p).Uneven | Should Be ''
        Get-SplitChoices $p | Should Be @(2, 3, 4)
    }
    It '大小只算 PSD：图片、压缩包再大也不算' {
        $r = New-Day $day; [System.IO.File]::WriteAllBytes((Join-Path $r '红组\CBS-1，红组-1\1_左.png'), (New-Object byte[] 900000)); [System.IO.File]::WriteAllBytes((Join-Path $r '红组\全部.zip'), (New-Object byte[] 900000))
        Get-Said (Get-Ready $r 2) | Should Be '八组 九组+丙+红组'
    }
    It '有图还没转成 PSD：数出来；一张 PSD 都没有就按图片算' {
        $r = New-Day $day; [System.IO.File]::WriteAllText((Join-Path $r '红组\CBS-1，红组-1\2_右.png'), 'x'); $p = Get-Ready $r 2; @($p.Groups | Where-Object { $_.Label -eq '红组' })[0].Missing | Should Be 1; $p.ByPictures | Should Be $false
        Get-ChildItem -LiteralPath $r -Recurse -Filter *.psd | ForEach-Object { [System.IO.File]::Delete($_.FullName) }
        $p = Get-Ready $r 2; $p.ByPictures | Should Be $true; $p.Groups[0].Size -gt 0 | Should Be $true
    }
    It '一个组特别大：照实说分不匀' { $d = [ordered]@{ '八组\GOFO-8，八组-1' = 900; '九组\GOFO-9，九组-1' = 100; '红组\CBS-1，红组-1' = 80 }; $p = Get-Ready (New-Day $d) 2; Get-Said $p | Should Be '八组 九组+红组'; (Get-SplitBalance $p).Uneven | Should Match '「八组」一个组就有 900 KB' }
    It '去掉勾的组不分' {
        $r = New-Day $day; $p = Get-SplitPlan $r; @($p.Groups | Where-Object { $_.Label -eq '丙' })[0].On = $false; Set-SplitParts $p 2
        Get-Said $p | Should Be '八组 九组+红组'; $x = Invoke-Split $p $null; Get-Dirs $r | Should Be (Sorted '丙', '第1份', '第2份')
    }
    It '只有一个组、只选了一个组文件夹：没法分' { Test-CanSplit (Get-SplitPlan (New-Day ([ordered]@{ '八组\GOFO-8，八组-1' = 3; '八组\GOFO-18，八组-2' = 3 }))) | Should Be $false; Test-CanSplit (Get-SplitPlan (Join-Path (New-Day $day) '八组')) | Should Be $false }
    It '大小写成看得懂的' { "$(Get-SizeText 0) $(Get-SizeText 10) $(Get-SizeText 5242880) $(Get-SizeText 1610612736)" | Should Be '0 1 KB 5 MB 1.5 GB' }
}

Describe '均分以后' {
    It '整个组挪过去，一个文件不少；撤回和原来一样' {
        $r = New-Day $day; [System.IO.File]::WriteAllText((Join-Path $r '八组\清单.txt'), 'x'); $before = Get-Files $r; $tree = Get-Tree $r
        $x = Invoke-Split (Get-Ready $r 2) $null; $x.Moved.Count | Should Be 4; $x.Same | Should Be $x.Files; $x.Files | Should Be 16
        Get-Dirs $r | Should Be '第1份|第2份'; Get-Dirs (Join-Path $r '第2份') | Should Be (Sorted '九组', '红组', '丙'); Test-Path -LiteralPath (Join-Path $r '第1份\八组\清单.txt') | Should Be $true; Get-Files $r | Should Be $before
        [void](Undo-Sort $null); Get-Tree $r | Should Be $tree; Get-Files $r | Should Be $before; Get-SortUndo | Should Be $null
    }
    It '混在一起的：直接分成几份放到外面，混合文件夹删掉，撤回放回去' {
        $r = New-Day ([ordered]@{ 'GOFO-8，八组-1' = 300; 'GOFO-18，八组-2' = 100; 'GOFO-9，九组-1' = 200; 'CBS-1，红组-1' = 150; 'GOFO-丙-8，混款' = 50 }) '早上的文件'; $up = Split-Path -Parent $r; $before = Get-Files $up; $tree = Get-Tree $up
        $p = Get-Ready $r 2; $p.Out | Should Be $true; $x = Invoke-Split $p $null
        Get-Dirs $up | Should Be '第1份|第2份'; Get-Dirs (Join-Path $up '第1份\八组') | Should Be (Sorted 'GOFO-8，八组-1', 'GOFO-18，八组-2'); Get-Dirs (Join-Path $up '第2份') | Should Be (Sorted '九组', '红组', '丙组'); $x.Gone.Count | Should Be 1; Get-Files $up | Should Be $before
        [void](Undo-Sort $null); Get-Tree $up | Should Be $tree; Get-Files $up | Should Be $before
    }
    It '旁边已经有一个八组：说出来，不动它' {
        $r = New-Day ([ordered]@{ 'GOFO-28，八组-3' = 3; 'GOFO-9，九组-1' = 2 }) '12.28\早上的文件'; New-Order (Join-Path (Split-Path -Parent $r) '8组\GOFO-8，八组-1') 5
        $p = Get-Ready $r 2; $p.Out | Should Be $true; $p.Groups[0].Beside | Should Be '8组'; $p.Groups[1].Beside | Should Be ''; [void](Invoke-Split $p $null); Get-Dirs (Join-Path (Split-Path -Parent $r) '8组') | Should Be 'GOFO-8，八组-1'
    }
    It '桌面上还有昨天的 第1份：不混进去，另起名字' {
        $r = New-Day ([ordered]@{ 'GOFO-8，八组-1' = 3; 'GOFO-9，九组-1' = 2 }) '早上的文件'; $up = Split-Path -Parent $r; New-Order (Join-Path $up '第1份\八组\GOFO-8，八组-9') 5
        [void](Invoke-Split (Get-Ready $r 2) $null); Get-Dirs $up | Should Be (Sorted '第1份', '第1份（2）', '第2份（2）'); Get-Dirs (Join-Path $up '第1份\八组') | Should Be 'GOFO-8，八组-9'
    }
    It '有的分好了有的散着，八组里混进了红组：同一个组还是在一份里' {
        $r = New-Day ([ordered]@{ '八组\GOFO-8，八组-1' = 300; '八组\CBS-2，红组-2' = 10; '红组\CBS-1，红组-1' = 150; 'GOFO-28，八组-3' = 20; 'GOFO-9，九组-1' = 200; '八组补单\GOFO-48，八组-5' = 5; '混的\GOFO-19，九组-2' = 5; '混的\CBS-3，红组-3' = 5 }); $before = Get-Files $r; $tree = Get-Tree $r
        $p = Get-Ready $r 2; Get-Said $p | Should Be '八组 九组+红组'; $x = Invoke-Split $p $null; $x.Left.Count | Should Be 0; $x.Same | Should Be $x.Files
        Get-Dirs $r | Should Be '第1份|第2份'; Get-Dirs (Join-Path $r '第1份') | Should Be (Sorted '八组', '八组补单'); Get-Dirs (Join-Path $r '第1份\八组') | Should Be (Sorted 'GOFO-8，八组-1', 'GOFO-28，八组-3')
        Get-Dirs (Join-Path $r '第2份\红组') | Should Be 'CBS-1，红组-1|CBS-2，红组-2|CBS-3，红组-3'; Get-Files $r | Should Be $before
        (Undo-Sort $null).Left.Count | Should Be 0; Get-Tree $r | Should Be $tree; Get-Files $r | Should Be $before
    }
    It '第二波八组来了：进它原来那一份，新的组放到少的那份，别的不动' {
        $r = New-Day $day; [void](Invoke-Split (Get-Ready $r 2) $null)
        New-Order (Join-Path $r '八组\GOFO-38，八组-3') 80; New-Order (Join-Path $r '白组\CBS-9，白组-1') 60; $before = Get-Files $r
        $p = Get-Ready $r 2; Get-Said $p | Should Be '八组 九组+丙+白组+红组'; $p.Moves.Count | Should Be 2; $x = Invoke-Split $p $null
        Get-Dirs $r | Should Be '第1份|第2份'; Get-Dirs (Join-Path $r '第1份\八组') | Should Be (Sorted 'GOFO-8，八组-1', 'GOFO-18，八组-2', 'GOFO-38，八组-3'); Get-Files $r | Should Be $before
        Test-CanSplit (Get-SplitPlan $r) | Should Be $false
        [void](Undo-Sort $null); Get-Dirs $r | Should Be (Sorted @('第1份', '第2份', '八组', '白组')); Get-Dirs (Join-Path $r '八组') | Should Be 'GOFO-38，八组-3'; Get-Files $r | Should Be $before   # only the second wave
    }
    It '有一个组挪不动：整个组留在原处，不会一半一半；弄好再点一次就进原来那份' {
        $r = New-Day $day; New-Order (Join-Path $r 'CBS-2，红组-2') 5; $bad = Join-Path $r '红组\CBS-1，红组-1\3.psd.crdownload'; [System.IO.File]::WriteAllText($bad, 'a')
        $x = Invoke-Split (Get-Ready $r 2) $null; $x.Left.Count | Should Be 1; $x.Left[0].Why | Should Match '还没下载完'; Get-Dirs (Join-Path $r '红组') | Should Be 'CBS-1，红组-1|CBS-2，红组-2'
        [System.IO.File]::Delete($bad); $x = Invoke-Split (Get-Ready $r 2) $null; $x.Left.Count | Should Be 0; Get-Dirs $r | Should Be '第1份|第2份'
        [void](Undo-Sort $null); Get-Dirs $r | Should Be (Sorted @('八组', '九组', '红组', '丙', 'CBS-2，红组-2'))
    }
    It '分到一半断了：一个不少，再点一次接着分，撤回全部放回' {
        $d = [ordered]@{ '八组\GOFO-8，八组-1' = 300; '九组\GOFO-9，九组-1' = 200; '红组\CBS-1，红组-1' = 150; '白组\CBS-5，白组-1' = 90; 'CBS-2，红组-2' = 5; '丙\GOFO-丙-8，混款' = 50 }
        foreach ($stop in 0..5) {
            $r = New-Day $d; $before = Get-Files $r; $tree = Get-Tree $r; $script:At = 0
            try { [void](Invoke-Split (Get-Ready $r 3) { if ($script:At++ -eq $stop) { throw 'power' } }) } catch { }
            Get-Files $r | Should Be $before; (Read-SortJournal).Done | Should Be $false
            $p = Get-SplitPlan $r; if (Test-CanSplit $p) { $p.From -in 0, 3 | Should Be $true; Set-SplitParts $p 3; (Invoke-Split $p $null).Left.Count | Should Be 0 }
            Get-Dirs $r | Should Be '第1份|第2份|第3份'; Get-Files $r | Should Be $before; @([System.IO.Directory]::GetDirectories($r, '红组', 'AllDirectories')).Count | Should Be 1
            (Undo-Sort $null).Left.Count | Should Be 0; Get-Tree $r | Should Be $tree; Get-Files $r | Should Be $before
        }
    }
    It '磁盘满了，记录写不下：一个都不动' { $r = New-Day $day; $tree = Get-Tree $r; $p = Get-Ready $r 2; $script:FullDisk = $true; { Invoke-Split $p $null } | Should Throw; $script:FullDisk = $false; Get-Tree $r | Should Be $tree }
    It '预览以后才冒出同名的：不覆盖' { $r = New-Day $day; $p = Get-Ready $r 2; New-Order (Join-Path $r '第1份\八组\GOFO-8，八组-1') 1; $x = Invoke-Split $p $null; $x.Left.Count | Should Be 1; (New-Object System.IO.FileInfo (Join-Path $r '第1份\八组\GOFO-8，八组-1\1_左.psd')).Length | Should Be 1024; Test-Path -LiteralPath (Join-Path $r '八组\GOFO-18，八组-2') | Should Be $true }
    It '分好的一份能直接拿来排版，文档名照旧' {
        $r = New-Day $day; [void](Invoke-Split (Get-Ready $r 2) $null)
        @((Find-OrderGroups (Join-Path $r '第2份')).Groups | ForEach-Object { $_.Label }) -join ' ' | Should Be '九组 丙 红组'; @((Find-OrderGroups $r).Groups).Count | Should Be 4
        $o = @(Get-GroupOrders (Find-OrderGroups (Join-Path $r '第2份')) | Where-Object { $_.Name -match '九组|红组' })
        Get-GroupedName (Join-Path $r '第2份') $o $o ([DateTime]'2026-12-27') | Should Be '提前打印 九组-红组 1、9'
    }
    It '排过的记号跟着单走' {
        $r = New-Day $day; New-Order (Join-Path $r 'CBS-2，红组-2') 5; [void](Invoke-Split (Get-Ready $r 2) $null); $map = Get-MovedPaths
        (Get-FormerPaths $map (Join-Path $r '第1份\八组\GOFO-8，八组-1')) -join '|' | Should Be (Join-Path $r '八组\GOFO-8，八组-1')
        @(Get-FormerPaths $map (Join-Path $r '第2份\红组\CBS-2，红组-2')) -contains (Join-Path $r 'CBS-2，红组-2') | Should Be $true
    }
    It '随便混 25 次：同一个组只在一份里，分完、撤回都一个不少' {
        $rnd = New-Object Random 11
        foreach ($k in 1..25) {
            $d = [ordered]@{}; $i = 0
            foreach ($x in 1..(5 + $rnd.Next(9))) { $i++; $g = @('八组', '九组', '10组', '红组', '白组', '特殊组')[$rnd.Next(6)]; $d["$(@('', '', "$g\", "$g\", '混的\', '八组\', "$($g)补单\")[$rnd.Next(7)])GOFO-$i，$g-$($rnd.Next(100000, 999999))"] = 1 + $rnd.Next(90) }
            $r = New-Day $d @('提前打印12.28', '早上的文件')[$rnd.Next(2)]; $up = Split-Path -Parent $r; $before = Get-Files $up; $tree = Get-Tree $up
            $p = Get-SplitPlan $r; if (-not (Test-CanSplit $p)) { continue }
            Set-SplitParts $p (2 + $rnd.Next([Math]::Min(3, $p.Groups.Count - 1))); $x = Invoke-Split $p $null; $x.Left.Count | Should Be 0; $x.Same | Should Be $x.Files; Get-Files $up | Should Be $before
            $where = @{}; foreach ($o in [System.IO.Directory]::GetDirectories($up, 'GOFO-*', 'AllDirectories')) { if ($o -match '\\(第\d份)\\.*，(\d*.组|特殊组)-') { $where["$($Matches[2]) $($Matches[1])"] = $true } else { throw "没进哪一份：$o" } }
            @($where.Keys | ForEach-Object { ($_ -split ' ')[0] } | Group-Object | Where-Object { $_.Count -gt 1 }).Count | Should Be 0
            [void](Undo-Sort $null); Get-Tree $up | Should Be $tree; Get-Files $up | Should Be $before
        }
    }
}

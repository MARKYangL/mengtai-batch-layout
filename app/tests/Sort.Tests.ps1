. (Join-Path $PSScriptRoot '..\src\Scan.ps1')
. (Join-Path $PSScriptRoot '..\src\Laid.ps1')
. (Join-Path $PSScriptRoot '..\src\Sort.ps1')
. (Join-Path $PSScriptRoot '..\src\Groups.ps1')

function Write-DataFile([string]$name, [string]$text) {
    if ($script:FullDisk) { throw '磁盘空间不足' }
    [void][System.IO.Directory]::CreateDirectory($script:DataDir); [System.IO.File]::WriteAllText((Join-Path $script:DataDir $name), $text)
}
# A folder with order folders, each with a few pictures, a sub folder and a hidden file. Returns its path. Named after a
# day it stays and the groups go into it; any other name (早上的文件) and they go beside it.
$script:World = 0
function New-Mix([string[]]$orders, [string]$leaf = '12.27') {
    $script:World++; $script:FullDisk = $false; $script:DataDir = Join-Path $TestDrive 'data'
    if (Test-Path -LiteralPath $script:DataDir) { Remove-Item -LiteralPath $script:DataDir -Recurse -Force }
    $root = Join-Path (Join-Path $TestDrive "w$($script:World)") $leaf
    [void][System.IO.Directory]::CreateDirectory($root)
    foreach ($o in $orders) { New-Order (Join-Path $root $o) }
    return $root
}
function New-Order([string]$dir, [int]$n = 3) {
    [void][System.IO.Directory]::CreateDirectory((Join-Path $dir '小图'))
    [void][System.IO.Directory]::CreateDirectory((Join-Path $dir '空的'))
    1..$n | ForEach-Object { [System.IO.File]::WriteAllText((Join-Path $dir "$($_)_L_D26122700000$($_)_左.psd"), ('x' * ($_ * 7 + $dir.Length))) }
    [System.IO.File]::WriteAllText((Join-Path $dir '小图\a.png'), 'small')
    $h = Join-Path $dir '备注.txt'; [System.IO.File]::WriteAllText($h, $dir); [System.IO.File]::SetAttributes($h, 'Hidden')
}
# Everything below a folder: path (order folder and inside), size and text; without the group folders in between.
function Get-Content2([string]$root) {
    return (@([System.IO.Directory]::GetFiles($root, '*', 'AllDirectories') | ForEach-Object {
        $p = $_.Substring($root.Length + 1) -split '\\'; $i = 0; while ($i -lt $p.Count - 1 -and -not ($p[$i] -match '[，,]|补单|认不')) { $i++ }
        "$($p[$i..($p.Count - 1)] -join '\')|$([System.IO.File]::ReadAllText($_))" } | Sort-Object) -join "`n")
}
function Get-Dirs([string]$dir) { return (@([System.IO.Directory]::GetDirectories($dir) | ForEach-Object { Split-Path -Leaf $_ } | Sort-Object) -join '|') }
function Invoke-Plan([string]$root) { return Invoke-Sort (Get-SortPlan $root) $null }

Describe '订单文件夹是哪个组' {
    foreach ($c in @(
        @('GOFO-18，八组多件-2件-026941【某某仓库】', '八组'), @('GOFO-9, 九组多件-2件', '九组'), @('GOFO-2，红组白T-222222【某某仓库】', '红组'), @('CBS-68，白组XS001双面-L-123456【某某仓库】', '白组'),
        @('CBS-51，红组', '红组'), @('GOFO-47，特殊组8008双面-混码', '特殊组'), @('甲-1，大组1001多件', '大组'), @('CBS-6，双面大组1001', '大组'), @('GOFO-11，十一组', '十一组'), @('GOFO-60，10组多件', '十组'), @('GOFO-8，8组单件', '八组'), @('CBS-9，小组1001', '小组'),
        @('八组补单', '八组'))) {
        It "$($c[0]) -> $($c[1])" { $g = Get-SortGroup $c[0]; $g.Key | Should Be $c[1]; $g.Stay | Should Be '' }
    }
    foreach ($n in 'GOFO-丙-8，混款单正-924835', 'CBS-丁-7，童装单正混款-732160【某某仓库】', 'GOFO-丙-12，八组混款', 'GOFO-5，丙组单件') { It "$n：丙丁不用分" { (Get-SortGroup $n).Stay | Should Be '丙、丁不用分' } }
    foreach ($n in '补单', 'GOFO-7，单正1001', 'GOFO-7，混款1001组', 'GOFO-3，组合装', 'GOFO-3，三组合一', 'GOFO-甲-3，混款') { It "$n：没写是哪个组" { $g = Get-SortGroup $n; $g.Key | Should Be ''; $g.Stay | Should Be '名字里没写是哪个组' } }
    It '写了两个组：认不准' { (Get-SortGroup 'GOFO-9，九组十组拼单').Stay | Should Match '认不准' }
}

Describe '分到哪' {
    It '混在一起的：各进各的组，丙丁、认不出的不动' {
        $r = New-Mix @('GOFO-18，八组多件-111111', 'GOFO-9，九组多件-222222', 'CBS-1，红组-333333', 'CBS-68，白组-444444', 'GOFO-丙-8，混款-555555', 'CBS-丁-7，童装-666666', '补单')
        $before = Get-Content2 $r
        $x = Invoke-Plan $r
        Get-Dirs $r | Should Be ((@('CBS-丁-7，童装-666666', 'GOFO-丙-8，混款-555555', '补单', '八组', '九组', '红组', '白组') | Sort-Object) -join '|')
        Get-Dirs (Join-Path $r '八组') | Should Be 'GOFO-18，八组多件-111111'
        $x.Moved.Count | Should Be 4; $x.Left.Count | Should Be 0; @($x.Lost | Where-Object { $_ }).Count | Should Be 0; $x.Files | Should Be 35; $x.Same | Should Be 35
        Get-Content2 $r | Should Be $before
        Test-Path -LiteralPath (Join-Path $r '八组\GOFO-18，八组多件-111111\空的') | Should Be $true
    }
    It '只有一个组：不动' { $r = New-Mix @('GOFO-18，八组-1', 'GOFO-28，八组-2'); @((Get-SortPlan $r).Items | Where-Object { $_.To }).Count | Should Be 0 }
    It '只有丙丁：不动' { $r = New-Mix @('GOFO-丙-8，混款', 'CBS-丁-1，混款'); @((Get-SortPlan $r).Items | Where-Object { $_.To }).Count | Should Be 0 }
    It '丙和八组混着：只把八组拿出来' { $r = New-Mix @('GOFO-丙-8，混款', 'GOFO-18，八组'); [void](Invoke-Plan $r); Get-Dirs $r | Should Be ((@('GOFO-丙-8，混款', '八组') | Sort-Object) -join '|') }
    It '选当天文件夹：分好的组不动，只分混着的那个' {
        $r = New-Mix @() '12.27'
        foreach ($o in '八组\GOFO-18，八组-1', '丙\GOFO-丙-8，混款', '混的\GOFO-9，九组-1', '混的\CBS-1，红组-1') { New-Order (Join-Path $r $o) }
        $p = Get-SortPlan $r
        (@($p.Items | Where-Object { $_.To } | ForEach-Object { $_.To.Substring($r.Length + 1) }) -join '|') | Should Be '红组\CBS-1，红组-1|九组\GOFO-9，九组-1'
        [void](Invoke-Sort $p $null)
        Test-Path -LiteralPath (Join-Path $r '混的') | Should Be $false
        Get-Dirs (Join-Path $r '八组') | Should Be 'GOFO-18，八组-1'
        Get-Dirs (Join-Path $r '丙') | Should Be 'GOFO-丙-8，混款'
    }
    It '八组文件夹里混进红组：八组的不动，红组放到旁边的红组' {
        $r = New-Mix @('GOFO-18，八组-1', 'CBS-1，红组-1') '八组'
        New-Order (Join-Path (Split-Path -Parent $r) '红组\CBS-2，红组-2')
        [void](Invoke-Plan $r)
        Get-Dirs $r | Should Be 'GOFO-18，八组-1'
        Get-Dirs (Join-Path (Split-Path -Parent $r) '红组') | Should Be 'CBS-1，红组-1|CBS-2，红组-2'
    }
    It '已经有写成 8组 的文件夹：放进去，不另外新建' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1'); New-Order (Join-Path $r '8组\GOFO-28，八组-2')
        [void](Invoke-Plan $r); Get-Dirs $r | Should Be ((@('8组', '九组') | Sort-Object) -join '|')
    }
    It '里面套了一层同名文件夹的订单：整个挪，不拆开' {
        $r = New-Mix @('GOFO-9，九组-1'); New-Order (Join-Path $r 'GOFO-18，八组-1\GOFO-18，八组-1')
        [void](Invoke-Plan $r); Test-Path -LiteralPath (Join-Path $r '八组\GOFO-18，八组-1\GOFO-18，八组-1\小图\a.png') | Should Be $true
    }
    It '散放的文件、压缩包留在原处，列出来' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1'); foreach ($n in 'GOFO-28，八组-3.zip', '说明.txt', 'desktop.ini') { [System.IO.File]::WriteAllText((Join-Path $r $n), 'a') }
        $p = Get-SortPlan $r; (@($p.Loose | ForEach-Object { Split-Path -Leaf $_ } | Sort-Object) -join '|') | Should Be ((@('GOFO-28，八组-3.zip', '说明.txt') | Sort-Object) -join '|')
        [void](Invoke-Sort $p $null); [System.IO.Directory]::GetFiles($r).Count | Should Be 3
    }
    It '文件夹太多（选成了整个桌面）：说出来，不分' { $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1'); 1..401 | ForEach-Object { [void][System.IO.Directory]::CreateDirectory((Join-Path $r "x$_")) }; (Get-SortPlan $r).TooMany | Should Be $true }
    It '分好以后再点一次：没有要分的' { $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1', 'GOFO-丙-8，混款'); [void](Invoke-Plan $r); @((Get-SortPlan $r).Items | Where-Object { $_.To }).Count | Should Be 0 }
}

Describe '一个都不能漏' {
    It '那边已经有同名的：两个都原样留着' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1'); New-Order (Join-Path $r '八组\GOFO-18，八组-1') 1
        $p = Get-SortPlan $r
        @($p.Items | Where-Object { $_.Name -like '*八组*' -and $_.Why -match '同名' -and -not $_.To }).Count | Should Be 1
        [void](Invoke-Sort $p $null)
        @([System.IO.Directory]::GetFiles((Join-Path $r 'GOFO-18，八组-1'))).Count | Should Be 4
        @([System.IO.Directory]::GetFiles((Join-Path $r '八组\GOFO-18，八组-1'))).Count | Should Be 2
    }
    It '两个地方来的同名订单：第二个不动' {
        $r = New-Mix @() '12.27'; foreach ($o in '八组\CBS-1，红组-1', '九组\CBS-1，红组-1', '八组\GOFO-18，八组-1', '九组\GOFO-9，九组-1') { New-Order (Join-Path $r $o) }
        $x = Invoke-Plan $r; $x.Moved.Count | Should Be 1; @([System.IO.Directory]::GetDirectories($r, 'CBS-1*', 'AllDirectories')).Count | Should Be 2
    }
    It '预览以后才冒出同名的：不覆盖' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1'); $p = Get-SortPlan $r; New-Order (Join-Path $r '八组\GOFO-18，八组-1') 1
        $x = Invoke-Sort $p $null; $x.Left.Count | Should Be 1; $x.Left[0].Why | Should Match '同名'
        @([System.IO.Directory]::GetFiles((Join-Path $r '八组\GOFO-18，八组-1'))).Count | Should Be 2
    }
    # Windows refuses to rename a folder while a file in it is open; Wine does not, there a file in the way stands in for it.
    It '有一个挪不动（文件正开着）：它整个留在原处，别的照样分，关掉后再分一次' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1', 'CBS-1，红组-1'); $before = Get-Content2 $r
        $probe = Join-Path $TestDrive "probe$($script:World)"; [void][System.IO.Directory]::CreateDirectory($probe); $f = [System.IO.File]::Open("$probe\a", 'Create', 'ReadWrite', 'Read')
        $locks = $false; try { [System.IO.Directory]::Move($probe, "$probe-2") } catch { $locks = $true } finally { $f.Dispose() }
        $p = Get-SortPlan $r
        if ($locks) { $f = [System.IO.File]::Open((Join-Path $r 'GOFO-9，九组-1\1_L_D261227000001_左.psd'), 'Open', 'Read', 'Read') } else { [System.IO.File]::WriteAllText((Join-Path $r '九组'), '') }
        try { $x = Invoke-Sort $p $null } finally { if ($locks) { $f.Dispose() } else { [System.IO.File]::Delete((Join-Path $r '九组')) } }
        $x.Moved.Count | Should Be 2; $x.Left.Count | Should Be 1; $x.Left[0].Why | Should Match '没动'; @($x.Lost | Where-Object { $_ }).Count | Should Be 0
        Test-Path -LiteralPath (Join-Path $r '九组') | Should Be $false   # the empty group folder is taken away again
        Get-Content2 $r | Should Be $before
        (Invoke-Plan $r).Moved.Count | Should Be 1; Get-Content2 $r | Should Be $before
        (Undo-Sort $null).Moved.Count | Should Be 3; Get-Dirs $r | Should Be ((@('GOFO-18，八组-1', 'GOFO-9，九组-1', 'CBS-1，红组-1') | Sort-Object) -join '|'); Get-Content2 $r | Should Be $before
    }
    It '分到一半断了：做完的在新地方，没做的在原处，一个不少；再点一次接着分，撤回能全部放回' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-28，八组-2', 'GOFO-9，九组-1', 'GOFO-19，九组-2'); $before = Get-Content2 $r
        foreach ($stop in 0..2) {
            try { [void](Invoke-Sort (Get-SortPlan $r) { param($n) if ($n -eq $stop) { throw 'power' } }) } catch { }
            Get-Content2 $r | Should Be $before
            @([System.IO.Directory]::GetDirectories($r, 'GOFO-*', 'AllDirectories')).Count | Should Be 4
            (Read-SortJournal).Done | Should Be $false
            if ($stop -eq 1) { [void](Undo-Sort $null); Get-Dirs $r | Should Be ((@('GOFO-18，八组-1', 'GOFO-28，八组-2', 'GOFO-9，九组-1', 'GOFO-19，九组-2') | Sort-Object) -join '|') }
        }
        [void](Invoke-Plan $r); Get-Dirs $r | Should Be ((@('八组', '九组') | Sort-Object) -join '|'); Get-Content2 $r | Should Be $before
        [void](Undo-Sort $null); Get-Dirs $r | Should Be ((@('GOFO-18，八组-1', 'GOFO-28，八组-2', 'GOFO-9，九组-1', 'GOFO-19，九组-2') | Sort-Object) -join '|'); Get-Content2 $r | Should Be $before
        Get-SortUndo | Should Be $null
    }
    It '磁盘满了，记录写不下：一个都不动' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1'); $p = Get-SortPlan $r; $script:FullDisk = $true
        { Invoke-Sort $p $null } | Should Throw; $script:FullDisk = $false
        Get-Dirs $r | Should Be ((@('GOFO-18，八组-1', 'GOFO-9，九组-1') | Sort-Object) -join '|')
    }
    It '还没下载完的：不动' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1'); [System.IO.File]::WriteAllText((Join-Path $r 'GOFO-18，八组-1\5.psd.baiduyun.p.downloading'), 'a')
        $x = Invoke-Plan $r; $x.Left[0].Why | Should Match '还没下载完'; $x.Moved.Count | Should Be 1
    }
    It '放过去路径会太长：不动' {
        $r = New-Mix @('GOFO-9，九组-1'); $d = Join-Path $r 'GOFO-18，八组-1'
        while ($d.Length -lt 200) { $d = Join-Path $d ('a' * [Math]::Min(60, 230 - $d.Length)) }
        [void][System.IO.Directory]::CreateDirectory($d); $f = "$d\"; $n = 'a' * (258 - $f.Length - 4) + '.psd'; [System.IO.File]::WriteAllText("$f$n", 'a')
        "$f$n".Length | Should Be 258
        $x = Invoke-Plan $r; @($x.Left | Where-Object { $_.Why -match '太长' }).Count | Should Be 1; Test-Path -LiteralPath "$f$n" | Should Be $true
    }
    It '有文件不见了：核对时说出是哪个' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1')
        $x = Invoke-Sort (Get-SortPlan $r) { param($n) if ($n -eq 1) { [System.IO.File]::Delete((Join-Path $r '八组\GOFO-18，八组-1\小图\a.png')); [System.IO.File]::AppendAllText((Join-Path $r '九组\GOFO-9，九组-1\1_L_D261227000001_左.psd'), 'more') } }
        (@($x.Lost) -join "`n") | Should Match '少了：.*八组.*a\.png'; (@($x.Lost) -join "`n") | Should Match '大小变了：.*九组'
    }
    It '一次分两个混着的文件夹：两边的文件都核对到' {
        $r = New-Mix @() '12.27'; foreach ($o in '混一\GOFO-18，八组-1', '混一\GOFO-9，九组-1', '混二\GOFO-28，八组-2', '混二\CBS-1，红组-1') { New-Order (Join-Path $r $o) }
        $x = Invoke-Sort (Get-SortPlan $r) { param($n) if ($n -eq 3) { Get-ChildItem -LiteralPath $r -Recurse -Filter 'a.png' | ForEach-Object { [System.IO.File]::Delete($_.FullName) } } }
        $x.Files | Should Be 20; @($x.Lost).Count | Should Be 4
        [void](Undo-Sort $null); Read-SortJournal | Should Be $null
    }
    It '撤回时原处又有了同名的：不覆盖，留在组里' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1'); [void](Invoke-Plan $r); New-Order (Join-Path $r 'GOFO-18，八组-1') 1
        $x = Undo-Sort $null; $x.Moved.Count | Should Be 1; Test-Path -LiteralPath (Join-Path $r '八组\GOFO-18，八组-1') | Should Be $true
    }
    It '组文件夹里后来放了别的东西：撤回后不删' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1'); [void](Invoke-Plan $r); [System.IO.File]::WriteAllText((Join-Path $r '八组\我的.txt'), 'a')
        [void](Undo-Sort $null); Test-Path -LiteralPath (Join-Path $r '八组\我的.txt') | Should Be $true; Test-Path -LiteralPath (Join-Path $r '九组') | Should Be $false
    }
    It '特别的名字（方括号、单引号、空格）也照样' {
        $r = New-Mix @("GOFO-18，八组 [急] 'A' & (1)-1", 'GOFO-9，九组-1'); $before = Get-Content2 $r; (Invoke-Plan $r).Moved.Count | Should Be 2; Get-Content2 $r | Should Be $before
    }
    It '随便混 25 次：分完、撤回，内容都和原来一样' {
        $rnd = New-Object Random 7
        foreach ($k in 1..25) {
            $names = 1..(3 + $rnd.Next(8)) | ForEach-Object { "$(@('GOFO', 'CBS')[$rnd.Next(2)])-$(@('', '', '', '丙-', '丁-')[$rnd.Next(5)])$_，$(@('八组', '九组', '10组', '红组白T', '白组', '特殊组', '大组1001', '混款')[$rnd.Next(8)])-$($rnd.Next(100000, 999999))" }
            $r = New-Mix $names; $before = Get-Content2 $r; $dirs = Get-Dirs $r
            $x = Invoke-Plan $r; $x.Left.Count | Should Be 0; $x.Same | Should Be $x.Files; Get-Content2 $r | Should Be $before
            [void](Undo-Sort $null); Get-Dirs $r | Should Be $dirs; Get-Content2 $r | Should Be $before
        }
    }
}

Describe '分到混合文件夹外面' {
    function Get-Up([string]$r) { return Split-Path -Parent $r }
    It '组放到旁边，丙丁各进自己的文件夹，空了的混合文件夹删掉；撤回全部放回去' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1', 'GOFO-丙-8，混款-1', 'CBS-丁-7，童装-1') '早上的文件'; $up = Get-Up $r; $before = Get-Content2 $up; $names = Get-Dirs $r
        [System.IO.File]::WriteAllText((Join-Path $r 'desktop.ini'), 'x'); [System.IO.File]::SetAttributes((Join-Path $r 'desktop.ini'), 'Hidden, System'); (New-Object System.IO.DirectoryInfo $r).Attributes = 'Directory, ReadOnly'
        $p = Get-SortPlan $r; $p.Out | Should Be $true; $p.Ask | Should Be $false; @($p.Gone) -join '|' | Should Be $r
        $x = Invoke-Sort $p $null
        Get-Dirs $up | Should Be ((@('八组', '九组', '丙组', '丁组') | Sort-Object) -join '|'); @($x.Gone) -join '|' | Should Be $r; $x.Same | Should Be $x.Files
        Get-Content2 $up | Should Be $before
        [void](Undo-Sort $null); Get-Dirs $up | Should Be '早上的文件'; Get-Dirs $r | Should Be $names; Get-Content2 $up | Should Be $before
    }
    It '里面还有认不出的单、散放的文件：混合文件夹留着，说出还剩什么' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1', '补单') '早上的文件'; [System.IO.File]::WriteAllText((Join-Path $r '说明.txt'), 'a')
        $x = Invoke-Plan $r; $x.Gone.Count | Should Be 0; $x.Kept[0].Why | Should Match '补单'; $x.Kept[0].Why | Should Match '说明\.txt'
        Get-Dirs $r | Should Be '补单'; Test-Path -LiteralPath (Join-Path $r '说明.txt') | Should Be $true
    }
    It '隐藏的文件也算没空：不删' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1') '早上的文件'; $h = Join-Path $r '记录.xlsx'; [System.IO.File]::WriteAllText($h, 'a'); [System.IO.File]::SetAttributes($h, 'Hidden')
        (Invoke-Plan $r).Kept[0].Why | Should Match '记录'; Test-Path -LiteralPath $h | Should Be $true
    }
    It '旁边已经有八组（前一波）：放进去，原来的不动；同名的留下，混合文件夹也留着' {
        $r = New-Mix @('GOFO-38，八组-3', 'GOFO-18，八组-1', 'GOFO-9，九组-1') '第二波'; $up = Get-Up $r
        New-Order (Join-Path $up '8组\GOFO-18，八组-1') 1; New-Order (Join-Path $up '8组\GOFO-28，八组-2')
        $x = Invoke-Plan $r
        Get-Dirs (Join-Path $up '8组') | Should Be 'GOFO-18，八组-1|GOFO-28，八组-2|GOFO-38，八组-3'; Test-Path -LiteralPath (Join-Path $up '八组') | Should Be $false
        @([System.IO.Directory]::GetFiles((Join-Path $up '8组\GOFO-18，八组-1'))).Count | Should Be 2; Get-Dirs $r | Should Be 'GOFO-18，八组-1'; $x.Kept.Count | Should Be 1
        [void](Undo-Sort $null); Get-Dirs (Join-Path $up '8组') | Should Be 'GOFO-18，八组-1|GOFO-28，八组-2'; Get-Dirs $r | Should Be ((@('GOFO-38，八组-3', 'GOFO-18，八组-1', 'GOFO-9，九组-1') | Sort-Object) -join '|')
    }
    It '一个没挪成：下次只剩一个组也接着放到外面，然后删掉空的' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1', 'GOFO-19，九组-2', 'GOFO-丙-1，混款') '早上的文件'; $up = Get-Up $r; $before = Get-Content2 $up
        $part = Join-Path $r 'GOFO-9，九组-1\5.psd.crdownload'; [System.IO.File]::WriteAllText($part, 'a'); $part2 = Join-Path $r 'GOFO-丙-1，混款\5.psd.crdownload'; [System.IO.File]::WriteAllText($part2, 'a')
        $x = Invoke-Plan $r; $x.Left.Count | Should Be 2; $x.Gone.Count | Should Be 0; Test-Path -LiteralPath $r | Should Be $true
        [System.IO.File]::Delete($part); [System.IO.File]::Delete($part2)
        $x = Invoke-Plan $r; $x.Moved.Count | Should Be 2; $x.Gone.Count | Should Be 1; Get-Dirs $up | Should Be ((@('八组', '九组', '丙组') | Sort-Object) -join '|')
        (Undo-Sort $null).Moved.Count | Should Be 4; Get-Dirs $up | Should Be '早上的文件'; Get-Content2 $up | Should Be $before
    }
    It '对不上的时候，空了也先不删' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1') '早上的文件'; $up = Get-Up $r
        $x = Invoke-Sort (Get-SortPlan $r) { param($n) if ($n -eq 1) { [System.IO.File]::Delete((Join-Path $up '八组\GOFO-18，八组-1\小图\a.png')) } }
        $x.Kept[0].Why | Should Match '没核对上'; Test-Path -LiteralPath $r | Should Be $true
    }
    It '不混的、只有丙丁的：不动，也不删' {
        foreach ($o in @('GOFO-18，八组-1', 'GOFO-28，八组-2'), @('GOFO-丙-8，混款', 'CBS-丁-1，混款')) { $r = New-Mix $o '早上的文件'; $p = Get-SortPlan $r; @($p.Items | Where-Object { $_.To }).Count | Should Be 0; $p.Gone.Count | Should Be 0 }
    }
    It '哪些文件夹里面分：当天的、已经有组的、桌面、下载；当天的可以选放到外面' {
        $two = @('GOFO-18，八组-1', 'GOFO-9，九组-1')
        foreach ($n in '桌面', 'Downloads', '百度网盘') { $p = Get-SortPlan (New-Mix $two $n); "$($p.Out) $($p.Ask) $($p.Gone.Count)" | Should Be 'False False 0' }
        $r = New-Mix $two '早上的文件'; New-Order (Join-Path $r '红组\CBS-1，红组-1'); (Get-SortPlan $r).Out | Should Be $false
        $r = New-Mix $two '提前打印12.28'; $p = Get-SortPlan $r; "$($p.Out) $($p.Ask)" | Should Be 'False True'; $p.Items[0].To | Should Match '提前打印12\.28\\(八|九)组'
        $p = Get-SortPlan $r 'out'; "$($p.Out) $($p.Ask) $($p.Gone.Count)" | Should Be 'True True 1'
        $r = New-Mix $two '12.28\12.28混单'; $p = Get-SortPlan $r; "$($p.Out) $($p.Ask)" | Should Be 'True False'
    }
}

Describe '排过的单，分组以后还认得' {
    It '记得以前在哪，撤回、再分也记得' {
        $r = New-Mix @('GOFO-18，八组-1', 'GOFO-9，九组-1'); [void](Invoke-Plan $r)
        $new = Join-Path $r '八组\GOFO-18，八组-1'; $old = Join-Path $r 'GOFO-18，八组-1'
        (Get-FormerPaths (Get-MovedPaths) $new) -join '|' | Should Be $old
        [void](Undo-Sort $null); (Get-FormerPaths (Get-MovedPaths) $old) -join '|' | Should Be $new
        [void](Invoke-Plan $r); (Get-FormerPaths (Get-MovedPaths) $new) -join '|' | Should Be $old
        @(Get-FormerPaths (Get-MovedPaths) 'C:\x').Count | Should Be 0
    }
}

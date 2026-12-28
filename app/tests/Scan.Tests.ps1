. (Join-Path $PSScriptRoot '..\src\Scan.ps1')

function New-TestFiles([string]$dir, [string[]]$names) {
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    foreach ($n in $names) { New-Item -ItemType File -Path (Join-Path $dir $n) -Force | Out-Null }
}

Describe 'Get-GofoFolders' {
    It 'counts psd case-insensitively' {
        $g = Join-Path $TestDrive 'g1'
        New-TestFiles (Join-Path $g 'GOFO-18，八组') @('a.psd', 'b.PSD')
        $r = @(Get-GofoFolders $g)
        $r[0].PsdCount | Should Be 2
        $r[0].Status | Should Be 'ok'
    }
    It 'png with same-name psd is Leftover' {
        $g = Join-Path $TestDrive 'g2'
        New-TestFiles (Join-Path $g 'GOFO-28，x') @('x.png', 'x.psd')
        $r = @(Get-GofoFolders $g)
        ($r[0].Leftover -join '|') | Should Be 'x.png'
        $r[0].Status | Should Be 'warn'
    }
    It 'png without psd is MissingPsd' {
        $g = Join-Path $TestDrive 'g3'
        New-TestFiles (Join-Path $g 'GOFO-38，x') @('y.jpg', 'z.psd')
        $r = @(Get-GofoFolders $g)
        ($r[0].MissingPsd -join '|') | Should Be 'y.jpg'
        $r[0].Status | Should Be 'error'
    }
    It 'left/right psd with leftover png' {
        $g = Join-Path $TestDrive 'g4'
        New-TestFiles (Join-Path $g 'GOFO-48，x') @('1_左.png', '1_左.psd', '1_右.psd')
        $r = @(Get-GofoFolders $g)
        $r[0].PsdCount | Should Be 2
        ($r[0].Leftover -join '|') | Should Be '1_左.png'
        $r[0].Status | Should Be 'warn'
    }
    It 'zero psd is empty' {
        $g = Join-Path $TestDrive 'g5'
        New-Item -ItemType Directory -Path (Join-Path $g 'GOFO-58，x') -Force | Out-Null
        $r = @(Get-GofoFolders $g)
        $r[0].PsdCount | Should Be 0
        $r[0].Status | Should Be 'empty'
    }
    It 'folder without GOFO number' {
        $g = Join-Path $TestDrive 'g6'
        New-TestFiles (Join-Path $g '八组补单') @('a.psd')
        $r = @(Get-GofoFolders $g)
        ($null -eq $r[0].Number) | Should Be $true
        $r[0].Status | Should Be 'nonumber'
    }
    It 'other letter prefixes such as CBS count as numbered' {
        $g = Join-Path $TestDrive 'g10'
        foreach ($n in @('CBS-2，大组1001', 'CBS-10，大组1001', 'CBS-1，大组1001')) { New-TestFiles (Join-Path $g $n) @('a.psd') }
        $r = @(Get-GofoFolders $g)
        ($r | ForEach-Object { $_.Number }) -join '|' | Should Be '1|2|10'
        $r[0].Status | Should Be 'ok'
    }
    It 'prefix with a Chinese part such as GOFO-丙-10, sorted by number' {
        $g = Join-Path $TestDrive 'g11'
        foreach ($n in @('GOFO-丙-10，促销混款单正-820793', 'GOFO-丙-8，混款单正-924835', 'GOFO-丙-9，混款单正-964810')) { New-TestFiles (Join-Path $g $n) @('a.psd') }
        $r = @(Get-GofoFolders $g)
        ($r | ForEach-Object { $_.Number }) -join '|' | Should Be '8|9|10'
    }
    It 'number after the comma is not the folder number' {
        $g = Join-Path $TestDrive 'g12'
        New-TestFiles (Join-Path $g '八组补单，多件-3') @('a.psd')
        $r = @(Get-GofoFolders $g)
        ($null -eq $r[0].Number) | Should Be $true
    }
    It 'sorts by number, no-number last' {
        $g = Join-Path $TestDrive 'g7'
        foreach ($n in @('GOFO-48，a', '补单', 'GOFO-18，b', 'GOFO-8，c')) { New-TestFiles (Join-Path $g $n) @('a.psd') }
        $r = @(Get-GofoFolders $g)
        ($r | ForEach-Object { $_.Name }) -join '|' | Should Be 'GOFO-8，c|GOFO-18，b|GOFO-48，a|补单'
    }
    It 'ignores files in subfolders' {
        $g = Join-Path $TestDrive 'g8'
        New-TestFiles (Join-Path $g 'GOFO-18，x') @('a.psd')
        New-TestFiles (Join-Path $g 'GOFO-18，x\sub') @('c.psd')
        $r = @(Get-GofoFolders $g)
        $r[0].PsdCount | Should Be 1
    }
    It 'PsdFiles are full paths sorted by name' {
        $g = Join-Path $TestDrive 'g9'
        $f = Join-Path $g 'GOFO-18，x'
        New-TestFiles $f @('b.psd', 'a.psd')
        $r = @(Get-GofoFolders $g)
        ($r[0].PsdFiles -join '|') | Should Be ((Join-Path $f 'a.psd') + '|' + (Join-Path $f 'b.psd'))
    }
}

Describe 'Get-RangeText' {
    $all = @(18, 28, 38, 48, 58, 68, 78)
    It 'all selected' { Get-RangeText $all $all | Should Be '18-78' }
    It 'gap splits into segments' { Get-RangeText $all @(18, 28, 58, 68, 78) | Should Be '18-28、58-78' }
    It 'single folder has no dash' { Get-RangeText @(67) @(67) | Should Be '67' }
    It 'single in the list' { Get-RangeText $all @(28) | Should Be '28' }
    It 'two apart' { Get-RangeText $all @(18, 38) | Should Be '18、38' }
    It 'unsorted selection' { Get-RangeText $all @(48, 38) | Should Be '38-48' }
}

Describe 'Get-NextSequence' {
    It 'one more than the highest leading number' {
        Get-NextSequence @('1 九组-十组 19-50.prn', '1 九组-十组 19-50.tpf', '3 七组 67.tpf', '4 七组 77.~tp', '4 七组 77.prn') | Should Be 5
    }
    It 'empty folder starts at 1' { Get-NextSequence @() | Should Be 1 }
    It 'ignores names without a leading number' { Get-NextSequence @('abc.prn', '2 八组 18.tpf') | Should Be 3 }
}

Describe 'Get-SuggestedName' {
    It 'sequence, group, ranges' { Get-SuggestedName 5 '八组' '18-28、58-78' | Should Be '5 八组 18-28、58-78' }
}

Describe 'Get-SkippedNumbers' {
    It 'gaps between first and last only' {
        $all = @(18, 28, 38, 48, 58) | ForEach-Object { [PSCustomObject]@{ Number = $_ } }
        (@(Get-SkippedNumbers $all @(18, 28, 48)) -join '|') | Should Be '38'
    }
    It 'nothing skipped' {
        $all = @(18, 28) | ForEach-Object { [PSCustomObject]@{ Number = $_ } }
        @(Get-SkippedNumbers $all @(18, 28)).Count | Should Be 0
    }
}

Describe '文档名只写勾选的编号，不带文件夹名字里的编号' {
    $inside = @(8, 9, 10, 18, 19, 20 | ForEach-Object { [PSCustomObject]@{ Number = $_; Name = "GOFO-丙-$_，混款单正-100000" } })
    foreach ($c in @(
        @('丙8-10、18-20', '丙'), @('丙组8-10，18-20', '丙组'), @('丙 8~10 18~20', '丙'), @('丙8-10和18-20号', '丙'), @('丙-8-10', '丙'), @('丙8、9、10、18', '丙'), @('1 八组 8-18', '八组'),
        @('丙', '丙'), @('七组', '七组'), @('特殊组', '特殊组'), @('10组', '10组'), @('10组59-69', '10组'), @('红组6-8', '红组'), @('一组1-3', '一组'),
        @('九组59-69 十组60-70', '九组-十组'), @('九组十组混合 50-99', '九组十组混合'),
        @('提前打12.27 丙8-10', '提前打12.27 丙'), @('提前打12-27丙', '提前打12-27丙'), @('12月27日 丙8-10', '12月27日 丙'), @('2026-12-27 丙8-10', '2026-12-27 丙'), @('12.26', '12.26'),
        @('8-10、18-20', '丙'), @('七组第2批', '七组第2批'), @('丙组(2)', '丙组(2)'))) {
        It "$($c[0]) -> $($c[1])" { Get-GroupPart $c[0] $inside | Should Be $c[1] }
    }
    It '只有编号、里面有几个组：几个组都写上' {
        Get-GroupPart '8-10' @([PSCustomObject]@{ Number = 8; Name = 'GOFO-丙-8，x' }, [PSCustomObject]@{ Number = 18; Name = 'GOFO-18，八组单件' }) | Should Be '丙-八组'
    }
}

Describe '编号怎么写：连着的才用横线' {
    function New-Orders([string]$prefix, [int[]]$numbers, [string]$what) { $numbers | ForEach-Object { [PSCustomObject]@{ Number = $_; Name = "$prefix$_，$what-100000" } } }
    $red = @(New-Orders 'CBS-' @(1, 3, 5) '红组多件'); $eight = @(New-Orders 'GOFO-' @(8, 18, 28, 38, 58) '八组多件'); $bing = @(New-Orders 'GOFO-丙-' @(8, 9, 10, 18, 19, 20) '混款')
    $mixed = @(New-Orders 'GOFO-' @(9, 19, 29) '九组多件') + @(New-Orders 'GOFO-' @(10, 20, 30, 40) '十组多件')
    foreach ($c in @(
        @('红组只有 1、3、5', $red, @(1, 3, 5), '1、3、5'), @('1 到 5 都有', @(New-Orders 'CBS-' @(1, 2, 3, 4, 5) '大组'), @(1, 2, 3, 4, 5), '1-5'),
        @('1、2、4、5', @(New-Orders 'CBS-' @(1, 2, 4, 5) '大组'), @(1, 2, 4, 5), '1-2、4-5'),
        @('八组隔 10 一个', $eight, @(8, 18, 28, 38), '8-38'), @('八组中间缺 48', $eight, @(8, 18, 28, 38, 58), '8-38、58'), @('八组 18 在但没勾', $eight, @(8, 28, 38), '8、28-38'),
        @('丙 8-10、18-20', $bing, @(8, 9, 10, 18, 19, 20), '8-10、18-20'), @('丙只勾 8 和 18', $bing, @(8, 18), '8、18'),
        @('丙只有 8 和 18 两个', @(New-Orders 'GOFO-丙-' @(8, 18) '混款'), @(8, 18), '8、18'), @('10组写成数字', @(New-Orders 'GOFO-' @(60, 70) '10组多件'), @(60, 70), '60-70'),
        @('九组十组放一起', $mixed, @(9, 10, 19, 20, 29, 30), '9-30'), @('九组十组只勾九组', $mixed, @(9, 19, 29), '9-29'), @('九组 9、十组 40', $mixed, @(9, 40), '9、40'))) {
        It "$($c[0]) -> $($c[3])" { Get-RangeText @($c[1] | ForEach-Object { $_.Number }) $c[2] $c[1] | Should Be $c[3] }
    }
}

Describe '提前打印写进文档名' {
    $red = @(1, 3, 5 | ForEach-Object { [PSCustomObject]@{ Number = $_; Name = "CBS-$_，红组多件-100000" } })
    foreach ($c in @(
        @('C:\下载\提前打印12.27\红组', '提前打印 红组'), @('C:\下载\提前打印12.26\红组', '红组'), @('C:\下载\提前打印12.25\红组', '红组'), @('C:\下载\提前打印12.28\红组', '提前打印12.28 红组'),
        @('C:\x\12.26\提前打印\红组', '提前打印 红组'), @('C:\x\提前打印\12.26\红组', '红组'), @('C:\x\12.27\红组', '提前打印 红组'), @('C:\x\12.26\红组', '红组'), @('C:\x\红组', '红组'),
        @('C:\x\红组1-5提前', '提前打印 红组'), @('C:\x\提前打12.27 红组1-5', '提前打印 红组'), @('C:\x\提前打12.26 红组1-5', '红组'), @('C:\x\提前打印12-27\红组', '提前打印 红组'),
        @('C:\x\提前打印12.27', '提前打印 红组'), @('C:\x\提前打印 1-5', '提前打印 红组'), @('C:\x\1-5', '红组'), @('C:\x\提前打印1.2\红组', '提前打印1.2 红组'))) {
        It "12 月 26 日排 $($c[0]) -> $($c[1])" { Get-NameGroup $c[0] $red ([DateTime]'2026-12-26 14:00') | Should Be $c[1] }
    }
    It '12 月 31 日排 1.1 的：算提前；1 月 1 日排 12.31 的：不算' {
        Get-NameGroup 'C:\x\提前打印1.1\红组' $red ([DateTime]'2026-12-31') | Should Be '提前打印 红组'
        Get-NameGroup 'C:\x\提前打印12.31\红组' $red ([DateTime]'2027-01-01') | Should Be '红组'
    }
}

Describe '文档名跟着勾的单：几个组一起打' {
    function New-Named([string[]]$names) { $names | ForEach-Object { [void]($_ -match '-(\d+)，'); [PSCustomObject]@{ Number = [int]$Matches[1]; Name = $_ } } }
    $nine = 'GOFO-9，九组多件', 'GOFO-19，九组多件', 'GOFO-29，九组多件'; $ten = 'GOFO-10，十组多件', 'GOFO-20，十组多件', 'GOFO-30，十组多件'; $no = 'GOFO-40，混款'; $bing = 'GOFO-丙-8，混款'
    foreach ($c in @(
        @('九组', ($nine + $ten), '九组-十组 9-30'), @('九组十组', $nine, '九组 9-29'), @('九组-十组', $ten, '十组 10-30'), @('九组十组混合', $nine, '九组 9-29'), @('九组十组混合', ($nine + $ten), '九组十组混合 9-30'),
        @('九组-十组混合 9-30', $ten, '十组 10-30'), @('九组', $nine, '九组 9-29'), @('9组', $nine, '9组 9-29'), @('9组10组', $ten, '10组 10-30'), @('十组', ($ten + $nine), '九组-十组 9-30'),
        @('九组', ($nine + $no), '九组 9-29、40'), @('九组十组', ($nine + $no), '九组十组 9-29、40'), @('九组', ($nine + $ten + $no), '九组-十组 9-30、40'),
        @('12.26', ($nine + $ten), '九组-十组 9-30'), @('早上的', $nine, '早上的 九组 9-29'), @('补图', $nine, '补图 9-29'), @('丙组', @($bing), '丙组 8'), @('丙', @($bing), '丙 8'), @('丙', (@($bing) + $nine), '九组-丙 8、9-29'),
        @('提前打印12.27\九组', ($nine + $ten), '提前打印 九组-十组 9-30'), @('提前打印12.27\九组十组', $ten, '提前打印 十组 10-30'), @('提前打12.28 九组', ($nine + $ten), '提前打印12.28 九组-十组 9-30'), @('七组第2批', $nine, '九组第2批 9-29'))) {
        It "$($c[0])，勾 $(@($c[1]).Count) 个 -> $($c[2])" {
            $all = @(New-Named ($nine + $ten + $no + $bing)); $sel = @(New-Named $c[1]); $says = [string[]]@($sel | ForEach-Object { Get-OrderGroup $_.Name })
            "$(Get-NameGroup "C:\x\$($c[0])" $all ([DateTime]'2026-12-26 14:00') $says) $(Get-RangeText @($all | ForEach-Object { $_.Number }) @($sel | ForEach-Object { $_.Number }) $all)" | Should Be $c[2]
        }
    }
    It '一个都没勾：还是文件夹自己的名字' { Get-NameGroup 'C:\x\九组十组' @() ([DateTime]'2026-12-26') @() | Should Be '九组十组' }
}

# A PSD as Photoshop writes it: header, colours, resources, layers, picture (packed rows unless $how is 0).
function ConvertTo-Big([long]$v, [int]$n) { $b = New-Object byte[] $n; for ($i = $n - 1; $i -ge 0; $i--) { $b[$i] = [byte]($v -band 255); $v = $v -shr 8 }; return , $b }
function New-Psd([int]$how = 1, [int]$v = 1, [int]$layer = 500) {
    $m = New-Object System.IO.MemoryStream; $l = $(if ($v -eq 2) { 8 } else { 4 }); $c = $(if ($v -eq 2) { 4 } else { 2 })
    foreach ($b in @([Text.Encoding]::ASCII.GetBytes('8BPS'), (ConvertTo-Big $v 2), (New-Object byte[] 6), (ConvertTo-Big 4 2), (ConvertTo-Big 30 4), (ConvertTo-Big 40 4), (ConvertTo-Big 8 2), (ConvertTo-Big 3 2), (ConvertTo-Big 0 4), (ConvertTo-Big 100 4), (New-Object byte[] 100), (ConvertTo-Big $layer $l), (New-Object byte[] $layer), (ConvertTo-Big $how 2))) { $m.Write([byte[]]$b, 0, $b.Length) }
    if ($how -eq 0) { $m.Write((New-Object byte[] 4800), 0, 4800) } else { foreach ($i in 1..120) { $m.Write((ConvertTo-Big 7 $c), 0, $c) }; $m.Write((New-Object byte[] 840), 0, 840) }
    return , $m.ToArray()
}
Describe 'Set-BrokenPsd' {
    $psd = New-Psd; $n = 0
    foreach ($c in @(@('好的', $psd, $false), @('没压缩的', (New-Psd 0), $false), @('PSB', (New-Psd 1 2), $false), @('没有图层', (New-Psd 1 1 0), $false), @('空的', @(), $true), @('断电后全是 0', (New-Object byte[] 5000), $true), @('断在图层里', $psd[0..300], $true), @('断在最后', $psd[0..($psd.Length - 2)], $true), @('没压缩的少一截', (New-Psd 0)[0..3000], $true))) {
        It "$($c[0])：坏的 = $($c[2])" { $f = Join-Path $TestDrive "p$($c[0]).psd"; [IO.File]::WriteAllBytes($f, [byte[]]$c[1]); [MtPsd]::Broken([string[]]@($f))[0] | Should Be $c[2] }
    }
    It '坏的不算 PSD，算缺；没有的文件不说坏' {
        $g = Join-Path $TestDrive 'broken'; $d = Join-Path $g 'GOFO-8，八组'; [void][IO.Directory]::CreateDirectory($d)
        foreach ($k in '1.psd', '2.psd', '3.psd') { [IO.File]::WriteAllBytes((Join-Path $d $k), $psd) }; foreach ($k in '2.png', '3.png') { [IO.File]::WriteAllText((Join-Path $d $k), 'x') }
        [IO.File]::WriteAllBytes((Join-Path $d '2.psd'), [byte[]]@())
        $r = @(Get-GofoFolders $g); Set-BrokenPsd $r
        "$($r[0].PsdCount) $($r[0].Status) $($r[0].MissingPsd -join ',') $($r[0].Leftover -join ',')" | Should Be '2 error 2.psd（没存完，是坏的，要重新转） 3.png'
        [MtPsd]::Broken([string[]]@((Join-Path $d '9.psd')))[0] | Should Be $false
        [bool](Test-OnlyBroken $r[0]) | Should Be $true
        foreach ($i in 1, 2) { Use-BrokenPsd $r[0] }           # the second time changes nothing
        "$($r[0].PsdCount) $(@($r[0].PsdFiles | ForEach-Object { Split-Path -Leaf $_ }) -join ',')" | Should Be '3 1.psd,2.psd,3.psd'
        [IO.File]::WriteAllText((Join-Path $d '4.png'), 'x'); $r = @(Get-GofoFolders $g); Set-BrokenPsd $r
        [bool](Test-OnlyBroken $r[0]) | Should Be $false       # 4 really has no PSD
        Remove-Item (Join-Path $d '4.png'), (Join-Path $d '2.psd'), (Join-Path $d '2.png'); $r = @(Get-GofoFolders $g); Set-BrokenPsd $r
        "$($r[0].Status) $([bool](Test-OnlyBroken $r[0]))" | Should Be 'warn False'
        Set-BrokenPsd @()
    }
}

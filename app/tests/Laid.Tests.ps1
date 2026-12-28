# 已经排过没有：读 .tpf、对照文件夹、标记和要不要自动勾。用编的名字，按真 .tpf 的格式造文件。
. (Join-Path $PSScriptRoot '..\src\Laid.ps1')

$gbk = [System.Text.Encoding]::GetEncoding(936)
$now = Get-Date
$early = $now.AddHours(-5); $saved = $now.AddHours(-3); $late = $now.AddHours(-1)
function Pic([int]$n) { return '1_L_D26122600{0:00000000}_AB01_正面_店.psd' -f $n }
function New-Tpf([string[]]$pics) {
    $ms = New-Object System.IO.MemoryStream; $w = New-Object System.IO.BinaryWriter $ms
    $w.Write([byte[]][char[]]'TPF3'); $w.Write((New-Object byte[] 740))
    $w.Write($gbk.GetBytes('C:\Users\A\Desktop\当天打印文件\12.5\1 x.tpf')); $w.Write((New-Object byte[] 40))   # its own path, not a picture
    foreach ($p in $pics) {
        $b = $gbk.GetBytes($p)
        $w.Write((New-Object byte[] 72)); $w.Write([int]16384); $w.Write([int]65545); $w.Write([int]$b.Length); $w.Write($b); $w.Write((New-Object byte[] 20))
    }
    $w.Flush(); return , $ms.ToArray()
}
function New-World { $script:World = Join-Path $TestDrive ([guid]::NewGuid().ToString('N')); $script:Folders = @(); New-Item -ItemType Directory -Path $script:World | Out-Null }
function Add-Order([string]$name, [DateTime]$time, [string[]]$pics, [string]$status = 'ok') {
    $d = Join-Path $script:World $name; New-Item -ItemType Directory -Path $d | Out-Null
    $files = @(foreach ($p in $pics) { $f = Join-Path $d $p; [IO.File]::WriteAllText($f, 'x'); [IO.File]::SetLastWriteTime($f, $time); $f })
    $script:Folders += [PSCustomObject]@{ Name = $name; Path = $d; PsdFiles = $files; Status = $status }
    return $d
}
function Save-Tpf([string]$name, [DateTime]$time, [string[]]$pics) {
    $f = Join-Path (Join-Path $script:World '当天打印文件') $name
    New-Item -ItemType Directory -Path (Split-Path -Parent $f) -Force | Out-Null
    [IO.File]::WriteAllBytes($f, (New-Tpf $pics)); [IO.File]::SetLastWriteTime($f, $time)
}
# The state of every folder after a look.
function Look([hashtable]$sent = @{}) {
    Start-LaidScan (Join-Path $script:World '当天打印文件'); $script:LaidScan.Done.Wait()
    return , @($script:LaidScan.Marks | ForEach-Object { Get-LaidState $_ $sent[$_.Folder] $script:LaidScan.Complete $now })
}
function Stamp([DateTime]$t) { return $t.ToString('MM-dd HH:mm') }

# Linux has no drives; there the folders of the test do not look like paths in a .tpf.
$onWindows = [IO.Path]::DirectorySeparatorChar -eq '\'

Describe '读 .tpf' {
    It '读出每张图的路径，不把文件自己的路径当成图' {
        $a = 'C:\百度网盘\12.5\九组\GOFO-59，九组多件【某仓库】\1_左腿.psd'; $b = '\\PC2\共享\2.psd'
        ([MtLaid]::ReadPictures((New-Tpf @($a, $b))) -join '|') | Should Be "$a|$b"
    }
    It '不是 .tpf：报错，不当作空的' { { [MtLaid]::ReadPictures([byte[]](1, 2, 3, 4, 5)) } | Should Throw }
}

Describe '对照文件夹' {
    if ($onWindows) {
        It '图都在、之后没改过：排过，写明是哪个文件' {
            New-World; $d = Add-Order 'GOFO-18，八组-123456' $early @((Pic 1), (Pic 2)); Save-Tpf '12.26\1 八组 18.tpf' $saved @("$d\$(Pic 1)", "$d\$(Pic 2)")
            $s = (Look)[0]; $s.Kind | Should Be 'done'; $s.Text | Should Be '排过：1 八组 18'
        }
        It '排过以后才整理进组文件夹：还是排过，图片名里没有单号也认得' {
            New-World; $script:DataDir = Join-Path $script:World 'data'; New-Item -ItemType Directory -Path $script:DataDir | Out-Null
            $d = Add-Order '八组\GOFO-18，八组' $early @('1.psd', '2.psd'); $old = Join-Path $script:World 'GOFO-18，八组'
            Save-Tpf '12.26\1 八组 18.tpf' $saved @("$old\1.psd", "$old\2.psd")
            (Look)[0].Kind | Should Be 'maybe'
            [IO.File]::WriteAllText((Join-Path $script:DataDir 'moved.txt'), "$d`t$old`r`n")
            (Look)[0].Kind | Should Be 'done'
        }
        It '少一张：只排过一部分，不算排过' {
            New-World; $d = Add-Order 'GOFO-18，八组-123456' $early @((Pic 1), (Pic 2)); Save-Tpf '12.26\1.tpf' $saved @("$d\$(Pic 1)")
            $s = (Look)[0]; $s.Kind | Should Be 'part'; $s.Text | Should Be '只排过 1/2 张：1'
        }
        It '排过以后图改过：拿不准' {
            New-World; $d = Add-Order 'GOFO-18，八组-123456' $late @((Pic 1)); Save-Tpf '12.26\1.tpf' $saved @("$d\$(Pic 1)")
            (Look)[0].Kind | Should Be 'changed'
        }
    }
    It '文件夹搬过、或在别的电脑排的：排过' {
        New-World; [void](Add-Order 'GOFO-18，八组-123456' $early @((Pic 1))); Save-Tpf '12.26/1.tpf' $saved @("E:\别处\GOFO-18，八组-123456\$(Pic 1)")
        (Look)[0].Kind | Should Be 'done'
    }
    It '同样的单重新打包：不自动去掉勾，开始前问' {
        New-World; [void](Add-Order 'GOFO-18，八组-111111' $late @((Pic 1))); Save-Tpf '12.26/1.tpf' $saved @("C:\q\GOFO-18，八组-123456\$(Pic 1)")
        $s = (Look)[0]; $s.Kind | Should Be 'again'; Test-LaidTick 'ok' $s.Kind | Should Be $true
    }
    It '名字里没有单号，文件夹也不同：不会误标' {
        New-World; [void](Add-Order 'GOFO-19，八组' $early @('1.psd')); Save-Tpf '12.25/1.tpf' $saved @('C:\q\GOFO-18，八组\1.psd')
        (Look)[0].Kind | Should Be 'none'
    }
    foreach ($n in '1_L_69000123456789_正面_店.psd', '1_L_CJ0137300000012345_正面_店.psd', '1_1734567890123.psd', '1_L_D9913451234567890_店.psd') {
        It "图名里只有货号、没有单号（$n）：别的单有同名的图，不算排过，也不算重复" {
            New-World; [void](Add-Order 'GOFO-18，八组-111111' $early @($n)); [void](Add-Order 'GOFO-28，八组-222222' $early @($n)); Save-Tpf '12.26/1.tpf' $saved @("C:\q\GOFO-18，八组-333333\$n")
            $s = Look; $s[0].Kind | Should Be 'none'; $s[1].Kind | Should Be 'none'
        }
    }
    It '认得真的单号，后面跟着货号也行' { foreach ($n in '1_XL_D2612150000001234_69000_CJ01373_某公司.png', '1_110_D261216000002_WS-79000.psd') { [MtLaid]::HasOrderNumber($n) | Should Be $true } }
    It '同一单的左腿排过，不等于右腿排过' {
        New-World; [void](Add-Order 'GOFO-18，八组-123456' $early @('1_D2612260000000001_右腿.psd')); Save-Tpf '12.25/1.tpf' $saved @('C:\q\GOFO-18，八组-123456\1_D2612260000000001_左腿.psd')
        (Look)[0].Kind | Should Be 'none'
    }
    It '列表里同样的单有两个文件夹：前一个照勾，后一个标出来不勾' {
        New-World; [void](Add-Order 'GOFO-18，八组-111111' $early @((Pic 1), (Pic 2))); [void](Add-Order 'GOFO-18，八组-222222' $early @((Pic 1), (Pic 2)))
        $s = Look; $s[0].Kind | Should Be 'none'; $s[1].Kind | Should Be 'twin'; $s[1].Text | Should Be '重复，和「GOFO-18，八组-111111」一样'
    }
    It '两个组里有同样的单：写明另一份在哪个组' {
        New-World; [void](Add-Order '八组/GOFO-18，八组-111111' $early @((Pic 1))); [void](Add-Order '混着的/GOFO-18，八组-222222' $early @((Pic 1)))
        $s = Look; $s[1].Kind | Should Be 'twin'; $s[1].Text | Should Be '「八组」里也有一份'
        Save-Tpf '12.26/1 八组 18.tpf' $saved @("C:\q\GOFO-18，八组-333333\$(Pic 1)")
        $s = Look; $s[1].Kind | Should Be 'twin'; $s[1].Text | Should Be '「八组」里也有一份，别的文件夹排过：1 八组 18'
    }
    foreach ($c in @(@('一起打包的：前一个排完以后，后一个还是不勾', $early, 'twin'), @('排完以后又重新打包的（图可能改过）：勾着，开始前问', $late, 'again'))) {
        It $c[0] {
            New-World; [void](Add-Order 'GOFO-18，八组-111111' $early @((Pic 1), (Pic 2))); [void](Add-Order 'GOFO-18，八组-222222' $c[1] @((Pic 1), (Pic 2)))
            Save-Tpf '12.26/1.tpf' $saved @("C:\q\GOFO-18，八组-111111\$(Pic 1)", "C:\q\GOFO-18，八组-111111\$(Pic 2)")
            $s = Look; $s[0].Kind | Should Be 'done'; $s[1].Kind | Should Be $c[2]
        }
    }
    It '前一个缺 PSD 排不了：后一个照勾' {
        New-World; [void](Add-Order 'GOFO-18，八组-111111' $early @((Pic 1)) 'error'); [void](Add-Order 'GOFO-18，八组-222222' $early @((Pic 1)))
        (Look)[1].Kind | Should Be 'none'
    }
    It '排版文件坏了：说出是哪个，不说「没排过」' {
        New-World; [void](Add-Order 'GOFO-18，八组-111111' $early @((Pic 1))); Save-Tpf '12.26/坏.tpf' $saved @()
        [void](Look); $script:LaidScan.Complete | Should Be $false; (Get-LaidGap $script:LaidScan) -like '*坏.tpf*' | Should Be $true
    }
}

Describe '发送记录和排版文件合在一起看' {
    It '发送过，没有 .tpf：不勾，但提醒' {
        New-World; $d = Add-Order 'GOFO-18，八组-111111' $early @((Pic 1))
        $s = (Look @{ $d = (Stamp $saved) })[0]; $s.Kind | Should Be 'sent'; $s.Text -like '*没看到之后存的 .tpf*' | Should Be $true
    }
    It '发送以后文件夹里又加了图：还是勾着，要问' {
        New-World; $d = Add-Order 'GOFO-18，八组-111111' $late @((Pic 1))
        $s = (Look @{ $d = (Stamp $saved) })[0]; $s.Kind | Should Be 'changed'; Test-LaidTick 'ok' $s.Kind | Should Be $true
    }
    It '还没看完排版文件时，只说发送过' { (Get-LaidState $null '12-26 10:32' $false $now).Text | Should Be '之前已发送（12-26 10:32）' }
    It '记录里没有年份：一月看到 12-31 是去年' { (ConvertFrom-SentTime '12-31 23:50' ([DateTime]'2027-01-02')).Year | Should Be 2026 }
    It '记录写坏了：当作没有时间' { ConvertFrom-SentTime '??' $now | Should Be $null }
}

Describe '自动勾' {
    foreach ($c in @(@('none', $true), @('part', $true), @('changed', $true), @('again', $true), @('maybe', $true), @('done', $false), @('sent', $false), @('twin', $false))) {
        It "$($c[0])：$($c[1])" { Test-LaidTick 'warn' $c[0] | Should Be $c[1]; Test-LaidTick 'error' $c[0] | Should Be $false }
    }
}

# 存到哪个文件夹：不选就是当天的日期文件夹；自己选的照选的用，只管当天，排过的标记也看得到那里。
. (Join-Path $PSScriptRoot '..\src\Update.ps1')
. (Join-Path $PSScriptRoot '..\src\PrintFolder.ps1')
. (Join-Path $PSScriptRoot '..\src\SaveTo.ps1')
. (Join-Path $PSScriptRoot '..\src\Laid.ps1')

# Only the functions, without opening a window.
foreach ($file in 'Main.ps1', 'SaveToUi.ps1') {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot "..\src\$file"), [ref]$null, [ref]$null)
    foreach ($n in 'Get-DayFolder', 'Get-AutoDayFolder', 'Get-ReportFolder', 'Step-SaveTo', 'Use-SaveTo', 'Update-SaveTo', 'Show-SaveTo', 'Confirm-SaveTo') {
        $fn = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        if ($fn) { . ([scriptblock]::Create($fn.Extent.Text)) }
    }
}
function Set-SaveText { }
function Update-SuggestedName { $script:Named++ }
function Show-Ask($t) { $script:Asked += $t; return $script:Answer }
function Show-FolderPicker { $script:Picked++; return $script:Choice }
function Reset-Pc {
    $script:Pc = Join-Path $TestDrive ([guid]::NewGuid().ToString('N')); $script:DataDir = Join-Path $script:Pc 'data'
    $script:PrintFolder = Join-Path $script:Pc '当天打印文件'; [void][IO.Directory]::CreateDirectory($script:PrintFolder)
    $script:FolderState = 'settled'; $script:SaveTo = $null; $script:SaveNow = @{ Path = ''; Hand = $false; Day = ''; State = '' }
    $script:Asked = @(); $script:Answer = 'No'; $script:Choice = ''; $script:Picked = 0; $script:Named = 0
    $script:txtName = @{ Text = 'a' }; $script:LastSuggested = 'a'
}
$md = '{0}.{1}' -f (Get-Date).Month, (Get-Date).Day
function At([string]$p) { return Join-Path $script:Pc $p }

Describe '存到哪个文件夹' {
    It '不选：当天的日期文件夹' { Reset-Pc; Get-DayFolder | Should Be (Join-Path $script:PrintFolder $md) }
    It '自己选的：就是那个文件夹，不另外加日期；核对表还在当天打印文件里' {
        Reset-Pc; Use-SaveTo (At 'VIP'); Get-DayFolder | Should Be (At 'VIP'); $script:SaveNow.Hand | Should Be $true
        Get-ReportFolder | Should Be (Join-Path (Join-Path $script:PrintFolder '核对表') $md)
    }
    It '关掉再打开：当天还在' { Reset-Pc; Use-SaveTo (At 'VIP'); $script:SaveTo = $null; Read-SaveTo; Get-DayFolder | Should Be (At 'VIP') }
    It '选回今天的日期文件夹：就是改回自动' { Reset-Pc; Use-SaveTo (At 'VIP'); Use-SaveTo (Get-AutoDayFolder); Get-SaveTo | Should Be ''; $script:SaveTo = $null; Read-SaveTo; Get-SaveTo | Should Be '' }
    It '换了文件夹：自动给的文档名重新给，自己填的不动' {
        Reset-Pc; Use-SaveTo (At 'VIP'); $script:Named | Should Be 1; $script:txtName.Text = '自己填的'; Use-SaveTo (At 'x'); $script:Named | Should Be 1
    }
}

Describe '只管当天' {
    $yesterday = (Get-Date).AddDays(-1).ToString('yyyy-MM-dd')
    It '昨天选的今天不用，说一次，不会悄悄存进昨天的' {
        Reset-Pc; Use-SaveTo (At 'VIP'); $script:SaveTo.Day = $yesterday
        Get-DayFolder | Should Be (Join-Path $script:PrintFolder $md)
        $t = Step-SaveTo; $t | Should Match 'VIP'; $t | Should Match ([regex]::Escape($md)); Step-SaveTo | Should Be ''
        $script:SaveNow.Path | Should Be (Join-Path $script:PrintFolder $md)
    }
    It '昨天选的，今天才打开：也一样' {
        Reset-Pc; Write-DataFile 'save_to.txt' "$yesterday`t$(At 'VIP')"; Read-SaveTo; Get-DayFolder | Should Be (Join-Path $script:PrintFolder $md); Step-SaveTo | Should Match 'VIP'
        Test-Path -LiteralPath (Join-Path $script:DataDir 'save_to.txt') | Should Be $false
    }
    It '今天选的，重开以后第一次看时间：还在' { Reset-Pc; Use-SaveTo (At 'VIP'); $script:SaveNow.Day = ''; Step-SaveTo | Should Be ''; Get-DayFolder | Should Be (At 'VIP') }
    It '过了 12 点没选过：窗口上换成新的一天，不多说' { Reset-Pc; Show-SaveTo; $script:SaveNow.Day = $yesterday; Step-SaveTo | Should Be ''; $script:SaveNow.Day | Should Be (Get-DayKey); $script:Named | Should Be 1 }
}

Describe '开始排版前' {
    It '日期文件夹还没有：直接建好，不问' { Reset-Pc; Confirm-SaveTo | Should Be (Get-AutoDayFolder); Test-Path -LiteralPath (Get-AutoDayFolder) | Should Be $true; $script:Asked.Count | Should Be 0; @(Get-ChildItem -LiteralPath (Get-AutoDayFolder) -Force).Count | Should Be 0 }
    It '存不进去：说原因，选【否】不开始' { Reset-Pc; [IO.File]::WriteAllText((At 'f'), 'x'); Set-SaveTo (Join-Path (At 'f') 'x'); Confirm-SaveTo | Should Be ''; $script:Asked.Count | Should Be 1; $script:Picked | Should Be 0 }
    It '存不进去：选【是】另选一个，就用新选的' {
        Reset-Pc; [IO.File]::WriteAllText((At 'f'), 'x'); Set-SaveTo (Join-Path (At 'f') 'x'); $script:Answer = 'Yes'; $script:Choice = At 'VIP'
        Confirm-SaveTo | Should Be (At 'VIP'); Get-DayFolder | Should Be (At 'VIP')
    }
}

Describe '新文件夹的名字' {
    foreach ($n in '', '  ', 'a/b', 'a\b', 'a:b', 'a*', 'a?', '"a"', 'a|b', 'CON', 'com1.txt', 'a.') { It "「$n」不行，说原因" { Get-NameProblem $n | Should Not Be '' } }
    foreach ($n in '12.28', '12月28日 补图', 'VIP', '客户 A（急）', 'console') { It "「$n」可以" { Get-NameProblem $n | Should Be '' } }
    It '蒙泰认不出的字、太长的路径：不让用' { Get-PathProblem "D:\$([char]::ConvertFromUtf32(0x1F600))" | Should Not Be ''; Get-PathProblem ('D:\' + 'a' * 200) | Should Not Be ''; Get-PathProblem 'D:\客户\12.28' | Should Be '' }
}

Describe '统计网页读不读得到' {
    $day = New-Object DateTime 2026, 12, 28; $b = 'D:\当天打印文件'
    foreach ($p in '12.28', '12.28 补图', '12.28\客户A', '12月28日', '1228', '提前打印12.28') { It "「$p」读得到" { Test-ReportSees "$b\$p" $b $day | Should Be $true; (Get-SaveNote "$b\$p" $b $day).Warn | Should Be $false } }
    foreach ($p in 'D:\当天打印文件', 'D:\当天打印文件\12.29', 'D:\当天打印文件\VIP', 'D:\当天打印文件\VIP\12.28', 'D:\当天打印文件2\12.28', 'E:\12.28') { It "$p 读不到，选的时候写明" { Test-ReportSees $p $b $day | Should Be $false; (Get-SaveNote $p $b $day).Text | Should Match '拖进网页' } }
}

Describe '窄的地方写路径' {
    It '放得下就全写，放不下先省前面，最后一个文件夹尽量写全' {
        $p = 'C:\Users\me\Desktop\客户样品\一月'
        Get-ShortPath $p { param($t) $t.Length -le 50 } | Should Be $p
        Get-ShortPath $p { param($t) $t.Length -le 12 } | Should Be '…\客户样品\一月'
        Get-ShortPath $p { param($t) $t.Length -le 5 } | Should Be '…\一月'
        Get-ShortPath $p { param($t) $t.Length -le 2 } | Should Be '…月'
    }
}

Describe '列文件夹' {
    It '按数字大小排，文件不列；路径不在了就打开最近的上一层' {
        Reset-Pc; foreach ($n in '12.10', '12.9', '12.28') { [void][IO.Directory]::CreateDirectory((Join-Path $script:PrintFolder $n)) }; [IO.File]::WriteAllText((Join-Path $script:PrintFolder 'a.tpf'), 'x')
        $r = [MtDirs]::Start((Join-Path $script:PrintFolder '没有\也没有')); $r.Done.Wait(); $r.Path | Should Be $script:PrintFolder
        (@($r.Items | ForEach-Object { $_.Name }) -join ' ') | Should Be '12.9 12.10 12.28'
    }
}

# A layout file with one picture, the way Mengtai writes it (see Laid.Tests.ps1).
function Save-Tpf([string]$file, [string]$pic) {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $file)); $b = [Text.Encoding]::GetEncoding(936).GetBytes($pic)
    [IO.File]::WriteAllBytes($file, [byte[]](@([byte[]][char[]]'TPF3') + (New-Object byte[] 90) + [BitConverter]::GetBytes([int]16384) + [BitConverter]::GetBytes([int]65545) + [BitConverter]::GetBytes([int]$b.Length) + $b + (New-Object byte[] 20)))
}
Describe '存在别处的 .tpf，排过的标记也看得到' {
    It '自己选的文件夹：看；没选过的不看；选在当天打印文件里面的不算两遍' {
        Reset-Pc; Save-Tpf (At 'VIP\1 a.tpf') 'C:\x\1.psd'; Save-Tpf (At '别处\2 b.tpf') 'C:\x\2.psd'; $in = Join-Path $script:PrintFolder "$md\补图"; Save-Tpf (Join-Path $in '3 c.tpf') 'C:\x\3.psd'
        Use-SaveTo (At 'VIP'); Use-SaveTo $in
        $s = [MtLaid]::Start($script:PrintFolder, 30, 20000, [string[]]@(), [string[]]@(), [bool[]]@()); $s.Done.Wait()
        (@($s.PicPaths | Sort-Object) -join ' ') | Should Be 'C:\x\1.psd C:\x\3.psd'; $s.Complete | Should Be $true
    }
    It '选过的文件夹后来删了：不影响' { Reset-Pc; Use-SaveTo (At '删了'); $s = [MtLaid]::Start($script:PrintFolder, 30, 20000, [string[]]@(), [string[]]@(), [bool[]]@()); $s.Done.Wait(); $s.Complete | Should Be $true }
    It '一个月以前选的不再看' { Reset-Pc; Write-DataFile 'save_places.txt' "$((Get-Date).AddDays(-40).ToString('yyyy-MM-dd'))`t$(At 'VIP')"; @(Get-SavePlaces).Count | Should Be 0 }
}

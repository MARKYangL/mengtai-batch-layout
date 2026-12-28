# 找电脑里已有的「当天打印文件」：在哪都找得到，有好几个只问一次，没有才问要不要新建。
. (Join-Path $PSScriptRoot '..\src\Update.ps1')
. (Join-Path $PSScriptRoot '..\src\PrintFolder.ps1')

function New-Dir { $p = $args[0]; foreach ($a in @($args | Select-Object -Skip 1)) { $p = Join-Path $p $a }; New-Item -ItemType Directory -Path $p -Force | Out-Null; return $p }
function New-File([string]$dir, [string]$name) { [System.IO.File]::WriteAllText((Join-Path $dir $name), 'x') }

# 一台假电脑：桌面、C 盘、D 盘都是临时文件夹。
function Reset-Pc {
    $script:Pc = New-Dir $TestDrive ([guid]::NewGuid().ToString('N'))
    $script:DataDir = New-Dir $script:Pc 'data'
    $script:DriveD = New-Dir $script:Pc 'D'
    $script:Desk = New-Dir $script:Pc 'C' 'Users' 'me' 'Desktop'
    $script:PrintFolder = ''; $script:FolderState = ''; $script:FolderGone = ''; $script:FolderAsked = $false
    $script:Questions = @(); $script:Choice = ''; $script:Shown = 0; $script:Told = @(); $script:Links = @()
}
function Get-DefaultPrintFolder { return (Join-Path $script:Desk '当天打印文件') }
function Get-SearchPlaces { return @{ Near = @($script:Desk); Drives = @((Join-Path $script:Pc 'C'), $script:DriveD); Depths = @(6, 6) } }
function Get-DesktopLinks { return $script:Links }
function Show-FolderChoice($items, [string]$gone) { $script:Questions += , @{ Paths = @($items | ForEach-Object { $_.Path }); Gone = $gone }; return $script:Choice }
function Show-FolderPicker([string]$mode, [string]$start, [string]$name) { $script:Questions += , @{ Mode = $mode; Name = $name }; return $script:Choice }
function Show-Info($t) { $script:Told += $t }
function Show-PrintFolder { $script:Shown++ }
function Wait-Search { $n = 0; while ($script:FolderState -in 'checking', 'searching' -and $n -lt 200) { Invoke-FolderTick $true; Start-Sleep -Milliseconds 20; $n++ } }
function Open-Tool { Start-PrintFolder; Wait-Search }

Describe '找已有的当天打印文件' {
    It '在 D 盘里面：直接用，不问，也不在桌面新建' {
        Reset-Pc; $real = New-Dir $script:DriveD '工作' '打印' '当天打印文件'; New-File (New-Dir $real '12.25') 'a.tpf'
        Open-Tool; $script:PrintFolder | Should Be $real; $script:Questions.Count | Should Be 0
        Test-Path -LiteralPath (Get-DefaultPrintFolder) | Should Be $false
    }
    It '桌面有一个工具以前自己建的空文件夹：用 D 盘里真的那个，空的不删' {
        Reset-Pc; $empty = New-Dir $script:Desk '当天打印文件' '12.26'; $real = New-Dir $script:DriveD '当天打印文件'; New-File (New-Dir $real '12.25') 'a.tpf'
        Open-Tool; $script:PrintFolder | Should Be $real; $script:Questions.Count | Should Be 0
        Test-Path -LiteralPath $empty | Should Be $true
    }
    It '两个都有文件：问一次，选了就记住，下次打开不再问' {
        Reset-Pc; $a = New-Dir $script:Desk '当天打印文件'; New-File (New-Dir $a '12.26') '1.tpf'; $b = New-Dir $script:DriveD '当天打印文件'; New-File (New-Dir $b '12.25') 'a.tpf'
        $script:Choice = $b; Open-Tool
        $script:Questions.Count | Should Be 1; $script:Questions[0].Paths.Count | Should Be 2; $script:PrintFolder | Should Be $b
        $script:PrintFolder = ''; Open-Tool; $script:PrintFolder | Should Be $b; $script:Questions.Count | Should Be 1
    }
    It '名字差一点（当天打印文件夹、打印文件）：列出来让人选，不自己决定' {
        Reset-Pc; New-Dir $script:DriveD '当天打印文件夹' | Out-Null; New-Dir $script:DriveD '打印文件' '12.25' | Out-Null
        Open-Tool; $script:Questions.Count | Should Be 1; $script:Questions[0].Paths.Count | Should Be 2; $script:PrintFolder | Should Be ''
    }
    It '名字像但里面没有日期文件夹的不算' {
        Reset-Pc; New-Dir $script:DriveD '打印文件' '说明' | Out-Null; $r = New-Dir $script:DriveD 'x' '当天打印文件'
        Open-Tool; $script:PrintFolder | Should Be $r
    }
    It '桌面上是快捷方式：跟着快捷方式走' {
        Reset-Pc; $real = New-Dir $script:Pc 'nas' '打印' '当天打印文件'; New-File $real 'a.tpf'; $script:Links = @($real)
        Open-Tool; $script:PrintFolder | Should Be $real
    }
    It '不进 Windows、Program Files、回收站' {
        Reset-Pc; $c = Join-Path $script:Pc 'C'
        foreach ($n in 'Windows', 'Program Files', '$Recycle.Bin') { New-File (New-Dir $c $n '当天打印文件') 'a.tpf' }
        Open-Tool; $script:PrintFolder | Should Be ''; $script:FolderState | Should Be 'found'
    }
    It '没找全（有的盘没反应）：不自己决定，让人看一眼' {
        $one = @([PSCustomObject]@{ Path = 'x'; Exact = $true; HasFiles = $true })
        Select-PrintFolder $one $true | Should Be 'x'; Select-PrintFolder $one $false | Should Be ''
    }
}

Describe '一个都没有时' {
    It '打开时不打扰，也不新建' { Reset-Pc; Open-Tool; $script:Questions.Count | Should Be 0; Test-Path -LiteralPath (Get-DefaultPrintFolder) | Should Be $false }
    It '开始排版前才问；同意新建后才建，然后可以开始' {
        Reset-Pc; Open-Tool; $script:Choice = Get-DefaultPrintFolder
        Confirm-PrintFolder | Should Be $true; $script:Questions.Count | Should Be 1; Test-Path -LiteralPath (Get-DefaultPrintFolder) | Should Be $true
        $script:Questions[0].Mode | Should Be 'base'; $script:Questions[0].Name | Should Be '当天打印文件'   # straight to picking or making one, no question first
    }
    It '取消：不开始排版，什么都不建' { Reset-Pc; Open-Tool; Confirm-PrintFolder | Should Be $false; Test-Path -LiteralPath (Get-DefaultPrintFolder) | Should Be $false }
}

Describe '开始排版前确认文件夹' {
    It '刚打开就点开始：等找完再开始' {
        Reset-Pc; $r = New-Dir $script:DriveD '当天打印文件'; Start-PrintFolder; Confirm-PrintFolder | Should Be $true; $script:PrintFolder | Should Be $r
    }
    It '记住的文件夹不见了：重新找，先问，不会悄悄换地方，也不会照旧路径新建' {
        Reset-Pc; $old = New-Dir $script:DriveD '旧' '当天打印文件'; Open-Tool; $script:PrintFolder | Should Be $old
        Rename-Item -LiteralPath (Join-Path $script:DriveD '旧') '新'; $new = Join-Path (Join-Path $script:DriveD '新') '当天打印文件'
        $script:Choice = $new; Confirm-PrintFolder | Should Be $true
        $script:Questions[0].Gone | Should Be $old; $script:Questions[0].Paths[0] | Should Be $new
        $script:PrintFolder | Should Be $new; Test-Path -LiteralPath $old | Should Be $false
    }
    It '网络盘刚开机没连上，后来连上了：接着用原来的，不再问' {
        Reset-Pc; $nas = New-Dir $script:DriveD '当天打印文件'; New-File $nas 'a'; Open-Tool; New-File (New-Dir $script:Desk '当天打印文件') 'b'
        Rename-Item -LiteralPath $nas 'off'; Open-Tool; $script:Questions.Count | Should Be 1; $script:PrintFolder | Should Be ''
        Rename-Item -LiteralPath (Join-Path $script:DriveD 'off') '当天打印文件'
        Confirm-PrintFolder | Should Be $true; $script:PrintFolder | Should Be $nas; $script:Questions.Count | Should Be 1
    }
    It '新建不了：说出来，不开始' { Reset-Pc; Open-Tool; New-File $script:Pc 'f'; $script:Choice = Join-Path (Join-Path $script:Pc 'f') 'x'; Confirm-PrintFolder | Should Be $false; $script:Told.Count | Should Be 1 }
    It '记住的不见了又找不到别的：问的时候说是哪个不见了' {
        Reset-Pc; $old = New-Dir $script:DriveD '当天打印文件'; Open-Tool; Remove-Item -LiteralPath $old
        Confirm-PrintFolder | Should Be $false; $script:Questions[0].Gone | Should Be $old
    }
    It '打开时问过、关掉了：不反复弹，开始排版时再问' {
        Reset-Pc; foreach ($p in $script:Desk, $script:DriveD) { New-File (New-Dir $p '当天打印文件') 'a.tpf' }
        Open-Tool; 1..5 | ForEach-Object { Invoke-FolderTick $true }; $script:Questions.Count | Should Be 1
        Confirm-PrintFolder | Should Be $false; $script:Questions.Count | Should Be 2
    }
}

Describe '手动选文件夹' {
    It '选到日期文件夹：用外面那层' { Reset-Pc; $r = New-Dir $script:DriveD '打印'; $d = New-Dir $r '12.26'; Get-PickedFolder $d | Should Be $r }
    It '选到外面那层，里面有当天打印文件：用里面的' { Reset-Pc; $r = New-Dir $script:DriveD '当天打印文件'; Get-PickedFolder $script:DriveD | Should Be $r }
    It '别的文件夹：照选的用' { Reset-Pc; $r = New-Dir $script:DriveD '我的打印'; Get-PickedFolder $r | Should Be $r }
}

Describe '今天的日期文件夹' {
    $day = New-Object DateTime 2026, 1, 5
    foreach ($n in '1.5', '1.05', '01.05', '1-5', '01-05', '1_5', '1月5日', '1月5号', '01月05日', '0105', '2026-01-05', '20260105', '2026年1月5日', '1.5 ') {
        It "已经有「$n」就用它" { Get-FolderDate $n $day | Should Be '1.5' }
    }
    foreach ($n in '2025-01-05', '1.5提前', '1.5八组', '1.15', '11.5', '核对表', '15') { It "「$n」不是今天的" { (Get-FolderDate $n $day) -eq '1.5' | Should Be $false } }
    It '写法不同也不再建第二个' { Reset-Pc; $b = New-Dir $script:Pc 'p'; $d = New-Dir $b '1月5日'; New-Dir $b '1.4' | Out-Null; Get-DayFolderIn $b $day | Should Be $d }
    It '两个写法都有：用有文件的那个' { Reset-Pc; $b = New-Dir $script:Pc 'p'; New-Dir $b '1.5' | Out-Null; $d = New-Dir $b '01-05'; New-File $d 'a'; Get-DayFolderIn $b $day | Should Be $d }
    It '还没有：用 1.5 这种写法' { Reset-Pc; $b = New-Dir $script:Pc 'p'; Get-DayFolderIn $b $day | Should Be (Join-Path $b '1.5') }
}

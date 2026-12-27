# 「设置」里的另外两个工具：看得出插件装没装、点一下就下载并打开它的安装文件、统计网页直接打开。
. (Join-Path $PSScriptRoot '..\src\Update.ps1')
. (Join-Path $PSScriptRoot '..\src\Tools.ps1')
function Show-Info([string]$text) { $script:Said += $text }
function Open-Outside([string]$what) { $script:Opened += $what; if ($script:NoOpen) { throw '打不开' } }

function New-Pc { return (New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))) -Force).FullName }
function New-Plugin([string]$pc, [string]$folder = '打印计划插件', [string]$name = '生产计划组别统计') {
    $dir = Join-Path $pc $folder; New-Item -ItemType Directory -Path (Join-Path $dir 'local_helper') -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $dir 'manifest.json'), "{`"name`":`"$name`",`"version`":`"2.23.0`"}")
    return $dir
}
function Add-Helper([string]$pc, [string]$dir) {   # what the plugin's installer leaves
    $d = Join-Path $pc '生产计划助手'; New-Item -ItemType Directory -Path $d -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $d 'com.haoyipod.zhuanps.json'), (ConvertTo-Json @{ path = (Join-Path $dir 'local_helper\host.bat') }))
}
function Add-Loaded([string]$pc, [string]$dir, [string]$browser = 'Google\Chrome', [string]$file = 'Secure Preferences', [string]$prof = 'Default') {
    $d = Join-Path $pc "$browser\User Data\$prof"; New-Item -ItemType Directory -Path $d -Force | Out-Null
    # as the browser writes it: one line, backslashes doubled, Chinese as it is; store extensions have a short path
    $p = $dir.Replace('\', '\\')
    [System.IO.File]::WriteAllText((Join-Path $d $file), '{"extensions":{"settings":{"nmm":{"path":"nmm\\1.0_0"},"abc":{"location":4,"path":"' + $p + '"}}}}')
}

Describe '看得出插件装没装' {
    It '新电脑：没装' { $s = Get-PluginState (New-Pc); $s.State | Should Be 'none'; Get-PluginMenuText $s | Should Be '安装打印计划插件' }
    foreach ($c in @(@('Google\Chrome', 'Secure Preferences', 'Default'), @('Google\Chrome', 'Preferences', 'Profile 2'), @('Microsoft\Edge', 'Secure Preferences', 'Default'))) {
        It "装好了（$($c -join ' / ')）：写着版本" {
            $pc = New-Pc; $dir = New-Plugin $pc; Add-Helper $pc $dir; Add-Loaded $pc $dir $c[0] $c[1] $c[2]
            $s = Get-PluginState $pc; $s.State | Should Be 'loaded'; Get-PluginMenuText $s | Should Be '打印计划插件：已装好 2.23.0'
        }
    }
    It '浏览器里手动加载、没装过助手的老办法，也算装好' { $pc = New-Pc; Add-Loaded $pc (New-Plugin $pc '桌面 插件'); (Get-PluginState $pc).State | Should Be 'loaded' }
    It '文件放好了、浏览器里还没加载：说还差一步' { $pc = New-Pc; Add-Helper $pc (New-Plugin $pc); $s = Get-PluginState $pc; $s.State | Should Be 'placed'; (Get-PluginMenuText $s) -like '*还差*' | Should Be $true }
    It '浏览器里是别的插件：不算' { $pc = New-Pc; Add-Loaded $pc (New-Plugin $pc 'x' '别的插件'); (Get-PluginState $pc).State | Should Be 'none' }
    It '插件文件夹已经删了：不算' { $pc = New-Pc; $dir = New-Plugin $pc; Add-Helper $pc $dir; Add-Loaded $pc $dir; Remove-Item $dir -Recurse -Force; (Get-PluginState $pc).State | Should Be 'none' }
    It '浏览器的文件读不懂：不出错' { $pc = New-Pc; $d = Join-Path $pc 'Google\Chrome\User Data\Default'; New-Item -ItemType Directory $d -Force | Out-Null; [System.IO.File]::WriteAllText("$d\Preferences", '{"path":"C:\\坏'); (Get-PluginState $pc).State | Should Be 'none' }
    It '浏览器正开着、占着文件：照样读得到' {
        $pc = New-Pc; $dir = New-Plugin $pc; Add-Loaded $pc $dir
        $h = [System.IO.File]::Open("$pc\Google\Chrome\User Data\Default\Secure Preferences", 'Open', 'ReadWrite', 'ReadWrite')
        try { (Get-PluginState $pc).State | Should Be 'loaded' } finally { $h.Dispose() }
    }
}

Describe '点一下就装' {
    $good = [System.Text.Encoding]::UTF8.GetBytes("@echo off`r`n# 装 local_helper/install.ps1`r`n")
    function Press($bytes) { $script:Opened = @(); $script:Said = @(); $script:NoOpen = $false; $script:PluginTask = @{ IsCompleted = $true; Result = $bytes } }
    It '下载好：存成 .bat 打开，一个字节不差' {
        Press $good; $t = Invoke-PluginTick
        $script:Opened.Count | Should Be 1; (Split-Path -Leaf $script:Opened[0]) | Should Be '安装打印计划插件.bat'
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:Opened[0])) | Should Be ([Convert]::ToBase64String($good))
        $t -like '*安装窗口打开了*' | Should Be $true
    }
    It '说一次就停' { Press $good; [void](Invoke-PluginTick); Invoke-PluginTick | Should Be $null; $script:Opened.Count | Should Be 1 }
    It '还在下载：先等着' { Press $good; $script:PluginTask.IsCompleted = $false; Invoke-PluginTick | Should Be $null; $script:Opened.Count | Should Be 0; $script:PluginTask = $null }
    foreach ($b in @(@('没网', $null), @('下来的是网页', [System.Text.Encoding]::UTF8.GetBytes('<html>404</html>')), @('空的', [byte[]]@()))) {
        It "$($b[0])：不打开，说明白" { Press $b[1]; (Invoke-PluginTick) -like '*没下载下来*' | Should Be $true; $script:Opened.Count | Should Be 0 }
    }
    It '打不开：说明白，不弹窗' { Press $good; $script:NoOpen = $true; (Invoke-PluginTick) -like '*没打开*' | Should Be $true; $script:Said.Count | Should Be 0 }
    It '统计网页：直接打开，网址里没有钥匙' { $script:Opened = @(); $script:NoOpen = $false; Open-ReportPage; $script:Opened | Should Be 'https://markyangl.github.io/print-meter-report/' }
}

Describe '记下工具装在哪' {
    It '写一次，换了位置再改' {
        $script:DataDir = New-Pc; Save-InstallDir 'C:\工具\蒙泰批量排版'; $f = Join-Path $script:DataDir 'install_dir.txt'
        [System.IO.File]::ReadAllText($f) | Should Be 'C:\工具\蒙泰批量排版'
        Save-InstallDir 'D:\新'; [System.IO.File]::ReadAllText($f) | Should Be 'D:\新'
    }
}

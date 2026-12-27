# The other two tools, offered in the settings menu: the browser plugin (its own installer is fetched and opened)
# and the web page (just opened). Needs MtUpdate and Write-DataFile from Update.ps1, Show-Info from Main.ps1.

$script:PluginInstallerUrl = 'https://raw.githubusercontent.com/MARKYangL/production-plan-helper-release/main/extension/%E5%AE%89%E8%A3%85%E6%89%93%E5%8D%B0%E8%AE%A1%E5%88%92%E6%8F%92%E4%BB%B6.bat'
$script:ReportPageUrl = 'https://markyangl.github.io/print-meter-report/'
$script:PluginName = '生产计划组别统计'   # the name in its manifest.json

# Where this tool is, for its one-file installer and for the plugin.
function Save-InstallDir([string]$dir) {
    $f = Join-Path $script:DataDir 'install_dir.txt'
    try { if ([System.IO.File]::ReadAllText($f).Trim() -eq $dir) { return } } catch { }
    Write-DataFile 'install_dir.txt' $dir
}

function Read-Shared([string]$file) {   # the browser may have the file open
    $s = New-Object System.IO.FileStream($file, 'Open', 'Read', 'ReadWrite, Delete')
    try { return (New-Object System.IO.StreamReader($s, [System.Text.Encoding]::UTF8)).ReadToEnd() } finally { $s.Dispose() }
}
# Version of the plugin in this folder, '' when it is something else.
function Get-PluginVersion([string]$dir) {
    try { $m = ConvertFrom-Json (Read-Shared (Join-Path $dir 'manifest.json')); if ($m.name -eq $script:PluginName) { return [string]$m.version } } catch { }
    return ''
}
# Loaded = the browser uses it; placed = its files are there, but nobody has loaded them in the browser yet.
function Get-PluginState([string]$local = $env:LOCALAPPDATA) {
    foreach ($b in 'Google\Chrome\User Data', 'Microsoft\Edge\User Data') {
        foreach ($p in @(Get-ChildItem -LiteralPath (Join-Path $local $b) -Directory -ErrorAction SilentlyContinue)) {
            foreach ($n in 'Secure Preferences', 'Preferences') {
                $f = Join-Path $p.FullName $n
                if (-not (Test-Path -LiteralPath $f)) { continue }
                try {
                    foreach ($m in [regex]::Matches((Read-Shared $f), '"path"\s*:\s*("(?:[A-Za-z]:|\\\\)(?:[^"\\]|\\.)*")')) {
                        $v = Get-PluginVersion ((ConvertFrom-Json "{`"p`":$($m.Groups[1].Value)}").p)
                        if ($v) { return @{ State = 'loaded'; Version = $v } }
                    }
                } catch { }
            }
        }
    }
    try {
        $hostFile = (ConvertFrom-Json (Read-Shared (Join-Path $local '生产计划助手\com.haoyipod.zhuanps.json'))).path
        $v = Get-PluginVersion (Split-Path -Parent (Split-Path -Parent $hostFile))
        if ($v) { return @{ State = 'placed'; Version = $v } }
    } catch { }
    return @{ State = 'none'; Version = '' }
}
function Get-PluginMenuText($s) {
    switch ($s.State) {
        'loaded' { return "打印计划插件：已装好 $($s.Version)" }
        'placed' { return '打印计划插件：还差在浏览器里加载，点这里接着装' }
        default { return '安装打印计划插件' }
    }
}

# The plugin's own installer, from its public repository. It opens a window that leads through the two steps in the browser.
function Test-PluginInstaller([byte[]]$bytes) {
    if (-not $bytes) { return $false }
    $t = [System.Text.Encoding]::UTF8.GetString($bytes)
    return ($t.StartsWith('@echo off') -and $t.Contains('local_helper/install.ps1'))
}
$script:PluginTask = $null
function Start-PluginInstall {
    if ($script:PluginTask) { return }
    $script:PluginTask = [MtUpdate]::Download($script:PluginInstallerUrl)
}
# Called every second by the window. Returns the line to show, or $null while there is nothing to say.
function Invoke-PluginTick {
    if (-not $script:PluginTask -or -not $script:PluginTask.IsCompleted) { return $null }
    $bytes = $script:PluginTask.Result; $script:PluginTask = $null
    if (-not (Test-PluginInstaller $bytes)) { return '插件的安装文件没下载下来。看看网络，过一会儿在「设置」里再点一次。' }
    try {
        $dir = Join-Path ([System.IO.Path]::GetTempPath()) 'mengtai_tools'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $bat = Join-Path $dir '安装打印计划插件.bat'
        [System.IO.File]::WriteAllBytes($bat, $bytes)
        Open-Outside $bat
        return '插件的安装窗口打开了，照着里面写的做就行。'
    } catch { return "插件的安装窗口没打开：$($_.Exception.Message)" }
}
function Open-Outside([string]$what) { Start-Process -FilePath $what }
function Open-ReportPage {
    try { Open-Outside $script:ReportPageUrl } catch { Show-Info "浏览器没打开。请在浏览器里输入：`n$($script:ReportPageUrl)" }
}

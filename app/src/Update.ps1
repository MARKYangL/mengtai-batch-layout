# When the tool looks for a new version, and what is kept while it closes and opens again. Dot-source this file.
# The new version itself is put in place by app\start.ps1; this file only looks and decides. Needs Show-Ask,
# Show-Info, Show-NewVersion and Restart-ForUpdate from Main.ps1, and $script:AppVersion.

$script:DataDir = Join-Path $(if ($env:APPDATA) { $env:APPDATA } else { [System.IO.Path]::GetTempPath() }) 'mengtai_batch'
$script:UpdateUrl = 'https://codeload.github.com/MARKYangL/mengtai-batch-layout/zip/refs/heads/main'
$script:IdleBeforeSwap = 300   # seconds without mouse or keyboard before the tool changes itself
$script:NewVersion = ''        # a version found online that is not the running one
$script:UpdateTask = $null
$script:UpdateAsked = $false
$script:LastUpdateCheck = Get-Date   # start.ps1 has just looked

if (-not ('MtUpdate' -as [type])) {
Add-Type -TypeDefinition @"
#pragma warning disable
using System;
using System.IO;
using System.Net;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
public static class MtUpdate {
    [StructLayout(LayoutKind.Sequential)] struct LastInput { public uint Size; public uint Time; }
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LastInput i);
    // Seconds since the mouse or keyboard was last used, in any program.
    public static int IdleSeconds() {
        var i = new LastInput(); i.Size = 8;
        if (!GetLastInputInfo(ref i)) return 0;
        return (int)(unchecked((uint)Environment.TickCount - i.Time) / 1000);
    }
    // Downloads away from the window's thread, so a slow network never freezes the window. Null when it fails.
    public static Task<byte[]> Download(string url) {
        return Task.Run(() => {
            try {
                ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
                var q = (HttpWebRequest)WebRequest.Create(url); q.Timeout = 15000; q.ReadWriteTimeout = 15000;
                using (var r = q.GetResponse()) using (var s = r.GetResponseStream()) using (var m = new MemoryStream()) { s.CopyTo(m); return m.ToArray(); }
            } catch { return (byte[])null; }
        });
    }
}
"@
}
function Get-IdleSeconds { return [MtUpdate]::IdleSeconds() }
function Start-UpdateDownload { return [MtUpdate]::Download($script:UpdateUrl) }

# ---------- the setting: open = when opened, hourly = also every hour, manual = only when asked ----------
$script:UpdateModes = @(@('open', '打开程序时'), @('hourly', '打开时，之后每小时自动'), @('manual', '只在我点「检查更新」时'))

function Get-UpdateMode {
    $f = Join-Path $script:DataDir 'update_mode.txt'
    try { $m = [System.IO.File]::ReadAllText($f).Trim() } catch { return 'open' }
    if (@($script:UpdateModes | Where-Object { $_[0] -eq $m }).Count -eq 0) { return 'open' }
    return $m
}
function Write-DataFile([string]$name, [string]$text) {
    if (-not (Test-Path -LiteralPath $script:DataDir)) { New-Item -ItemType Directory -Path $script:DataDir -Force | Out-Null }
    [System.IO.File]::WriteAllText((Join-Path $script:DataDir $name), $text)
}
function Set-UpdateMode([string]$mode) { Write-DataFile 'update_mode.txt' $mode }

# ---------- looking ----------
# The version number inside the downloaded zip, or $null when it is not a usable download.
function Get-ZipVersion([byte[]]$bytes) {
    if (-not $bytes) { return $null }
    try {
        Add-Type -AssemblyName System.IO.Compression
        $zip = New-Object System.IO.Compression.ZipArchive (New-Object System.IO.MemoryStream (, $bytes))
        $entry = @($zip.Entries | Where-Object { $_.FullName -like '*/app/version.txt' })[0]
        $r = New-Object System.IO.StreamReader $entry.Open()
        try { $v = $r.ReadToEnd().Trim() } finally { $r.Dispose(); $zip.Dispose() }
        if ($v) { return $v }
    } catch { }
    return $null
}

# A version that did not open on this PC and was rolled back by start.ps1.
function Test-BadVersion([string]$ver) {
    try { return ([System.IO.File]::ReadAllText((Join-Path $script:DataDir 'bad_version.txt')).Trim() -eq $ver) } catch { return $false }
}

function Start-UpdateCheck([bool]$asked) {
    if ($asked) { $script:UpdateAsked = $true }
    if ($script:UpdateTask) { return }
    $script:LastUpdateCheck = Get-Date
    $script:UpdateTask = Start-UpdateDownload
}

# Called every second by the window. $free is false during a batch and while a message is open: nothing happens then,
# a finished download just waits.
function Invoke-UpdateTick([bool]$free) {
    if (-not $free) { return }
    if ($script:UpdateTask) {
        if (-not $script:UpdateTask.IsCompleted) { return }
        $found = Get-ZipVersion $script:UpdateTask.Result
        $asked = $script:UpdateAsked
        $script:UpdateTask = $null; $script:UpdateAsked = $false
        if ($found) { $script:NewVersion = $(if ($found -ne $script:AppVersion) { $found } else { '' }) }
        Show-NewVersion
        if (-not $asked) { return }
        if (-not $found) { Show-Info '现在连不上网，没法检查更新。现在的版本照常能用。'; return }
        if (-not $script:NewVersion) { Show-Info "已经是最新版（$($script:AppVersion)）。"; return }
        $text = "有新版 $found，现在用的是 $($script:AppVersion)。`n`n现在更新吗？程序会关掉再自己打开，选的文件夹、勾选和文档名都会留着。"
        if (Test-BadVersion $found) { $text = "这个新版上次在这台电脑上打不开，已经退回过旧版。`n`n" + $text }
        if ((Show-Ask $text 'YesNo') -eq 'Yes') { Restart-ForUpdate }
        return
    }
    if ((Get-UpdateMode) -ne 'hourly') { return }
    if ($script:NewVersion -and -not (Test-BadVersion $script:NewVersion) -and (Get-IdleSeconds) -ge $script:IdleBeforeSwap) { Restart-ForUpdate; return }
    if (((Get-Date) - $script:LastUpdateCheck).TotalMinutes -ge 60) { Start-UpdateCheck $false }
}

# ---------- what is kept while the tool closes and opens again ----------
function Save-Reopen([hashtable]$state) {
    $s = $state.Clone(); $s.From = $script:AppVersion; $s.Rows = @($state.Rows)
    Write-DataFile 'reopen.json' (ConvertTo-Json $s -Depth 4)
}
function Read-Reopen {
    $f = Join-Path $script:DataDir 'reopen.json'
    try {
        if (-not (Test-Path -LiteralPath $f)) { return $null }
        if (((Get-Date) - [System.IO.File]::GetLastWriteTime($f)).TotalHours -gt 12) { return $null }   # a message of start.ps1 may have waited all night
        return (ConvertFrom-Json ([System.IO.File]::ReadAllText($f)))
    } catch { return $null }
}
function Clear-Reopen { Remove-Item -LiteralPath (Join-Path $script:DataDir 'reopen.json') -Force -ErrorAction SilentlyContinue }

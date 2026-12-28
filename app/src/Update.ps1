# Updates are automatic: the tool looks when it opens (app\start.ps1) and every hour while it is open, and changes itself
# once nobody has used the PC for a while, never during a run. Here: looking, deciding, and what is kept while it closes
# and opens again. Dot-source this file. Needs Show-Ask, Show-Info, Show-Checked and Restart-ForUpdate from Main.ps1,
# and $script:AppVersion.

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

function Write-DataFile([string]$name, [string]$text) {
    if (-not (Test-Path -LiteralPath $script:DataDir)) { New-Item -ItemType Directory -Path $script:DataDir -Force | Out-Null }
    [System.IO.File]::WriteAllText((Join-Path $script:DataDir $name), $text)
}

# ---------- looking ----------
# The version number inside the downloaded zip, or $null when it is not a usable download.
function Get-ZipVersion([byte[]]$bytes) { return (Get-ZipText $bytes '*/app/version.txt') }
function Get-ZipText([byte[]]$bytes, [string]$name) {
    if (-not $bytes) { return $null }
    try {
        Add-Type -AssemblyName System.IO.Compression
        $zip = New-Object System.IO.Compression.ZipArchive (New-Object System.IO.MemoryStream (, $bytes))
        $entry = @($zip.Entries | Where-Object { $_.FullName -like $name })[0]
        if ($null -eq $entry) { $zip.Dispose(); return $null }
        $r = New-Object System.IO.StreamReader $entry.Open()
        try { $v = $r.ReadToEnd().Trim() } finally { $r.Dispose(); $zip.Dispose() }
        if ($v) { return $v }
    } catch { }
    return $null
}

# A release can go to one PC first. app\rollout.txt in the download says so: the version, then when it was released (seconds
# since 1970, UTC) or "all". PCs that were not chosen (设置 -> 这台先试新版) take it a day later, by themselves.
# Without the file, or when it speaks of another version, everybody takes it at once. start.ps1 has the same rule.
$script:FirstPcFile = 'first_pc.txt'
$script:TryFirstHours = 24
function Test-FirstPc { return (Test-Path -LiteralPath (Join-Path $script:DataDir $script:FirstPcFile)) }
function Set-FirstPc([bool]$on) { if ($on) { Write-DataFile $script:FirstPcFile '1' } else { Remove-Item -LiteralPath (Join-Path $script:DataDir $script:FirstPcFile) -Force -ErrorAction SilentlyContinue } }
function Get-RolloutTime([string]$text, [string]$ver) {
    $l = @($text -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ }); $at = 0L
    if ($l.Count -lt 2 -or $l[0] -ne $ver -or -not [long]::TryParse($l[1], [ref]$at)) { return $null }
    return (New-Object DateTime 1970, 1, 1, 0, 0, 0, ([DateTimeKind]::Utc)).AddSeconds($at).AddHours($script:TryFirstHours).ToLocalTime()
}
# When this PC may take the version, $null = now.
function Get-HoldUntil([byte[]]$bytes, [string]$ver) {
    if (Test-FirstPc) { return $null }
    $t = Get-RolloutTime (Get-ZipText $bytes '*/app/rollout.txt') $ver
    if ($null -eq $t -or (Get-Date) -ge $t) { return $null }
    return $t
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
        $bytes = $script:UpdateTask.Result; $found = Get-ZipVersion $bytes
        $asked = $script:UpdateAsked
        # Another PC tries it first: not taken by itself yet. Pressing 马上检查更新 takes it anyway.
        # A version found earlier is not online any more then, so nothing is waiting either.
        if ($found -and -not $asked -and $found -ne $script:AppVersion -and (Get-HoldUntil $bytes $found)) { $found = $null; $script:NewVersion = '' }
        $script:UpdateTask = $null; $script:UpdateAsked = $false
        if ($found) { $script:NewVersion = $(if ($found -ne $script:AppVersion) { $found } else { '' }) }
        if ($asked) { Show-Checked }
        if (-not $asked) { return }
        if (-not $found) { Show-Info '现在连不上网，没法检查更新。现在的版本照常能用。'; return }
        if (-not $script:NewVersion) { Show-Info "已经是最新版（$($script:AppVersion)）。"; return }
        # The press was the yes. Only a version that did not open here before is worth a question.
        if ((Test-BadVersion $found) -and (Show-Ask "新版 $found 上次在这台电脑上打不开，已经退回过旧版。`n`n再试一次吗？" 'YesNo') -ne 'Yes') { return }
        Restart-ForUpdate $true
        return
    }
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

# Names and paths for the Mengtai main window. Pure logic. Dot-source this file.

function Get-OutputPaths([string]$dayFolder, [string]$name) {
    return @{ Tpf = (Join-Path $dayFolder ($name + '.tpf')); Prn = (Join-Path $dayFolder ($name + '.prn')) }
}

# "…自动排版 - [untitled.tpf (12%)]" -> "untitled.tpf"; '' when no document is open.
function Get-DocTitle([string]$mainTitle) {
    if ($mainTitle -match '\[(.+?)\s*\(\d+%\)\]') { return $Matches[1] }
    return ''
}

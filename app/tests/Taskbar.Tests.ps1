# 固定到任务栏：窗口告诉 Windows 用什么打开、叫什么、用哪个图标；快捷方式和已经固定的图标对得上窗口。
. (Join-Path $PSScriptRoot '..\src\Taskbar.ps1')
Add-Type -AssemblyName System.Windows.Forms

$ID = 5; $COMMAND = 2; $ICON = 3; $NAME = 4
function New-Install([switch]$NoExe) {
    $base = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + ' 排版 工具')
    New-Item -ItemType Directory -Path (Join-Path $base 'app') -Force | Out-Null
    if (-not $NoExe) { [System.IO.File]::WriteAllText((Join-Path $base '蒙泰批量排版.exe'), 'x') }
    return $base
}
function New-Lnk([string]$path, [string]$target, [string]$arguments = '') {
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
    $s.TargetPath = $target; $s.Arguments = $arguments; $s.Save()
}
function Get-Hash([string]$path) { return [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($path)) }

Describe '固定运行中的窗口' {
    It '记住的是工具的 exe、名字和图标，不是 PowerShell' {
        $base = New-Install; $exe = Join-Path $base '蒙泰批量排版.exe'
        $f = New-Object System.Windows.Forms.Form
        try {
            Set-TaskbarWindow $f.Handle $base
            [MtTaskbar]::WindowValue($f.Handle, $COMMAND) | Should Be "`"$exe`""
            [MtTaskbar]::WindowValue($f.Handle, $NAME) | Should Be '蒙泰批量排版'
            [MtTaskbar]::WindowValue($f.Handle, $ICON) | Should Be "$exe,0"
            [MtTaskbar]::WindowValue($f.Handle, $ID) | Should Be 'MARKYangL.MengtaiBatchLayout'
        } finally { $f.Dispose() }
    }
    It 'exe 没生成出来的电脑：直接打开启动脚本，图标照样是自己的' {
        $base = New-Install -NoExe
        $o = Get-OpenCommand $base
        ($o.Command -like "powershell.exe *-File `"$base\app\start.ps1`"") | Should Be $true
        $o.Icon | Should Be "$base\app\app.ico,0"
    }
    It '窗口关掉前清干净' {
        $f = New-Object System.Windows.Forms.Form
        try {
            Set-TaskbarWindow $f.Handle (New-Install)
            Clear-TaskbarWindow $f.Handle
            foreach ($k in $ID, $COMMAND, $ICON, $NAME) { [MtTaskbar]::WindowValue($f.Handle, $k) | Should Be '' }
        } finally { $f.Dispose() }
    }
}

Describe '快捷方式和已经固定的图标' {
    It '桌面图标、从它固定的图标：和窗口算同一个，不会多出一个图标' {
        $base = New-Install; $exe = Join-Path $base '蒙泰批量排版.exe'; $lnk = Join-Path $base '蒙泰批量排版.lnk'
        New-Lnk $lnk $exe
        [MtTaskbar]::ReadShortcut($lnk)[1] | Should Be ''
        Repair-Shortcuts $base @($base)
        $r = [MtTaskbar]::ReadShortcut($lnk)
        $r[0] | Should Be $exe; $r[1] | Should Be 'MARKYangL.MengtaiBatchLayout'
    }
    It '已经对的不再写' {
        $base = New-Install; $lnk = Join-Path $base 'a.lnk'
        New-Lnk $lnk (Join-Path $base '蒙泰批量排版.exe'); Repair-Shortcuts $base @($base)
        $old = (Get-Date).AddDays(-3); [System.IO.File]::SetLastWriteTime($lnk, $old)
        Repair-Shortcuts $base @($base)
        [System.IO.File]::GetLastWriteTime($lnk) | Should Be $old
    }
    It '以前固定错的（打开的是 PowerShell）：改成打开工具' {
        $base = New-Install; $exe = Join-Path $base '蒙泰批量排版.exe'; $lnk = Join-Path $base 'Windows PowerShell.lnk'
        New-Lnk $lnk "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" '-NoProfile'
        [MtTaskbar]::FixShortcut($lnk, 'MARKYangL.MengtaiBatchLayout', '', '')
        Repair-Shortcuts $base @($base)
        $r = [MtTaskbar]::ReadShortcut($lnk)
        $r[0] | Should Be $exe; $r[1] | Should Be 'MARKYangL.MengtaiBatchLayout'; $r[2] | Should Be ''; $r[3] | Should Be "$exe,0"
    }
    It '别的程序的图标一个字节都不动，真的 PowerShell 也不动' {
        $base = New-Install; $ps = Join-Path $base 'Windows PowerShell.lnk'; $note = Join-Path $base '记事本.lnk'
        New-Lnk $ps "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"; New-Lnk $note "$env:SystemRoot\notepad.exe"
        $before = @((Get-Hash $ps), (Get-Hash $note))
        Repair-Shortcuts $base @($base)
        Get-Hash $ps | Should Be $before[0]; Get-Hash $note | Should Be $before[1]
    }
    It '坏的快捷方式、没有的文件夹：跳过，别的照样改' {
        $base = New-Install; $lnk = Join-Path $base 'z.lnk'
        [System.IO.File]::WriteAllText((Join-Path $base 'a.lnk'), 'bad'); New-Lnk $lnk (Join-Path $base '蒙泰批量排版.exe')
        Repair-Shortcuts $base @((Join-Path $base '没有'), $base)
        [MtTaskbar]::ReadShortcut($lnk)[1] | Should Be 'MARKYangL.MengtaiBatchLayout'
    }
    It 'exe 没生成出来：什么都不改' {
        $base = New-Install -NoExe; $lnk = Join-Path $base 'a.lnk'; New-Lnk $lnk "$env:SystemRoot\notepad.exe"
        [MtTaskbar]::FixShortcut($lnk, 'MARKYangL.MengtaiBatchLayout', '', ''); $h = Get-Hash $lnk
        Repair-Shortcuts $base @($base)
        Get-Hash $lnk | Should Be $h
    }
}

. (Join-Path $PSScriptRoot '..\src\DtpNames.ps1')

Describe 'Get-OutputPaths' {
    It 'tpf and prn in the day folder' {
        $p = Get-OutputPaths 'C:\x\当天打印文件\12.21' '5 八组 18-28、58-78'
        $p.Tpf | Should Be 'C:\x\当天打印文件\12.21\5 八组 18-28、58-78.tpf'
        $p.Prn | Should Be 'C:\x\当天打印文件\12.21\5 八组 18-28、58-78.prn'
    }
}

Describe 'Get-DocTitle' {
    It 'document name from the main title' { Get-DocTitle '蒙泰彩色电子出版系统 V6.1-自动排版 - [untitled.tpf (12%)]' | Should Be 'untitled.tpf' }
    It 'no document open' { Get-DocTitle '蒙泰彩色电子出版系统 V6.1-自动排版' | Should Be '' }
}

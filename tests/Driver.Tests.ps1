. (Join-Path $PSScriptRoot '..\src\TitleParse.ps1')

Describe 'ConvertFrom-TitleText' {
    It 'reads counts' {
        $r = ConvertFrom-TitleText '蒙泰自动排版系统 (总图片数:60 总份数:60)'
        $r.Images | Should Be 60
        $r.Copies | Should Be 60
        $r.Success | Should Be $false
    }
    It 'tolerates full-width colon and OCR spaces' {
        (ConvertFrom-TitleText '蒙 泰 自 动 排 版 系 统 ( 总 图 片 数 ： 6 0 总 份 数 ： 6 0 )').Images | Should Be 60
    }
    It 'reads zero' {
        (ConvertFrom-TitleText '蒙泰自动排版系统 (总图片数:0 总份数:0)').Images | Should Be 0
    }
    It 'detects success' {
        (ConvertFrom-TitleText '排版成功').Success | Should Be $true
    }
    It 'garbage gives no count' {
        ($null -eq (ConvertFrom-TitleText '').Images) | Should Be $true
    }
}

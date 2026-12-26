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

Describe '标题栏数字读成字母' {
    It '工作电脑上真实读到的 IOO / 1開' {
        $r = ConvertFrom-TitleText '蒙 泰 自 动 排 版 系 统 （ 总 图 片 数 ： IOO 总 份 数 ： 1開 ）'
        $r.Images | Should Be 100
        $r.Exact | Should Be $false
        ($null -eq $r.Copies) | Should Be $true
    }
    It '1 到 4 位数，1 和 0 换成各种相像的字' {
        $bad = 0
        foreach ($n in @(0, 1, 10, 11, 100, 101, 110, 111, 1000, 1001, 1010, 1100, 1101, 1110, 1111, 2010, 5108)) {
            foreach ($one in 'I', 'l', '|', 'i', '!') {
                foreach ($zero in 'O', 'o', [string][char]0x3007) {
                    $s = ([string]$n).Replace('1', $one).Replace('0', $zero)
                    $r = ConvertFrom-TitleText "蒙泰自动排版系统 (总图片数:$s 总份数:$s)"
                    if ($r.Images -ne $n -or $r.Copies -ne $n) { $bad++ }
                }
            }
        }
        $bad | Should Be 0
    }
    It '有认不出的字就不算数，不会只取前半截' {
        foreach ($s in '1開', '10?', '開0', '1.0', '') {
            ($null -eq (ConvertFrom-TitleText "蒙泰自动排版系统 (总图片数:$s 总份数:$s)").Images) | Should Be $true
        }
    }
    It '后半截被切掉时不算数' { ($null -eq (ConvertFrom-TitleText '蒙泰自动排版系统 (总图片数:10').Images) | Should Be $true }
    It '自动 不会被当成 成功' { (ConvertFrom-TitleText '蒙泰自功排版系统 (总图片数:10 总份数:10)').Success | Should Be $false }
}

Describe 'Resolve-CountReadings' {
    function New-Reading($n, $exact = $true) { return @{ Images = $n; Exact = $exact } }
    It '一次读清楚就算' { (Resolve-CountReadings @((New-Reading 100), (New-Reading $null)) 100).State | Should Be 'match' }
    It '字母换算的要有两次一样' {
        (Resolve-CountReadings @((New-Reading 100 $false), (New-Reading 100 $false)) 100).State | Should Be 'match'
        (Resolve-CountReadings @((New-Reading 100 $false), (New-Reading $null)) 100).State | Should Be 'unclear'
    }
    It '真的少一个：明确说不一样' {
        $r = Resolve-CountReadings @((New-Reading 99), (New-Reading 99), (New-Reading $null)) 100
        $r.State | Should Be 'differs'; $r.Images | Should Be 99
    }
    It '读法互相矛盾：不算对上' {
        (Resolve-CountReadings @((New-Reading 100), (New-Reading 106), (New-Reading 100)) 100).State | Should Be 'unclear'
        (Resolve-CountReadings @((New-Reading 100 $false), (New-Reading 99), (New-Reading 99)) 100).State | Should Be 'unclear'
    }
    It '全都读不出' { (Resolve-CountReadings @((New-Reading $null), (New-Reading $null)) 100).State | Should Be 'unclear' }
}

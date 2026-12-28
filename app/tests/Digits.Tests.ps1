# 标题栏的数字：画出各种标题栏，看读出来的是不是画上去的那个数。读不准可以，读错不行。
Add-Type -AssemblyName System.Drawing
try { Add-Type -AssemblyName System.Windows.Forms } catch { }
. (Join-Path $PSScriptRoot '..\src\Locate.ps1')
. (Join-Path $PSScriptRoot '..\src\Digits.ps1')

# Fonts that hold Chinese and are on this PC. The last ones are for test machines without the Windows fonts.
$script:TestFonts = @('Microsoft YaHei UI', 'Microsoft YaHei', 'SimSun', 'Noto Sans CJK SC', 'WenQuanYi Zen Hei' | Where-Object { try { [void](New-Object System.Drawing.FontFamily $_); $true } catch { $false } })
$script:DigitFonts = @($script:DigitFonts + $script:TestFonts | Select-Object -Unique)
$script:Themes = @(@('White', 'Black'), @('White', 'DimGray'), @('#202020', 'White'), @('#0078D7', 'White'), @('#F3F3F3', '#1E1E1E'), @('#2B2B2B', '#A0A0A0'))

function New-TitlePicture([string]$text, [string]$font = $script:TestFonts[0], [double]$scale = 1, $theme = @('White', 'Black'), [string]$hint = 'ClearTypeGridFit') {
    $bmp = New-Object System.Drawing.Bitmap ([int](530 * $scale)), ([int](30 * $scale))
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.ColorTranslator]::FromHtml($theme[0]))
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]$hint
    $f = New-Object System.Drawing.Font $font, ([single][Math]::Round(12 * $scale)), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $brush = New-Object System.Drawing.SolidBrush ([System.Drawing.ColorTranslator]::FromHtml($theme[1]))
    $g.DrawString($text, $f, $brush, 3, ([single](6 * $scale)), [System.Drawing.StringFormat]::GenericTypographic)
    $brush.Dispose(); $f.Dispose(); $g.Dispose()
    return $bmp
}
function Read-Drawn($images, $copies = $images, $font = $script:TestFonts[0], $scale = 1, $theme = @('White', 'Black'), $hint = 'ClearTypeGridFit') {
    $bmp = New-TitlePicture "蒙泰自动排版系统 (总图片数:$images 总份数:$copies)" $font $scale $theme $hint
    try { return (Read-TitleDigits $bmp) } finally { $bmp.Dispose() }
}

Describe 'Read-TitleDigits' {
    It '0 到 9 每个数字，在个位、十位、百位都认得准（100% 缩放）' {
        $bad = @()
        foreach ($d in 0..9) { foreach ($n in $d, (70 + $d), (200 + $d), (10 * $d + 6), (100 * $d + 35)) {
            if ($n -eq 6 -and $d -eq 0) { continue }
            $r = Read-Drawn $n
            if ($r.Images -ne $n) { $bad += "$n 读成 '$($r.Images)' $($r.Text)" }
        } }
        ($bad -join '; ') | Should Be ''
    }
    It '44、100 和别的重复数字、整百，各种缩放和标题栏颜色' {
        $bad = @(); $unread = @(); $i = 0
        foreach ($n in 44, 100, 11, 22, 33, 55, 66, 77, 88, 99, 111, 200, 300, 400, 444, 500, 1000) { foreach ($s in 1, 1.25, 1.5, 2) {
            $r = Read-Drawn $n $n $script:TestFonts[$i % $script:TestFonts.Count] $s $script:Themes[$i % $script:Themes.Count] @('ClearTypeGridFit', 'AntiAliasGridFit', 'SingleBitPerPixelGridFit')[$i % 3]
            if ($null -ne $r.Images -and $r.Images -ne $n) { $bad += "读错 $n 成 $($r.Images)" }
            if ($null -eq $r.Images) { $unread += "$n（$s）" }
            $i++
        } }
        ($bad -join '; ') | Should Be ''
        if ($unread.Count -gt 2) { ($unread -join '; ') | Should Be '最多两个读不出' }   # 68 titles in all
    }
    It '总图片数和总份数不一样时，不会拿错' {
        $r = Read-Drawn 43 86
        $r.Images | Should Be 43
        $r.Copies | Should Be 86
    }
    It '数字后面少了一截、被挡住一半、换成别的字：都不给数字' {
        foreach ($text in '蒙泰自动排版系统', '蒙泰自动排版系统 (总图片数: 总份数:)', '蒙泰自动排版系统 (总图片数:AA 总份数:AA)', '排版成功', '') {
            $bmp = New-TitlePicture $text
            try { $r = Read-TitleDigits $bmp } finally { $bmp.Dispose() }
            "$text $($r.Images)" | Should Be "$text "
        }
    }
    It '有一位数字被盖掉一块：宁可不读，也不读成别的数' {
        $bad = @()
        foreach ($n in 168, 44, 100, 250) { foreach ($cover in 0, 2, 4, 6, 8, 10, 12, 14, 16) {
            $bmp = New-TitlePicture "蒙泰自动排版系统 (总图片数:$n 总份数:$n)"
            $all = [MtDigits]::Numbers([MtDigits]::Ink((Get-BitmapBytes $bmp), $bmp.Width, $bmp.Height), $bmp.Width, $bmp.Height, 0.5)
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.FillRectangle([System.Drawing.Brushes]::White, $all[0][0] + $cover, 0, 4, 30); $g.Dispose()
            try { $r = Read-TitleDigits $bmp } finally { $bmp.Dispose() }
            if ($null -ne $r.Images -and $r.Images -ne $n) { $bad += "$n 盖住第 $cover 列，读成 $($r.Images)" }
        } }
        ($bad -join '; ') | Should Be ''
    }
    It '不同字体、大小，盖掉一条：少了笔画的数字不如旁边那个完整的清楚，就不算' {
        $fonts = @('Tahoma', 'Arial' | Where-Object { try { [void](New-Object System.Drawing.FontFamily $_); $true } catch { $false } }) + $script:TestFonts[0]
        $bad = @()
        foreach ($font in $fonts) { foreach ($s in 1, 1.25, 1.5) { foreach ($n in 8, 44, 88) { foreach ($wide in 2, 4) { foreach ($cover in 0, 5, 9) {
            $bmp = New-TitlePicture "蒙泰自动排版系统 (总图片数:$n 总份数:$n)" $font $s @('White', 'Black') 'AntiAliasGridFit'
            $all = [MtDigits]::Numbers([MtDigits]::Ink((Get-BitmapBytes $bmp), $bmp.Width, $bmp.Height), $bmp.Width, $bmp.Height, 0.5)
            if ($all.Count -eq 0) { $bmp.Dispose(); continue }
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.FillRectangle([System.Drawing.Brushes]::White, $all[0][0] + $cover, 0, $wide, $bmp.Height); $g.Dispose()
            try { $r = Read-TitleDigits $bmp } finally { $bmp.Dispose() }
            if ($null -ne $r.Images -and $r.Images -ne $n) { $bad += "$font $s：$n 盖住第 $cover 列起 $wide 列，读成 $($r.Images)" }
        } } } } }
        ($bad -join '; ') | Should Be ''
    }
    It '标题用的字体不在常见的里面：在这台电脑的字体里找到最像的' {
        $keep = $script:DigitFonts
        try {
            $script:DigitFonts = @('Tahoma'); $script:DigitFaces = @{}; $script:FontSearches = 0
            $bmp = New-TitlePicture '蒙泰自动排版系统 (总图片数:44 总份数:44)' $script:TestFonts[0] 1.5
            try {
                $first = Read-TitleDigits $bmp
                if ($null -eq $first.Images) { Add-DigitFonts $bmp | Should Be $true }
                (Read-TitleDigits $bmp).Images | Should Be 44
            } finally { $bmp.Dispose() }
        } finally { $script:DigitFonts = $keep; $script:DigitFaces = @{} }
    }
}

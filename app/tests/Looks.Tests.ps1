# 外观：四套都画得出来，字看得清，红和橙还认得出，选了记得住，没有会动的东西。要 Windows 窗口（WinForms）才能跑。
. (Join-Path $PSScriptRoot '..\src\Update.ps1')
. (Join-Path $PSScriptRoot '..\src\Looks.ps1')
. (Join-Path $PSScriptRoot '..\src\UiKit.ps1')
$boldFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.75, [System.Drawing.FontStyle]::Bold)

function Get-Lum($c) { $v = foreach ($x in $c.R, $c.G, $c.B) { $x = $x / 255.0; if ($x -le 0.04045) { $x / 12.92 } else { [Math]::Pow(($x + 0.055) / 1.055, 2.4) } }; return 0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2] }
function Get-Contrast($a, $b) { $x = Get-Lum $a; $y = Get-Lum $b; return ([Math]::Max($x, $y) + 0.05) / ([Math]::Min($x, $y) + 0.05) }
$looks = @([MtSkin]::All | Where-Object { $_.Id -ne 'classic' })

Describe '外观的颜色' {
    It '有原来的样子和四套新的' { ([MtSkin]::All | ForEach-Object { $_.Name }) -join ' ' | Should Be '原来的样子 航显屏 账本 机台面板 轨道' }
    It '不认识的名字当作原来的样子' { [MtSkin]::Find('以后才有的').Id | Should Be 'classic' }
    It '换掉的三套都变成航显屏' { (('cockpit', 'aurora', 'molten' | ForEach-Object { [MtSkin]::Find($_).Id }) -join ' ') | Should Be 'board board board' }
    foreach ($s in $looks) {
        It "$($s.Name)：每种字在每种底上都看得清" {
            $low = @(foreach ($bg in 'Card', 'Card2', 'RowAlt', 'GroupRow', 'Bg', 'Lo', 'Panel', 'Zebra', 'Selected') { foreach ($fg in 'Text', 'Secondary', 'Accent', 'Orange', 'Red', 'Green') { $r = Get-Contrast $s.$fg $s.$bg; if ($r -lt 4.5) { "$fg/$bg $([Math]::Round($r, 1))" } } })
            foreach ($bg in 'Bg', 'Card', 'Card2', 'Panel', 'Zebra') { if ((Get-Contrast $s.Box $s.$bg) -lt 3) { $low += "Box/$bg" } }
            foreach ($p in @('OnAccent', 'Accent'), @('OnSolid', 'Solid'), @('OnTick', 'Tick'), @('Text', 'Btn'), @('Text', 'BtnHover')) { if ((Get-Contrast $s.($p[0]) $s.($p[1])) -lt 4.5) { $low += $p -join '/' } }
            ($low -join ', ') | Should Be ''
        }
        It "$($s.Name)：红、橙、强调色分得开" {
            foreach ($p in @('Red', 'Orange'), @('Red', 'Accent'), @('Orange', 'Secondary')) { $a = $s.($p[0]); $b = $s.($p[1]); ([Math]::Abs($a.R - $b.R) + [Math]::Abs($a.G - $b.G) + [Math]::Abs($a.B - $b.B)) -gt 80 | Should Be $true }
        }
        It "$($s.Name)：换颜色时每种颜色都有自己的一个，不会并到一起" { @($s.Roles() | ForEach-Object { $_.ToArgb() } | Select-Object -Unique).Count | Should Be $s.Roles().Count }
    }
}

Describe '画出来的样子' {
    foreach ($s in $looks) {
        [MtLook]::Use($s.Id)
        It "$($s.Name)：顶上写得上名字、地方、版本和要排的张数，窄窗口、矮窗口、一张都没勾也不出错" {
            foreach ($k in 1, 1.5) { foreach ($w in 1024, 690) { foreach ($flat in $false, $true) { foreach ($n in 0, 19, 1240) {
                [MtLook]::Scale = $k; $c = New-Object MtStrip; $c.Font = $boldFont; $c.Small = $boldFont; $c.Text = '提前打印12.29'; $c.Place = 'C:\Downloads'; $c.Version = '2026'; $c.Tight = $flat; $c.TextRight = [int](($w - 420) * $k); $c.LineRight = $c.TextRight
                if ($n) { $c.Pieces = [MtPiece[]]@(foreach ($i in 1..3) { $p = New-Object MtPiece; $p.Label = "九组 $i"; $p.Group = '九组'; $p.Count = $n / 3; $p }) }; $c.Value = $n; $h = [int]($s.Head * $k); $W2 = [int]($w * $k)
                $c.Size = New-Object System.Drawing.Size $W2, $h; $b = New-Object System.Drawing.Bitmap $W2, $h; $c.DrawToBitmap($b, (New-Object System.Drawing.Rectangle 0, 0, $W2, $h))
                $seen = @{}; for ($x = [int](26 * $k); $x -lt 160 * $k; $x++) { for ($y = 2; $y -lt $h - 2; $y += 2) { $seen[$b.GetPixel($x, $y).ToArgb()] = 1 } }; $seen.Count -gt 3 | Should Be $true
                $c.Dispose(); $b.Dispose() } } } }
            [MtLook]::Scale = 1
        }
        It "$($s.Name)：菜单里的小图是它自己的底色和主按钮" {
            $b = $s.Sample(42, 27); "$($b.Width)x$($b.Height)" | Should Be '42x27'; $seen = @{}; for ($x = 1; $x -lt 41; $x++) { for ($y = 1; $y -lt 26; $y++) { $seen[$b.GetPixel($x, $y).ToArgb()] = 1 } }
            $seen.ContainsKey($s.Bg.ToArgb()) | Should Be $true; $seen.ContainsKey($s.Solid.ToArgb()) | Should Be $true; $b.Dispose()
        }
        It "$($s.Name)：旁边的大数字画得上，一张都没有、四位数也画得上" {
            foreach ($n in 0, 7, 1240) { $c = New-Object MtReadout; $c.Font = $boldFont; $c.Small = $boldFont; if ($n) { $p = New-Object MtPiece; $p.Group = '九组'; $p.Count = $n; $c.Pieces = [MtPiece[]]@($p) }; $c.Value = $n; $c.Size = New-Object System.Drawing.Size 228, 106; $b = New-Object System.Drawing.Bitmap 228, 106
                $c.DrawToBitmap($b, (New-Object System.Drawing.Rectangle 0, 0, 228, 106)); $m = 0; for ($x = 40; $x -lt 200; $x++) { for ($y = 10; $y -lt 100; $y += 2) { if ($b.GetPixel($x, $y).ToArgb() -ne $s.Panel.ToArgb()) { $m++ } } }; $m -gt 60 | Should Be $true; $c.Dispose(); $b.Dispose() }
        }
        It "$($s.Name)：按钮、开关、勾、进度条、数字画得出来，开和关不一样" {
            $f = New-Object System.Windows.Forms.Form; $f.ClientSize = New-Object System.Drawing.Size 400, 300; $f.Font = $boldFont; $made = @()
            foreach ($on in $true, $false) {
                $c = New-Object MtSwitch; $c.Text = '开关'; $c.Width = 200; $c.Checked = $on; $f.Controls.Add($c); $b = New-Object System.Drawing.Bitmap 200, 26; $c.DrawToBitmap($b, (New-Object System.Drawing.Rectangle 0, 0, 200, 26)); $made += $b
                $k = New-Object MtButton; $k.Text = '开始排版'; $k.Primary = $on; $k.Size = New-Object System.Drawing.Size 160, 40; $f.Controls.Add($k); $b = New-Object System.Drawing.Bitmap 160, 40; $k.DrawToBitmap($b, (New-Object System.Drawing.Rectangle 0, 0, 160, 40)); $made += $b
                $p = New-Object MtProgress; $p.Size = New-Object System.Drawing.Size 300, 14; $p.Value = $(if ($on) { 0.6 } else { 0 }); $f.Controls.Add($p); $b = New-Object System.Drawing.Bitmap 300, 14; $p.DrawToBitmap($b, (New-Object System.Drawing.Rectangle 0, 0, 300, 14)); $made += $b
            }
            foreach ($i in 0..2) { $a = $made[$i]; $z = $made[$i + 3]; $n = 0; for ($x = 1; $x -lt 40; $x++) { for ($y = 3; $y -lt $a.Height - 3; $y++) { if ($a.GetPixel($x, $y).ToArgb() -ne $z.GetPixel($x, $y).ToArgb()) { $n++ } } }; $n -gt 60 | Should Be $true }
            foreach ($v in 0, 0.001, 1) { $p.Value = $v; $p.DrawToBitmap($made[2], (New-Object System.Drawing.Rectangle 0, 0, 300, 14)) }
            $f.Dispose()
        }
    }
    It '原来的样子：和以前的颜色一个不差' {
        [MtLook]::Use('classic'); [MtLook]::On | Should Be $false
        '{0:X} {1:X} {2:X} {3:X} {4:X} {5:X}' -f [MtUi]::Bg.ToArgb(), [MtUi]::Card.ToArgb(), [MtUi]::Text.ToArgb(), [MtUi]::Blue.ToArgb(), [MtUi]::Selected.ToArgb(), [MtUi]::Orange.ToArgb() | Should Be 'FFECECF0 FFFFFFFF FF1D1D1F FF007AFF FFDCE9FF FFC97800'
    }
}

Describe '组的颜色' {
    $names = '一组', '二组', '三组', '四组', '五组', '六组', '七组', '八组', '九组', '十组', '大组', '小组', '红组', '白组', '黑组', '蓝组', '绿组', '黄组'
    It '十八个常见的组，颜色都不一样' { @($names | ForEach-Object { [MtLook]::GroupColor($_).ToArgb() } | Select-Object -Unique).Count | Should Be 18 }
    It '同一个组永远同一个颜色，红组多件也是红组的颜色' { [MtLook]::GroupColor('红组多件').ToArgb() | Should Be ([MtLook]::GroupColor('红组').ToArgb()); [MtLook]::GroupColor('加急').ToArgb() | Should Be ([MtLook]::GroupColor(' 加急').ToArgb()) }
    It '和统计网页是同一张表' { '{0:X6} {1:X6} {2:X6}' -f ([MtLook]::GroupColor('九组').ToArgb() -band 0xFFFFFF), ([MtLook]::GroupColor('红组').ToArgb() -band 0xFFFFFF), ([MtLook]::GroupColor('加急').ToArgb() -band 0xFFFFFF) | Should Be '98A4F0 EC7063 C3B6F2' }
    It '黑字写在每个组的颜色上都看得清' { foreach ($n in $names + '甲', '乙', '丙', '加急', '') { (Get-Contrast ([System.Drawing.Color]::FromArgb(26, 26, 26)) ([MtLook]::GroupColor($n))) -ge 5.5 | Should Be $true } }
}

Describe '记住选了哪套' {
    $script:DataDir = Join-Path $TestDrive 'data'
    It '第一次用：原来的样子' { Read-Look; $script:LookChoice | Should Be 'classic' }
    It '存了再读还是那套' { $script:LookChoice = 'tracks'; Save-Look; $script:LookChoice = 'classic'; Read-Look; $script:LookChoice | Should Be 'tracks' }
    It '更新以前存的：换掉的三套读成航显屏，旧的「动态」不碍事' {
        foreach ($o in 'cockpit', 'aurora', 'molten') { $script:LookChoice = 'classic'; Write-DataFile 'look.json' "{`"look`":`"$o`",`"motion`":false}"; Read-Look; $script:LookChoice | Should Be 'board' }
    }
    It '文件坏了、写着不认识的：原来的样子，不报错' {
        $script:LookChoice = 'classic'; Write-DataFile 'look.json' '{坏的'; Read-Look; $script:LookChoice | Should Be 'classic'
        Write-DataFile 'look.json' '{"look":"以后才有的","motion":true}'; Read-Look; $script:LookChoice | Should Be 'classic'
    }
}

Describe '不影响排版' {
    It '运行中那个小窗里没有像蒙泰「加号」「红叉」的色块' {
        . (Join-Path $PSScriptRoot '..\src\Locate.ps1')
        foreach ($s in $looks) {
            [MtLook]::Use($s.Id); $bmp = New-Object System.Drawing.Bitmap 440, 104; $g = [System.Drawing.Graphics]::FromImage($bmp); $g.Clear($s.Card)
            $p = New-Object MtProgress; $p.Size = New-Object System.Drawing.Size 408, 14; $p.Value = 0.5; $p.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle 16, 42, 408, 14)); $g.Dispose()
            Find-LayoutToolbar $bmp | Should Be $null
        }
        [MtLook]::Use('classic')
    }
    It '外观里没有计时器，也没有渐变' {
        $code = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\src\Looks.ps1'))
        $code -match 'Timer|LinearGradientBrush|PathGradientBrush|Motion' | Should Be $false
    }
}

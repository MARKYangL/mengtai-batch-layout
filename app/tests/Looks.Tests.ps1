# 外观：三套都画得出来，字看得清，红和橙还认得出，选了记得住，没有会动的东西。要 Windows 窗口（WinForms）才能跑。
. (Join-Path $PSScriptRoot '..\src\Update.ps1')
. (Join-Path $PSScriptRoot '..\src\Looks.ps1')
. (Join-Path $PSScriptRoot '..\src\UiKit.ps1')
$boldFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.75, [System.Drawing.FontStyle]::Bold)

function Get-Lum($c) { $v = foreach ($x in $c.R, $c.G, $c.B) { $x = $x / 255.0; if ($x -le 0.04045) { $x / 12.92 } else { [Math]::Pow(($x + 0.055) / 1.055, 2.4) } }; return 0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2] }
function Get-Contrast($a, $b) { $x = Get-Lum $a; $y = Get-Lum $b; return ([Math]::Max($x, $y) + 0.05) / ([Math]::Min($x, $y) + 0.05) }
$looks = @([MtSkin]::All | Where-Object { $_.Id -ne 'classic' })

Describe '外观的颜色' {
    It '有原来的样子和三套新的' { ([MtSkin]::All | ForEach-Object { $_.Name }) -join ' ' | Should Be '原来的样子 浅色 深色 工单' }
    It '不认识的名字当作原来的样子' { [MtSkin]::Find('以后才有的').Id | Should Be 'classic' }
    It '换掉的三套都变成深色' { (('cockpit', 'aurora', 'molten' | ForEach-Object { [MtSkin]::Find($_).Id }) -join ' ') | Should Be 'dark dark dark' }
    foreach ($s in $looks) {
        It "$($s.Name)：每种字在每种底上都看得清" {
            $low = foreach ($bg in 'Card', 'Card2', 'RowAlt', 'GroupRow', 'Bg', 'Lo') { foreach ($fg in 'Text', 'Secondary', 'Accent', 'Orange', 'Red', 'Green') { $r = Get-Contrast $s.$fg $s.$bg; if ($r -lt 4.5) { "$fg/$bg $([Math]::Round($r, 1))" } } }
            foreach ($fg in 'Text', 'Secondary', 'Orange', 'Red') { $r = Get-Contrast $s.$fg $s.Selected; if ($r -lt 4.5) { $low += "$fg/Selected $([Math]::Round($r, 1))" } }
            foreach ($bg in 'Bg', 'Card', 'Card2') { if ((Get-Contrast $s.Box $s.$bg) -lt 3) { $low += "Box/$bg" } }
            if ((Get-Contrast $s.OnAccent $s.Accent) -lt 4.5) { $low += 'OnAccent/Accent' }; if ((Get-Contrast $s.Text $s.Btn) -lt 4.5 -or (Get-Contrast $s.Text $s.On) -lt 4.5) { $low += 'Btn' }
            ($low -join ', ') | Should Be ''
        }
        It "$($s.Name)：红、橙、强调色分得开" {
            foreach ($p in @('Red', 'Orange'), @('Red', 'Accent'), @('Orange', 'Text')) { $a = $s.($p[0]); $b = $s.($p[1]); ([Math]::Abs($a.R - $b.R) + [Math]::Abs($a.G - $b.G) + [Math]::Abs($a.B - $b.B)) -gt 80 | Should Be $true }
        }
        It "$($s.Name)：换颜色时每种颜色都有自己的一个，不会并到一起" { @($s.Roles() | ForEach-Object { $_.ToArgb() } | Select-Object -Unique).Count | Should Be $s.Roles().Count }
    }
}

Describe '画出来的样子' {
    foreach ($s in $looks) {
        [MtLook]::Use($s.Id)
        It "$($s.Name)：顶上那条是一整片底色，名字、地方、版本都写得上" {
            $c = New-Object MtStrip; $c.Font = $boldFont; $c.Small = $boldFont; $c.Text = '提前打印12.29'; $c.Place = 'C:\Downloads'; $c.Version = '2026'; $k = [Math]::Max(1, $boldFont.Height / 16.0); $c.TextRight = [int](560 * $k); $w = [int](1024 * $k); $h = [int](92 * $k); $c.Size = New-Object System.Drawing.Size $w, $h
            $b = New-Object System.Drawing.Bitmap $w, $h; $c.DrawToBitmap($b, (New-Object System.Drawing.Rectangle 0, 0, $w, $h))
            foreach ($p in @(2, 2), @(600, 40), @(1020, 88), @(800, 6)) { $b.GetPixel([int]($p[0] * $k), [int]($p[1] * $k)).ToArgb() | Should Be $s.Bg.ToArgb() }
            foreach ($r in @(26, 14, 200, 50), @(26, 52, 200, 70), @(850, 57, 998, 75)) { $n = 0; for ($x = [int]($r[0] * $k); $x -lt $r[2] * $k; $x++) { for ($y = [int]($r[1] * $k); $y -lt $r[3] * $k; $y++) { if ($b.GetPixel($x, $y).ToArgb() -ne $s.Bg.ToArgb()) { $n++ } } }; "$($r[0]) $($r[1]): $n" | Should Match ': [2-9]\d{1,}$|: \d{3,}$' }
            $c.Dispose(); $b.Dispose()
        }
        It "$($s.Name)：菜单里的小图是它自己的底色和按钮" {
            $b = $s.Sample(28, 18); "$($b.Width)x$($b.Height)" | Should Be '28x18'; $b.GetPixel(6, 10).ToArgb() | Should Be $s.Bg.ToArgb()
            $b.GetPixel(20, 11).ToArgb() | Should Be $(if ($s.Dark) { $s.Text } else { $s.Accent }).ToArgb(); $b.Dispose()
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

Describe '记住选了哪套' {
    $script:DataDir = Join-Path $TestDrive 'data'
    It '第一次用：原来的样子' { Read-Look; $script:LookChoice | Should Be 'classic' }
    It '存了再读还是那套' { $script:LookChoice = 'ticket'; Save-Look; $script:LookChoice = 'classic'; Read-Look; $script:LookChoice | Should Be 'ticket' }
    It '更新以前存的：换掉的三套读成深色，旧的「动态」不碍事' {
        foreach ($o in 'cockpit', 'aurora', 'molten') { $script:LookChoice = 'classic'; Write-DataFile 'look.json' "{`"look`":`"$o`",`"motion`":false}"; Read-Look; $script:LookChoice | Should Be 'dark' }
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
            [MtLook]::Use($s.Id); $bmp = New-Object System.Drawing.Bitmap 440, 104; $g = [System.Drawing.Graphics]::FromImage($bmp); $g.Clear($s.Bg)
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

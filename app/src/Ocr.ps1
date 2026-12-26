# Text recognition with the OCR built into Windows 10 (Windows.Media.Ocr). Dot-source this file.

Add-Type -AssemblyName System.Drawing, System.Runtime.WindowsRuntime
$null = [Windows.Foundation.IAsyncOperation`1, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Globalization.Language, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Graphics.Imaging.SoftwareBitmap, Windows.Foundation, ContentType = WindowsRuntime]

$script:AsTaskOp = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
    $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
} | Select-Object -First 1

function Wait-WinRtOperation($operation, [Type]$resultType) {
    $task = $script:AsTaskOp.MakeGenericMethod($resultType).Invoke($null, @($operation))
    if (-not $task.Wait(10000)) { throw '文字识别超过 10 秒没有结果。' }
    return $task.Result
}

function Test-OcrLanguage {
    return @([Windows.Media.Ocr.OcrEngine]::AvailableRecognizerLanguages | ForEach-Object { $_.LanguageTag })
}

$script:OcrEngine = $null
function Get-OcrEngine {
    if ($script:OcrEngine) { return $script:OcrEngine }
    $tags = Test-OcrLanguage
    $zh = $tags | Where-Object { $_ -like 'zh-Hans*' -or $_ -eq 'zh-CN' } | Select-Object -First 1
    if ($zh) {
        $script:OcrEngine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage((New-Object Windows.Globalization.Language $zh))
    }
    if (-not $script:OcrEngine) { $script:OcrEngine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages() }
    if (-not $script:OcrEngine) { throw '这台电脑的 Windows 没有可用的文字识别语言。' }
    return $script:OcrEngine
}

# $zoom: enlargement before reading. $contrast: grey picture with stronger contrast (another look at hard text).
function Read-ImageText([System.Drawing.Bitmap]$bmp, [double]$zoom = 2, [switch]$contrast) {
    $engine = Get-OcrEngine
    $k = [Math]::Min($zoom, 2400.0 / $bmp.Width)   # Windows refuses pictures wider than about 2600
    $big = New-Object System.Drawing.Bitmap ([int]($bmp.Width * $k)), ([int]($bmp.Height * $k))
    $g = [System.Drawing.Graphics]::FromImage($big)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    if ($contrast) {
        $rows = [single[][]]@(
            [single[]](0.598, 0.598, 0.598, 0, 0), [single[]](1.174, 1.174, 1.174, 0, 0), [single[]](0.228, 0.228, 0.228, 0, 0),
            [single[]](0, 0, 0, 1, 0), [single[]](-0.6, -0.6, -0.6, 0, 1))
        $m = New-Object System.Drawing.Imaging.ColorMatrix (, $rows)
        $attr = New-Object System.Drawing.Imaging.ImageAttributes
        $attr.SetColorMatrix($m)
        $g.DrawImage($bmp, (New-Object System.Drawing.Rectangle 0, 0, $big.Width, $big.Height), 0, 0, $bmp.Width, $bmp.Height, [System.Drawing.GraphicsUnit]::Pixel, $attr)
        $attr.Dispose()
    } else { $g.DrawImage($bmp, 0, 0, $big.Width, $big.Height) }
    $g.Dispose()
    $ms = New-Object System.IO.MemoryStream
    $big.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $big.Dispose()
    [void]$ms.Seek(0, 'Begin')
    $stream = [System.IO.WindowsRuntimeStreamExtensions]::AsRandomAccessStream($ms)
    $decoder = Wait-WinRtOperation ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
    $soft = Wait-WinRtOperation ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
    $result = Wait-WinRtOperation ($engine.RecognizeAsync($soft)) ([Windows.Media.Ocr.OcrResult])
    $ms.Dispose()
    return (($result.Lines | ForEach-Object { $_.Text }) -join ' ')
}

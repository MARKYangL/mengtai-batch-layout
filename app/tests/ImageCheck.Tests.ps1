Add-Type -AssemblyName System.Drawing
. (Join-Path $PSScriptRoot '..\src\ImageCheck.ps1')

function New-TestBitmap([bool]$withText) {
    $bmp = New-Object System.Drawing.Bitmap 140, 18
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::FromArgb(204, 232, 255))   # selected-row light blue
    if ($withText) {
        $font = New-Object System.Drawing.Font('Microsoft YaHei', 9)
        $g.DrawString('C:\Users\Administrator', $font, [System.Drawing.Brushes]::Black, 0, 0)
        $font.Dispose()
    }
    $g.Dispose()
    return $bmp
}

Describe 'Test-ImageHasText' {
    It 'blank light area has no text' {
        $b = New-TestBitmap $false
        Test-ImageHasText $b | Should Be $false
        $b.Dispose()
    }
    It 'white area has no text' {
        $b = New-Object System.Drawing.Bitmap 140, 18
        $g = [System.Drawing.Graphics]::FromImage($b); $g.Clear([System.Drawing.Color]::White); $g.Dispose()
        Test-ImageHasText $b | Should Be $false
        $b.Dispose()
    }
    It 'black text is found' {
        $b = New-TestBitmap $true
        Test-ImageHasText $b | Should Be $true
        $b.Dispose()
    }
}

Describe 'Test-ColorSelected' {
    It 'selected row blue (measured on PC)' { Test-ColorSelected ([System.Drawing.Color]::FromArgb(205, 232, 255)) | Should Be $true }
    It 'empty list grey' { Test-ColorSelected ([System.Drawing.Color]::FromArgb(248, 248, 248)) | Should Be $false }
    It 'unselected white row' { Test-ColorSelected ([System.Drawing.Color]::White) | Should Be $false }
}

Describe 'Compare-Bitmap' {
    It 'identical pictures differ by 0 pixels' {
        $a = New-TestBitmap $true; $b = New-TestBitmap $true
        Compare-Bitmap $a $b | Should Be 0
        $a.Dispose(); $b.Dispose()
    }
    It 'a changed block is counted' {
        $a = New-TestBitmap $false; $b = New-TestBitmap $false
        $g = [System.Drawing.Graphics]::FromImage($b); $g.FillRectangle([System.Drawing.Brushes]::Black, 0, 0, 10, 10); $g.Dispose()
        Compare-Bitmap $a $b | Should Be 100
        $a.Dispose(); $b.Dispose()
    }
    It 'tiny colour noise is ignored' {
        $a = New-TestBitmap $false; $b = New-TestBitmap $false
        $b.SetPixel(0, 0, [System.Drawing.Color]::FromArgb(210, 235, 255))
        Compare-Bitmap $a $b | Should Be 0
        $a.Dispose(); $b.Dispose()
    }
}

# Pixel checks on screenshots. Pure logic. Dot-source this file.
Add-Type -AssemblyName System.Drawing
if (-not ('MtImage' -as [type])) {
Add-Type -TypeDefinition @"
public static class MtImage {
    // Counts pixels (4 bytes each, BGRA) where any of B, G, R differs by more than tol.
    public static int CountDiff(byte[] a, byte[] b, int tol) {
        int n = 0;
        for (int i = 0; i + 3 < a.Length; i += 4) {
            if (System.Math.Abs(a[i] - b[i]) > tol || System.Math.Abs(a[i + 1] - b[i + 1]) > tol || System.Math.Abs(a[i + 2] - b[i + 2]) > tol) n++;
        }
        return n;
    }
}
"@
}

# True when the picture holds dark text. Measured on the work PC: empty list row = 0 dark pixels, filled row = 320.
function Test-ImageHasText([System.Drawing.Bitmap]$bmp, [int]$minDark = 20) {
    $dark = 0
    for ($y = 0; $y -lt $bmp.Height; $y++) {
        for ($x = 0; $x -lt $bmp.Width; $x++) {
            $c = $bmp.GetPixel($x, $y)
            if (($c.R * 299 + $c.G * 587 + $c.B * 114) / 1000 -lt 128) {
                $dark++
                if ($dark -ge $minDark) { return $true }
            }
        }
    }
    return $false
}

# Selected list rows are light blue (205,232,255 measured on the work PC); unselected rows are white/grey.
function Test-ColorSelected([System.Drawing.Color]$c) {
    return ($c.R -lt 225 -and $c.G -gt 215 -and $c.B -gt 245)
}

# Number of pixels that differ by more than $tolerance in any colour channel. Sizes must match.
function Compare-Bitmap([System.Drawing.Bitmap]$a, [System.Drawing.Bitmap]$b, [int]$tolerance = 24) {
    if ($a.Width -ne $b.Width -or $a.Height -ne $b.Height) { return [int]::MaxValue }
    $rect = New-Object System.Drawing.Rectangle 0, 0, $a.Width, $a.Height
    $fmt = [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
    $da = $a.LockBits($rect, 'ReadOnly', $fmt); $db = $b.LockBits($rect, 'ReadOnly', $fmt)
    try {
        $n = $da.Stride * $a.Height
        $ba = New-Object byte[] $n; $bb = New-Object byte[] $n
        [System.Runtime.InteropServices.Marshal]::Copy($da.Scan0, $ba, 0, $n)
        [System.Runtime.InteropServices.Marshal]::Copy($db.Scan0, $bb, 0, $n)
    } finally { $a.UnlockBits($da); $b.UnlockBits($db) }
    return [MtImage]::CountDiff($ba, $bb, $tolerance)
}

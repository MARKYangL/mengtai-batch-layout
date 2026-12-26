# Finds buttons and list rows in a picture of the auto-layout window, so positions do not depend on the
# display scaling of the PC. Pure logic on pictures. Dot-source this file.
Add-Type -AssemblyName System.Drawing
if (-not ('MtLocate' -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
// Pictures are byte arrays, 4 bytes per pixel in the order B, G, R, A, without padding.
public static class MtLocate {
    static bool IsKind(byte[] p, int i, int kind) {
        int b = p[i], g = p[i + 1], r = p[i + 2];
        if (kind == 1) return g - r >= 40 && g - b >= 60;   // the green plus
        return r - g >= 100 && r - b >= 100;                // the red X
    }
    // Largest connected patch of green (kind 1) or red (kind 2): left, top, width, height, pixels. Null when there is none.
    public static int[] LargestPatch(byte[] p, int w, int h, int kind) {
        var seen = new bool[w * h];
        var stack = new Stack<int>();
        int[] best = null;
        for (int start = 0; start < w * h; start++) {
            if (seen[start] || !IsKind(p, start * 4, kind)) continue;
            int l = w, t = h, r = 0, b = 0, n = 0;
            seen[start] = true; stack.Push(start);
            while (stack.Count > 0) {
                int at = stack.Pop(); int x = at % w, y = at / w;
                n++;
                if (x < l) l = x; if (x > r) r = x; if (y < t) t = y; if (y > b) b = y;
                for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) {
                    int nx = x + dx, ny = y + dy;
                    if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
                    int q = ny * w + nx;
                    if (seen[q] || !IsKind(p, q * 4, kind)) continue;
                    seen[q] = true; stack.Push(q);
                }
            }
            if (best == null || n > best[4]) best = new int[] { l, t, r - l + 1, b - t + 1, n };
        }
        return best;
    }
    // Share (0..1) of white or light grey pixels in a square around a point.
    public static double WhiteShare(byte[] p, int w, int h, int cx, int cy, int half) {
        int n = 0, all = 0;
        for (int y = Math.Max(0, cy - half); y <= Math.Min(h - 1, cy + half); y++)
            for (int x = Math.Max(0, cx - half); x <= Math.Min(w - 1, cx + half); x++) {
                int i = (y * w + x) * 4;
                int lo = Math.Min(p[i], Math.Min(p[i + 1], p[i + 2])), hi = Math.Max(p[i], Math.Max(p[i + 1], p[i + 2]));
                all++;
                if (lo >= 190 && hi - lo <= 40) n++;
            }
        return all == 0 ? 0 : (double)n / all;
    }
    // Lines of dark text: top and bottom of each, one after the other. Parts with at most maxGap empty rows between
    // them are one line. Lines lower than minHeight or with fewer dark pixels than minDark are skipped.
    public static int[] TextLines(byte[] p, int w, int h, int minHeight, int minDark, int maxGap) {
        var found = new List<int>();
        int top = -1, last = -1, dark = 0;
        for (int y = 0; y <= h; y++) {
            int n = 0;
            if (y < h) for (int x = 0; x < w; x++) {
                int i = (y * w + x) * 4;
                if ((p[i + 2] * 299 + p[i + 1] * 587 + p[i] * 114) / 1000 < 128) n++;
            }
            if (top >= 0 && (y == h || (n > 0 && y - last - 1 > maxGap))) {
                if (last - top + 1 >= minHeight && dark >= minDark) { found.Add(top); found.Add(last); }
                top = -1;
            }
            if (n > 0) { if (top < 0) { top = y; dark = 0; } dark += n; last = y; }
        }
        return found.ToArray();
    }
}
"@
}

$script:BasePitch = 41.5   # distance between two toolbar buttons at 100% scaling

function Get-BitmapBytes([System.Drawing.Bitmap]$bmp) {
    $rect = New-Object System.Drawing.Rectangle 0, 0, $bmp.Width, $bmp.Height
    $d = $bmp.LockBits($rect, 'ReadOnly', [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        $bytes = New-Object byte[] ($d.Stride * $bmp.Height)   # 4 bytes per pixel, so rows have no padding
        [System.Runtime.InteropServices.Marshal]::Copy($d.Scan0, $bytes, 0, $bytes.Length)
    } finally { $bmp.UnlockBits($d) }
    return , $bytes
}

# Looks for the green plus and the red X next to it. The other buttons follow at the same distance.
# $bmp is the top-left part of the window. Returns the middle of each button, or $null when the two are not there.
function Find-LayoutToolbar([System.Drawing.Bitmap]$bmp) {
    $bytes = Get-BitmapBytes $bmp
    $plus = [MtLocate]::LargestPatch($bytes, $bmp.Width, $bmp.Height, 1)
    $del = [MtLocate]::LargestPatch($bytes, $bmp.Width, $bmp.Height, 2)
    if ($null -eq $plus -or $null -eq $del) { return $null }
    $size = [double][Math]::Max($plus[2], $plus[3])
    foreach ($p in @($plus, $del)) {
        if ($p[2] -lt 14 -or $p[3] -lt 14) { return $null }
        if ([Math]::Abs($p[2] - $p[3]) -gt 0.3 * $size) { return $null }                       # both are about square
        if ([Math]::Abs([Math]::Max($p[2], $p[3]) - $size) -gt 0.35 * $size) { return $null }  # and about the same size
    }
    $px = $plus[0] + $plus[2] / 2.0; $py = $plus[1] + $plus[3] / 2.0
    $dx = $del[0] + $del[2] / 2.0; $dy = $del[1] + $del[3] / 2.0
    $pitch = $dx - $px
    if ([Math]::Abs($py - $dy) -gt 0.25 * $size) { return $null }
    if ($pitch -lt 0.9 * $size -or $pitch -gt 2 * $size) { return $null }
    $y = [int][Math]::Round(($py + $dy) / 2)
    $sendX = [int][Math]::Round($px + 2 * $pitch)
    $white = [MtLocate]::WhiteShare($bytes, $bmp.Width, $bmp.Height, $sendX, $y, [int](0.42 * $pitch))
    return @{
        Plus = @([int][Math]::Round($px), $y); Delete = @([int][Math]::Round($dx), $y); Send = @($sendX, $y)
        Pitch = $pitch
        SendSeen = ($white -ge 0.08 -and $white -le 0.7)   # a white plane on blue, not an empty or white spot
    }
}

# Distance between buttons -> display scaling. Windows scales in steps of 25%; a near miss is rounded to the step.
function ConvertTo-LayoutScale([double]$pitch) {
    $s = $pitch / $script:BasePitch
    $step = [Math]::Round($s * 4) / 4
    if ([Math]::Abs($s - $step) -le 0.05 * $step) { return $step }
    return $s
}

# Middle of each line of text in a picture; $top is added to every position.
function Find-TextLines([System.Drawing.Bitmap]$bmp, [double]$scale, [int]$top = 0) {
    $t = [MtLocate]::TextLines((Get-BitmapBytes $bmp), $bmp.Width, $bmp.Height, [int][Math]::Ceiling(5 * $scale), 20, [int](3 * $scale))
    $lines = @()
    for ($i = 0; $i + 1 -lt $t.Length; $i += 2) { $lines += [int][Math]::Round(($t[$i] + $t[$i + 1]) / 2.0) + $top }
    return , $lines
}

# True when most of the picture has the blue of a selected list row.
function Test-RowSelected([System.Drawing.Bitmap]$bmp) {
    $n = 0; $all = 0
    for ($y = 0; $y -lt $bmp.Height; $y += 2) {
        for ($x = 0; $x -lt $bmp.Width; $x += 2) { $all++; if (Test-ColorSelected $bmp.GetPixel($x, $y)) { $n++ } }
    }
    return ($all -gt 0 -and $n -ge 0.5 * $all)
}

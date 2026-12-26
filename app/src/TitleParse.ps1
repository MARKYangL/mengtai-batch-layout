# Parses the recognized title text of the auto-layout window. Pure logic. Dot-source this file.

# Letters and signs that text recognition returns for digits, e.g. "IOO" for 100. Position in the list = the digit.
$script:DigitLookAlikes = @(
    ('Oo' + [char]0x3007 + [char]0x25CB), ('Il|i!' + [char]0x4E28), 'Zz', '', '', 'Ss', '', '', 'B', '')

# "100" -> 100 (Exact), "IOO" -> 100 (not Exact). Number is $null when anything else is in the text.
function ConvertFrom-DigitText([string]$text) {
    $digits = ''; $exact = $true
    foreach ($ch in $text.ToCharArray()) {
        if ($ch -ge '0' -and $ch -le '9') { $digits += $ch; continue }
        $found = $null
        for ($d = 0; $d -lt 10; $d++) { if ($script:DigitLookAlikes[$d].IndexOf($ch) -ge 0) { $found = $d } }
        if ($null -eq $found) { return @{ Number = $null; Exact = $false } }
        $digits += $found; $exact = $false
    }
    if ($digits.Length -eq 0 -or $digits.Length -gt 5) { return @{ Number = $null; Exact = $false } }
    return @{ Number = [int]$digits; Exact = $exact }
}

# A number only counts when the whole text up to the next part of the title is readable, so "1?0" never becomes 1.
function ConvertFrom-TitleText([string]$text) {
    $t = ($text -replace '\s', '') -replace '：', ':'
    $images = @{ Number = $null; Exact = $false }; $copies = @{ Number = $null; Exact = $false }
    if ($t -match '片[数數]:?([^:总總份)）]+)[总總份]') { $images = ConvertFrom-DigitText $Matches[1] }
    if ($t -match '份[数數]:?([^:总總份)）]+)([)）]|$)') { $copies = ConvertFrom-DigitText $Matches[1] }
    return @{ Images = $images.Number; Copies = $copies.Number; Exact = $images.Exact; Success = ($t -match '成功|[戍咸]功|成[动劝]') }
}

# Decides from several readings of the same title whether the list holds $expected pictures.
# match: read as expected; differs: clearly another number; unclear: cannot tell. Unclear is never a match.
function Resolve-CountReadings($readings, [int]$expected) {
    $votes = @{}; $exact = @{}
    foreach ($r in $readings) {
        if ($null -eq $r.Images) { continue }
        $votes[$r.Images] = 1 + [int]$votes[$r.Images]
        if ($r.Exact) { $exact[$r.Images] = 1 + [int]$exact[$r.Images] }
    }
    $yes = [int]$votes[$expected]
    $no = 0; $best = $null
    foreach ($n in $votes.Keys) {
        if ($n -eq $expected) { continue }
        $no += $votes[$n]
        if ($null -eq $best -or $votes[$n] -gt $votes[$best]) { $best = $n }
    }
    if ($yes -gt 0 -and $no -eq 0 -and ($exact[$expected] -or $yes -ge 2)) { return @{ State = 'match'; Images = $expected } }
    if ($yes -eq 0 -and $null -ne $best -and $votes[$best] -ge 2 -and $votes[$best] -eq $no) { return @{ State = 'differs'; Images = $best } }
    return @{ State = 'unclear'; Images = $null }
}

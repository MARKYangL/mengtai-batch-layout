# Parses the recognized title text of the auto-layout window. Pure logic. Dot-source this file.

function ConvertFrom-TitleText([string]$text) {
    $t = ($text -replace '\s', '') -replace '：', ':'
    $images = $null; $copies = $null
    if ($t -match '图片数:(\d+)') { $images = [int]$Matches[1] }
    if ($t -match '份数:(\d+)') { $copies = [int]$Matches[1] }
    return @{ Images = $images; Copies = $copies; Success = ($t -like '*成功*') }
}

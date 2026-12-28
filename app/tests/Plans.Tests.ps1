# 查漏单：计划清单、文件夹、.tpf 三样对得上对不上。用编的名字，按真 .tpf 的格式造文件。
. (Join-Path $PSScriptRoot '..\src\Scan.ps1')
. (Join-Path $PSScriptRoot '..\src\Laid.ps1')
. (Join-Path $PSScriptRoot '..\src\Plans.ps1')

$gbk = [System.Text.Encoding]::GetEncoding(936)
$day = (Get-Date).Date.AddDays(1)                 # the plans are for tomorrow, printed today
$md = "$($day.Month).$($day.Day)"; $before = $day.AddDays(-1); $mdBefore = "$($before.Month).$($before.Day)"
$now = Get-Date; $early = $now.AddHours(-5); $saved = $now.AddHours(-3); $late = $now.AddHours(-1)

function Write-DataFile([string]$name, [string]$text) { [void][IO.Directory]::CreateDirectory($script:DataDir); [IO.File]::WriteAllText((Join-Path $script:DataDir $name), $text) }
function Get-SentLog { return $script:Sent }
function Get-PlanPlaces { return @{ Near = [string[]]@($script:World); Drives = [string[]]@() } }
function Pic([int]$n) { return '1_L_D26122600{0:00000000}_AB01_正面_店.psd' -f $n }
function New-World {
    $script:World = Join-Path $TestDrive ([guid]::NewGuid().ToString('N').Substring(0, 8)); $script:Sent = @{}
    $script:DataDir = Join-Path $script:World 'data'; $env:LOCALAPPDATA = Join-Path $script:World 'local'; $script:Tpf = Join-Path $script:World '当天打印文件'
    foreach ($d in $script:DataDir, $script:Tpf, (Get-PlanFolder)) { [void][IO.Directory]::CreateDirectory($d) }
}
# An order folder with pictures. Returns its path.
function Add-Order([string]$rel, [string[]]$pics, [DateTime]$time = $early) {
    $d = Join-Path $script:World $rel; [void][IO.Directory]::CreateDirectory($d)
    foreach ($p in $pics) { $f = Join-Path $d $p; [IO.File]::WriteAllText($f, 'x'); [IO.File]::SetLastWriteTime($f, $time) }
    return $d
}
function Save-Tpf([string]$rel, [string[]]$paths, [DateTime]$time = $saved) {
    $ms = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter $ms
    $w.Write([byte[]][char[]]'TPF3'); $w.Write((New-Object byte[] 740))
    foreach ($p in $paths) { $b = $gbk.GetBytes($p); $w.Write((New-Object byte[] 72)); $w.Write([int]16384); $w.Write([int]65545); $w.Write([int]$b.Length); $w.Write($b); $w.Write((New-Object byte[] 20)) }
    $w.Flush(); $f = Join-Path $script:Tpf $rel; [void][IO.Directory]::CreateDirectory((Split-Path -Parent $f)); [IO.File]::WriteAllBytes($f, $ms.ToArray()); [IO.File]::SetLastWriteTime($f, $time)
}
function To-Ms([DateTime]$t) { return [long]($t.ToUniversalTime() - (New-Object DateTime 1970, 1, 1, 0, 0, 0, ([DateTimeKind]::Utc))).TotalMilliseconds }
# One plan of the list, as the plugin writes it.
function P([string]$id, [string]$name, [int]$qty = 10, $more = @{}) {
    $p = [ordered]@{ id = $id; title = "【某某仓库 $($day.ToString('yyyyMMdd'))$id】$name"; names = @(); group = $(if ($name -match '([一二三四五六七八九十]+组|[红白]组)') { $Matches[1] } elseif ($name -match '-丙-') { '丙组' } else { '其他计划（未标组名）' }); qty = $qty; print = 'continue'; download = 'continue'; first = (To-Ms $early); seen = $null }
    foreach ($k in $more.Keys) { $p[$k] = $more[$k] }
    return $p
}
function Save-List($plans, [DateTime]$at = $now, $more = @{}, [DateTime]$for = $day, [string]$tag = 'aaaa1111') {
    $plans = @($plans); foreach ($p in $plans) { if ($null -eq $p.seen) { $p.seen = To-Ms $at } }
    $sum = 0; foreach ($p in $plans) { $sum += $p.qty }
    $j = [ordered]@{ v = 1; date = $for.ToString('yyyy-MM-dd'); at = (To-Ms $at); plugin = '2.23.0'; total = $sum; sum = $sum; count = $plans.Count; noQty = 0; filters = @(); plans = $plans }
    foreach ($k in $more.Keys) { $j[$k] = $more[$k] }
    [IO.File]::WriteAllText((Join-Path (Get-PlanFolder) "$($for.ToString('yyyy-MM-dd'))_$tag.json"), (ConvertTo-Json $j -Depth 6), (New-Object Text.UTF8Encoding $false))
}
# Looks at the newest list. Returns Rows (by plan id), Doubts, Head.
function Look([string[]]$off = @()) {
    $g = Read-PlanLists; $run = Start-PlanLook $g.Lists[0] $g.Lists $script:Tpf
    if ($run.Look.Error) { throw $run.Look.Error }
    $rows = @(Get-PlanRows $run $off); $by = @{}; foreach ($r in $rows) { $by[$r.Id] = $r }
    $doubts = @(Get-PlanDoubts $run.List $run.Laid $run.Look (Get-Date) $script:Tpf $g.Bad)
    return @{ Rows = $by; All = $rows; Doubts = $doubts; Head = (Get-PlanHeadline @($rows | Where-Object { -not $_.Off }) $doubts); Run = $run }
}
function At([string]$dir, [string[]]$pics) { return @($pics | ForEach-Object { "$dir\$_" }) }

Describe '计划、文件夹和 .tpf 怎么对上' {
    It '插件下的：图都在 .tpf 里就是排过；没排、没下载分开写' {
        New-World
        $a = Add-Order "Downloads\提前打印$md\八组\GOFO-8，八组多件-2件-123456【某某仓库】" @((Pic 1), (Pic 2))
        $b = Add-Order "Downloads\提前打印$md\九组\GOFO-9，九组双面28_35-222222【某某仓库】" @((Pic 3))
        Save-Tpf "$mdBefore\1 提前打印$md 八组 8.tpf" (At $a @((Pic 1), (Pic 2)))
        Save-List @((P '1' 'GOFO-8，八组多件-2件' 30), (P '2' 'GOFO-9，九组双面28*35' 12), (P '3' 'GOFO-丙-1，混款单正' 5))
        $r = Look
        $r.Rows['1'].Kind | Should Be 'done'; $r.Rows['2'].Kind | Should Be 'todo'; $r.Rows['2'].Text | Should Be '下载好了，1 张图'
        $r.Rows['3'].Kind | Should Be 'none'; $r.Rows['3'].Text | Should Be '这台电脑上没找到文件'
        $r.Head.Text | Should Be '还差 2 个计划，17 件：没排 1 个，没下载 1 个'; $r.Head.Color | Should Be 'red'
    }
    It '客服晚上做好拷来的：文件夹随便放哪，外面写着日期就认得' {
        New-World
        $a = Add-Order "百度网盘\$md\八组\GOFO-18，八组多件-3件-765432【某某仓库】" @((Pic 1)); $b = Add-Order "百度网盘\$md\八组\GOFO-28，八组" @((Pic 2))
        Save-Tpf "$mdBefore\1 八组.tpf" (At $a @((Pic 1)))
        Save-List @((P '1' 'GOFO-18，八组多件-3件'), (P '2' 'GOFO-28，八组'))
        $r = Look; $r.Rows['1'].Kind | Should Be 'done'; $r.Rows['2'].Kind | Should Be 'todo'
    }
    It '每天的计划同名：昨天排过的不能算今天的' {
        New-World
        $old = Add-Order "Downloads\提前打印$mdBefore\八组\GOFO-8，八组多件-2件-111111【某某仓库】" @((Pic 1)) $early.AddDays(-1)
        Save-Tpf "$mdBefore\1 八组 8.tpf" (At $old @((Pic 1)))
        Save-List @((P '1' 'GOFO-8，八组多件-2件'))
        $r = Look; $r.Rows['1'].Kind | Should Be 'none'; $r.Rows['1'].Text | Should Match "$mdBefore 有同名的排过，是另一天的"
        $new = Add-Order "Downloads\提前打印$md\八组\GOFO-8，八组多件-2件-222222【某某仓库】" @((Pic 5))
        (Look).Rows['1'].Kind | Should Be 'todo'
    }
    It '文件夹外面没写日期：排过也只算拿不准，没排过算没排' {
        New-World
        $a = Add-Order '随便放\GOFO-8，八组多件' @((Pic 1)); $b = Add-Order '随便放\GOFO-18，八组多件' @((Pic 2)); Save-Tpf "$mdBefore\1.tpf" (At $a @((Pic 1)))
        Save-List @((P '1' 'GOFO-8，八组多件'), (P '2' 'GOFO-18，八组多件'))
        $r = Look; $r.Rows['1'].Kind | Should Be 'look'; $r.Rows['1'].Text | Should Match '没写日期'; $r.Rows['2'].Kind | Should Be 'todo'
    }
    It '没写日期，但插件记得是自己给这个计划下的：认得准' {
        New-World
        $a = Add-Order '随便放\GOFO-8，八组多件-123456【某某仓库】' @((Pic 1)); Save-Tpf "$mdBefore\1.tpf" (At $a @((Pic 1)))
        Save-List @((P '1' 'GOFO-8，八组多件' 10 @{ packs = @('GOFO-8，八组多件-123456【某某仓库】') }))
        (Look).Rows['1'].Kind | Should Be 'done'
    }
    It '那一包是插件给别的日子下的：不算，就算放错了日期文件夹' {
        New-World
        $a = Add-Order "Downloads\提前打印$md\八组\GOFO-8，八组多件-123456【某某仓库】" @((Pic 1)); Save-Tpf "$mdBefore\1.tpf" (At $a @((Pic 1)))
        Save-List @((P '9' 'GOFO-8，八组多件' 10 @{ packs = @('GOFO-8，八组多件-123456【某某仓库】') })) $now.AddHours(-9) @{} $before
        Save-List @((P '1' 'GOFO-8，八组多件'))
        (Look).Rows['1'].Kind | Should Be 'none'
    }
    It '日期是猜的（压缩包不是插件下的）：拿不准' {
        New-World
        $a = Add-Order "Downloads\提前打印$md\八组\GOFO-8，八组多件-123456【某某仓库】" @((Pic 1)); Save-Tpf "$mdBefore\1.tpf" (At $a @((Pic 1)))
        [IO.File]::WriteAllText((Join-Path $env:LOCALAPPDATA '生产计划助手\guessed_folders.txt'), "$a`r`n")
        Save-List @((P '1' 'GOFO-8，八组多件'))
        $r = Look; $r.Rows['1'].Kind | Should Be 'look'; $r.Rows['1'].Text | Should Match '日期可能差一天'
    }
    It '日期是猜的，后来「整理分组」把它挪了地方：还是拿不准' {
        New-World
        $a = Add-Order "Downloads\提前打印$md\八组\GOFO-8，八组多件-123456【某某仓库】" @((Pic 1)); Save-Tpf "$mdBefore\1.tpf" (At $a @((Pic 1)))
        [IO.File]::WriteAllText((Join-Path $env:LOCALAPPDATA '生产计划助手\guessed_folders.txt'), "D:\以前的地方\GOFO-8，八组多件-123456【某某仓库】`r`n")
        Save-List @((P '1' 'GOFO-8，八组多件'))
        (Look).Rows['1'].Kind | Should Be 'look'
    }
    It '文件夹已经删了、挪到别的电脑：按 .tpf 里的路径认，写明没核对张数' {
        New-World
        Save-Tpf "$mdBefore\1 八组 8.tpf" @("D:\客服\$md\八组\GOFO-8，八组多件-654321【某某仓库】\$(Pic 1)", "D:\客服\$md\八组\GOFO-8，八组多件-654321【某某仓库】\$(Pic 2)")
        Save-List @((P '1' 'GOFO-8，八组多件'))
        $r = Look; $r.Rows['1'].Kind | Should Be 'done'; $r.Rows['1'].Text | Should Be '1 八组 8（2 张，文件夹不在这台电脑上了，没核对张数）'
        $r.Head.Text | Should Be '没有漏的：1 个计划、10 件都在 .tpf 里，其中 1 个没法核对张数'
    }
    It '名字只对上一半：不算排过，写出来给人看' {
        New-World
        $a = Add-Order "$md\八组\GOFO-8，八组多件-改过的" @((Pic 1)); Save-Tpf "$mdBefore\1.tpf" (At $a @((Pic 1)))
        Save-List @((P '1' 'GOFO-8，八组多件-2件'))
        $r = Look; $r.Rows['1'].Kind | Should Be 'look'; $r.Rows['1'].Text | Should Match '名字对不全：GOFO-8，八组多件-改过的'
    }
    It '同一个编号两种计划：各认各的，不会串' {
        New-World
        $a = Add-Order "$md\大组\CBS-1，大组1001多件-很多件-111111【某某仓库】" @((Pic 1)); Save-Tpf "$mdBefore\1.tpf" (At $a @((Pic 1)))
        Save-List @((P '1' 'CBS-1，大组1001多件'), (P '2' 'CBS-1，大组1001多件-很多件'))
        $r = Look; $r.Rows['1'].Kind | Should Be 'none'; $r.Rows['2'].Kind | Should Be 'done'
    }
    It '一天里两个计划完全同名：只认出一个就都要看，两个都认出才算' {
        New-World
        $a = Add-Order "$md\八组\GOFO-8，八组多件-111111【某某仓库】" @((Pic 1)); Save-Tpf "$mdBefore\1.tpf" (At $a @((Pic 1)))
        Save-List @((P '1' 'GOFO-8，八组多件'), (P '2' 'GOFO-8，八组多件'))
        $r = Look; "$($r.Rows['1'].Kind) $($r.Rows['2'].Kind)" | Should Be 'look look'
        $b = Add-Order "$md\八组\GOFO-8，八组多件-222222【某某仓库】" @((Pic 2))
        $r = Look; (@($r.Rows['1'].Kind, $r.Rows['2'].Kind) | Sort-Object) -join ' ' | Should Be 'done todo'
        Save-Tpf "$mdBefore\2.tpf" (At $b @((Pic 2))); $r = Look; "$($r.Rows['1'].Kind) $($r.Rows['2'].Kind)" | Should Be 'done done'
    }
    It '同一包下了两次不算两个计划' {
        New-World
        $a = Add-Order "$md\八组\GOFO-8，八组多件-111111【某某仓库】" @((Pic 1)); $b = Add-Order "$md\八组\GOFO-8，八组多件-222222【某某仓库】" @((Pic 1)); Save-Tpf "$mdBefore\1.tpf" (At $a @((Pic 1)))
        Save-List @((P '1' 'GOFO-8，八组多件'), (P '2' 'GOFO-8，八组多件'))
        $r = Look; "$($r.Rows['1'].Kind) $($r.Rows['2'].Kind)" | Should Be 'look look'
    }
    It '计划在网页上改过名：照旧名字的文件夹还认得' {
        New-World
        $a = Add-Order "$md\八组\GOFO-8，八组多件-2件-111111【某某仓库】" @((Pic 1)); Save-Tpf "$mdBefore\1.tpf" (At $a @((Pic 1)))
        Save-List @((P '1' 'GOFO-8，八组多件-3件' 10 @{ names = @('【1】GOFO-8，八组多件-2件') }))
        (Look).Rows['1'].Kind | Should Be 'done'
    }
    It '名字怪的：没有逗号、有不能用的字、半角全角混着' {
        New-World
        $n = @('杂-5', '特价 3009/多件:A', 'GOFO-7,单正（加急）'); $f = @('杂-5-111111【某某仓库】', '特价 3009_多件_A-222222【某某仓库】', 'GOFO-7，单正(加急)-333333【某某仓库】 (1)'); $all = @()
        for ($i = 0; $i -lt 3; $i++) { $d = Add-Order "提前打印$md\其他\$($f[$i])" @((Pic $i)); $all += At $d @((Pic $i)) }
        Save-Tpf "$mdBefore\1.tpf" $all; Save-List @((P '1' $n[0]), (P '2' $n[1]), (P '3' $n[2]))
        $r = Look; (@('1', '2', '3' | ForEach-Object { $r.Rows[$_].Kind }) -join ' ') | Should Be 'done done done'
    }
    It '日期文件夹各种写法' {
        foreach ($w in "$md", "$($day.Month)-$($day.Day)", "$($day.Month)月$($day.Day)日", $day.ToString('MMdd'), $day.ToString('yyyy-MM-dd'), "提前打$md", "提前打印$($day.Month)-$($day.Day)", "${md}混单", "$md 八组") {
            New-World; $a = Add-Order "$w\GOFO-8，八组" @((Pic 1)); Save-Tpf 'x\1.tpf' (At $a @((Pic 1))); Save-List @((P '1' 'GOFO-8，八组')); "$w $((Look).Rows['1'].Kind)" | Should Be "$w done"
        }
    }
    It '丙8-10、红组1.3.5 不是日期' {
        New-World; $a = Add-Order "$md\丙8-10、18-20\GOFO-丙-8，混款" @((Pic 1)); $b = Add-Order "$md\红组1.3.5\CBS-1，红组" @((Pic 2)); Save-Tpf 'x\1.tpf' (@(At $a @((Pic 1))) + @(At $b @((Pic 2))))
        Save-List @((P '1' 'GOFO-丙-8，混款'), (P '2' 'CBS-1，红组')); $r = Look; "$($r.Rows['1'].Kind) $($r.Rows['2'].Kind)" | Should Be 'done done'
    }
}

Describe '排全了没有' {
    function One { return (Look).Rows['1'] }
    $name = "$md\八组\GOFO-8，八组多件-111111【某某仓库】"
    It '少一张：没排全，写出差几张' {
        New-World; $a = Add-Order $name @((Pic 1), (Pic 2), (Pic 3)); Save-Tpf 'x\1 八组 8.tpf' (At $a @((Pic 1), (Pic 2))); Save-List @((P '1' 'GOFO-8，八组多件'))
        $r = One; $r.Kind | Should Be 'part'; $r.Text | Should Be '只排了 2/3 张（1 八组 8）'; $r.Answer.Missing.Count | Should Be 1
    }
    It '分两次排、存在两个 .tpf 里：算全' {
        New-World; $a = Add-Order $name @((Pic 1), (Pic 2)); Save-Tpf 'x\1.tpf' (At $a @((Pic 1))); Save-Tpf 'x\2.tpf' (At $a @((Pic 2))); Save-List @((P '1' 'GOFO-8，八组多件')); (One).Kind | Should Be 'done'
    }
    It '又下了一包，多出一张：没排全' {
        New-World; $a = Add-Order $name @((Pic 1)); $b = Add-Order "$md\八组\GOFO-8，八组多件-222222【某某仓库】" @((Pic 1), (Pic 2)); Save-Tpf 'x\1.tpf' (At $a @((Pic 1))); Save-List @((P '1' 'GOFO-8，八组多件')); $r = One; $r.Kind | Should Be 'part'; $r.Text | Should Match '1/2'
    }
    It '客服做的排过，插件后来又下了同一单：还是排过' {
        New-World; $a = Add-Order "百度网盘\$md\八组\GOFO-8，八组多件-555555【某某仓库】" @((Pic 1)); $b = Add-Order "Downloads\提前打印$md\八组\GOFO-8，八组多件-222222【某某仓库】" @((Pic 1)) $late; Save-Tpf 'x\1.tpf' (At $a @((Pic 1))); Save-List @((P '1' 'GOFO-8，八组多件')); (One).Kind | Should Be 'done'
    }
    It '有图没转成 PSD：写出来；空文件夹也不算排过' {
        New-World; $a = Add-Order $name @((Pic 1), ((Pic 2) -replace 'psd$', 'png')); Save-List @((P '1' 'GOFO-8，八组多件')); $r = One; $r.Kind | Should Be 'todo'; $r.Text | Should Be '下载好了，2 张图，有 1 张还没转成 PSD'
        New-World; $a = Add-Order $name @(); Save-List @((P '1' 'GOFO-8，八组多件')); $r = One; $r.Kind | Should Be 'todo'; $r.Text | Should Match '里面没有图'
    }
    It '排过以后图又改过：拿不准' {
        New-World; $a = Add-Order $name @((Pic 1)) $late; Save-Tpf 'x\1.tpf' (At $a @((Pic 1))); Save-List @((P '1' 'GOFO-8，八组多件')); $r = One; $r.Kind | Should Be 'look'; $r.Text | Should Match '又改过'
        Save-Tpf 'x\2.tpf' (At $a @((Pic 1))) $now; (One).Kind | Should Be 'done'
    }
    It '重打的单：图在很久以前的 .tpf 里，不算这次排过' {
        New-World; $a = Add-Order $name @((Pic 1)); $old = $now.AddDays(-9); Save-Tpf 'x\1.tpf' @("D:\$($old.Month).$($old.Day)\八组\GOFO-68，八组\$(Pic 1)") $old; Save-List @((P '1' 'GOFO-8，八组多件')); $r = One; $r.Kind | Should Be 'todo'; $r.Text | Should Match '重打'
    }
    It '图片名里没有单号：只认同一个文件夹' {
        New-World; $a = Add-Order $name @('1.psd', '2.psd'); Save-Tpf 'x\1.tpf' @('D:\别处\GOFO-28，八组\1.psd', 'D:\别处\GOFO-28，八组\2.psd'); Save-List @((P '1' 'GOFO-8，八组多件')); (One).Kind | Should Be 'todo'
        Save-Tpf 'x\2.tpf' (At $a @('1.psd', '2.psd')); (One).Kind | Should Be 'done'
    }
    It '整理分组挪过的：旧位置排的也算' {
        New-World; $a = Add-Order $name @('1.psd'); $was = Join-Path $script:World "$md\GOFO-8，八组多件-111111【某某仓库】"; Save-Tpf 'x\1.tpf' @("$was\1.psd"); Write-DataFile 'moved.txt' "$a`t$was`r`n"; Save-List @((P '1' 'GOFO-8，八组多件')); (One).Kind | Should Be 'done'
    }
    It '发送过、没存 .tpf：拿不准' { New-World; $a = Add-Order $name @((Pic 1)); $script:Sent = @{ $a = '12-26 10:00' }; Save-List @((P '1' 'GOFO-8，八组多件')); $r = One; $r.Kind | Should Be 'look'; $r.Text | Should Match '没看到存好的' }
    It '插件没下成、正在下：写出原因' {
        New-World; Save-List @((P '1' 'GOFO-8，八组' 1 @{ trouble = '没下成：网络断了' }), (P '2' 'GOFO-18，八组' 1 @{ busy = $true }), (P '3' 'GOFO-28，八组' 1 @{ download = 'redownload' }))
        $r = Look; $r.Rows['1'].Text | Should Be '插件说没下成：网络断了'; $r.Rows['2'].Text | Should Be '插件正在下载'; $r.Rows['3'].Text | Should Be '网页显示有人下载过，这台电脑上没找到'
    }
}

Describe '不能错说「没有漏的」' {
    function Good { New-World; $a = Add-Order "$md\八组\GOFO-8，八组" @((Pic 1)); Save-Tpf 'x\1.tpf' (At $a @((Pic 1))) }
    It '清单新、全、都排过：才说没有漏的' { Good; Save-List @((P '1' 'GOFO-8，八组')); $r = Look; $r.Doubts.Count | Should Be 0; $r.Head.Text | Should Be '没有漏的：1 个计划、10 件都在 .tpf 里'; $r.Head.Color | Should Be 'green' }
    foreach ($c in @(@('清单旧了', -120, @{}, '后来加的计划不在里面'), @('昨天读的', -1500, @{}, '后来加的计划不在里面'), @('总件数对不上', 0, @{ total = 60 }, '网页写着 60 件，清单里只有 10 件'), @('没读到总件数', 0, @{ total = $null }, '没读到总件数'), @('网页上还搜着别的', 0, @{ filters = @('计划名称') }, '还搜着「计划名称」'), @('有计划没读到件数', 0, @{ noQty = 2 }, '2 个计划没读到件数'))) {
        It "$($c[0])：不说没有漏的，写出原因" { Good; Save-List @((P '1' 'GOFO-8，八组')) $now.AddMinutes($c[1]) $c[2]; $r = Look; $r.Head.Color | Should Be 'orange'; $r.Head.Text | Should Match '清单可能不全'; ($r.Doubts -join '') | Should Match $c[3] }
    }
    It '有 .tpf 读不出来、有清单读不出来：也不说' {
        Good; Save-List @((P '1' 'GOFO-8，八组')); [IO.File]::WriteAllText((Join-Path $script:Tpf 'x\坏的.tpf'), 'zzz'); $r = Look; $r.Head.Color | Should Be 'orange'; ($r.Doubts -join '') | Should Match '1 个 .tpf 读不出来：坏的.tpf'
        Good; Save-List @((P '1' 'GOFO-8，八组')); [IO.File]::WriteAllText((Join-Path (Get-PlanFolder) "$($day.ToString('yyyy-MM-dd'))_bbbb2222.json"), '{"v":1,'); $r = Look; $r.Head.Color | Should Be 'orange'; ($r.Doubts -join '') | Should Match '有清单文件读不出来'
    }
    It '最后一次没看到的计划：没排的话还列着，写明可能取消了' {
        Good; Save-List @((P '1' 'GOFO-8，八组'), (P '2' 'GOFO-18，八组' 5 @{ seen = (To-Ms $early) })); $r = Look; $r.Rows['2'].Kind | Should Be 'none'; $r.Rows['2'].Text | Should Match '可能取消了'; $r.Head.Color | Should Be 'red'
    }
    It '不查的组：不算进去；没见过的新组照查；都不勾不说没有漏的' {
        Good; Save-List @((P '1' 'GOFO-8，八组'), (P '2' 'GOFO-1，一组' 7)); $r = Look @('一组'); $r.Head.Text | Should Be '没有漏的：1 个计划、10 件都在 .tpf 里'
        (Look).Head.Text | Should Be '还差 1 个计划，7 件：没下载 1 个'; (Look @('一组', '八组')).Head.Color | Should Be 'orange'
        Set-PlanGroupsOff @('一组', '大组'); (Get-PlanGroupsOff) -join '|' | Should Be '一组|大组'
    }
}

# 压缩包里的图和文件夹、.tpf 对数。插件整理完把包留在「已解压压缩包\提前打印12.28」里。
Add-Type -AssemblyName System.IO.Compression
function Png([int]$n) { return (Pic $n) -replace '\.psd$', '.png' }
function Save-Zip([string]$rel, [string[]]$names) {
    $f = Join-Path $script:World $rel; [void][IO.Directory]::CreateDirectory((Split-Path -Parent $f)); $s = [IO.File]::Create($f)
    $z = New-Object System.IO.Compression.ZipArchive $s, 'Create'; foreach ($n in $names) { $w = $z.CreateEntry($n).Open(); $w.Write([byte[]](1, 2, 3), 0, 3); $w.Dispose() }; $z.Dispose(); $s.Dispose()
}
$leaf8 = 'GOFO-8，八组多件-123456【某某仓库】'; $dir8 = "Downloads\提前打印$md\八组\$leaf8"; $zip8 = "Downloads\已解压压缩包\提前打印$md\$leaf8.zip"
# One plan: $have pictures in the folder (none: the folder is gone), $pack names in the pack, $laid pictures in the layout file.
function Get-One($have, $pack, $laid, $more = @{}) {
    New-World; $a = Join-Path $script:World $dir8
    if ($have) { [void](Add-Order $dir8 @($have | ForEach-Object { Pic $_ })) }
    if ($pack) { Save-Zip $zip8 $pack }
    if ($laid) { Save-Tpf "$mdBefore\1 八组 8.tpf" (At $a @($laid | ForEach-Object { Pic $_ })) }
    Save-List @((P '1' 'GOFO-8，八组多件' 10 $more)); $r = Look; $x = $r.Rows['1']; return "$($x.Kind) / $($x.Text) / $($r.Head.Color)"
}
function Get-Many([int]$n, [int]$few) {
    New-World; $l = @(); $t = @()
    foreach ($i in 1..$n) { $q = @((Pic ($i * 10)), (Pic ($i * 10 + 1))); $t += At (Add-Order "Downloads\提前打印$md\八组\GOFO-$($i)8，八组多件-$(100000 + $i)【某某仓库】" $q) $q; $l += P "$i" "GOFO-$($i)8，八组多件" 5 @{ orders = $(if ($i -le $few) { 5 } else { 2 }) } }
    Save-Tpf "$mdBefore\1.tpf" $t; Save-List $l; $r = Look; return "$(@($r.All | Where-Object { $_.Kind -eq 'look' }).Count) $($r.Doubts.Count)"
}
Describe '文件夹里少了图也要说出来' {
    $ten = @(1..10 | ForEach-Object { Png $_ })
    It '一张没转成、PNG 又删了' { Get-One (1..9) $ten (1..9) | Should Be 'part / 少了 1 张图：压缩包里有 10 张，文件夹里没有它们（文件夹里的 9 张都排了：1 八组 8） / red' }
    It '一张不少' { Get-One (1..10) $ten (1..10) | Should Be 'done / 1 八组 8 / green' }
    It '没有压缩包、不知道单数：照旧' { Get-One (1..9) $null (1..9) | Should Be 'done / 1 八组 8 / green' }
    It '没有压缩包，计划写着 10 单' { Get-One (1..9) $null (1..9) @{ orders = 10 } | Should Be 'look / 图只有 9 单的，计划写着 10 单，看看是不是少了图或者后来加了单（1 八组 8） / orange' }
    It '下载以后计划又加了件数' { Get-One (1..10) $ten (1..10) @{ gotQty = 10; qty = 16; orders = 16 } | Should Be 'look / 下载时是 10 件，现在 16 件，后来加的没下（排过的：1 八组 8） / orange' }
    It '还没排、又少图' { Get-One (1..9) $ten $null | Should Be 'todo / 下载好了，9 张图，少了 1 张图：压缩包里有 10 张，文件夹里没有它们 / red' }
    It '排了一半、又少图' { Get-One (1..9) $ten (1..4) | Should Be 'part / 只排了 4/9 张（1 八组 8），还少了 1 张图：压缩包里有 10 张，文件夹里没有它们 / red' }
    It '包里两张同名的，只解压出一张' { Get-One (1..2) @("正面/$(Png 1)", "背面/$(Png 1)", (Png 2)) (1..2) | Should Be 'part / 少了 1 张图：压缩包里有 3 张，文件夹里没有它们（文件夹里的 2 张都排了：1 八组 8） / red' }
    It '包里的说明文件不算图' { Get-One (1..2) @((Png 1), (Png 2), '说明.txt', 'x/') (1..2) | Should Be 'done / 1 八组 8 / green' }
    It '打完把文件夹删了：和压缩包对' {
        Get-One $null $ten (1..10) | Should Be 'done / 1 八组 8（10 张，文件夹不在了，和压缩包对过，一张不少） / green'
        Get-One $null $ten (1..9) | Should Be 'part / 少了 1 张图：压缩包里有 10 张，只排了 9 张（1 八组 8），文件夹不在这台电脑上了 / red'
    }
    It '压缩包是坏的：当没有' { New-World; $a = Add-Order $dir8 @((Pic 1)); $f = Join-Path $script:World $zip8; [void][IO.Directory]::CreateDirectory((Split-Path -Parent $f)); [IO.File]::WriteAllText($f, '坏的'); Save-Tpf 'x\1.tpf' (At $a @((Pic 1))); Save-List @((P '1' 'GOFO-8，八组多件')); (Look).Rows['1'].Kind | Should Be 'done' }
    It '大多数计划的单数都不够：是单数对不上号，不逐个报' { Get-Many 6 2 | Should Be '2 0'; Get-Many 6 5 | Should Be '0 1' }
    It '同一组的第二波：只说新的没排' {
        New-World; $a = Add-Order "Downloads\提前打印$md\八组\GOFO-8，八组多件-111111【某某仓库】" @((Pic 1)); Save-Tpf 'x\1.tpf' (At $a @((Pic 1))); [void](Add-Order "Downloads\提前打印$md\八组\GOFO-38，八组多件-222222【某某仓库】" @((Pic 2)))
        Save-List @((P '1' 'GOFO-8，八组多件'), (P '2' 'GOFO-38，八组多件'), (P '3' 'GOFO-48，八组多件')); $r = Look; "$($r.Rows['1'].Kind) $($r.Rows['2'].Kind) $($r.Rows['3'].Kind)" | Should Be 'done todo none'
    }
}

Describe '清单文件' {
    It 'Chrome 和 Edge 各写一份：合在一起，件数照后读的' {
        New-World; Save-List @((P '1' 'GOFO-8，八组' 10 @{ packs = @('a-111111') }), (P '2' 'GOFO-18，八组')) $early; Save-List @((P '1' 'GOFO-8，八组' 12), (P '3' 'GOFO-28，八组')) $now @{} $day 'bbbb2222'
        $g = Read-PlanLists; $g.Lists.Count | Should Be 1; $l = $g.Lists[0]; $l.Plans.Count | Should Be 3; $l.Plans['1'].Qty | Should Be 12; ($l.Plans['1'].Packs -join '') | Should Be 'a-111111'; $l.Count | Should Be 2
    }
    It '好几天：最后读的那天排前面；别的文件、临时文件不看' {
        New-World; Save-List @((P '1' 'x-1，八组')) $early @{} $day; Save-List @((P '1' 'x-1，八组')) $now @{} $before
        [IO.File]::WriteAllText((Join-Path (Get-PlanFolder) '我的.json'), 'x'); [IO.File]::WriteAllText((Join-Path (Get-PlanFolder) '2026-01-01_aaaa.12.tmp'), 'x')
        $g = Read-PlanLists; $g.Lists[0].Day | Should Be $before; $g.Lists.Count | Should Be 2; $g.Bad.Count | Should Be 0
    }
    It '以后的插件多写几样、少写几样都读得出来' {
        New-World; [IO.File]::WriteAllText((Join-Path (Get-PlanFolder) "$($day.ToString('yyyy-MM-dd'))_c.json"), "{`"v`":2,`"date`":`"x`",`"at`":$(To-Ms $now),`"new`":{},`"plans`":[{`"id`":7,`"title`":`"GOFO-8，八组`",`"more`":[1]}]}")
        $r = Look; $r.Rows['7'].Kind | Should Be 'none'; $r.Rows['7'].Qty | Should Be $null
    }
    It '一个清单都没有' { New-World; (Read-PlanLists).Lists.Count | Should Be 0; $env:LOCALAPPDATA = Join-Path $script:World '没有'; (Read-PlanLists).Lists.Count | Should Be 0 }
    It '组的顺序和名字' { New-World; Save-List @((P '1' '杂-5'), (P '2' 'CBS-1，红组'), (P '3' 'GOFO-1，十组'), (P '4' 'GOFO-丙-1，x'), (P '5' 'GOFO-1，八组')); (@(Get-PlanGroups @((Read-PlanLists).Lists[0].Plans.Values) | ForEach-Object { Get-PlanGroupLabel $_ }) -join '|') | Should Be '八组|十组|丙组|红组|没写组名的' }
    It '164 个计划、5000 张图：几秒内查完，一个不错' {
        New-World; $plans = @(); $laid = @(); $gr = '一组', '二组', '三组', '四组', '五组', '六组', '七组', '八组', '九组', '十组'
        for ($i = 0; $i -lt 164; $i++) { $g = $gr[$i % 10]; $n = "GOFO-$($i + 1)，${g}多件-2件"; $pics = @(1..30 | ForEach-Object { Pic ($i * 100 + $_) }); $plans += P "$i" $n 45; if ($i % 4 -ne 3) { $d = Add-Order "Downloads\提前打印$md\$g\$n-$(100000 + $i)【某某仓库】" $pics; if ($i % 4 -ne 2) { $laid += At $d $pics } } }
        Save-Tpf "$mdBefore\1.tpf" $laid; Save-List $plans
        $sw = [Diagnostics.Stopwatch]::StartNew(); $r = Look; $sw.Stop(); Write-Host "    $([int]$sw.Elapsed.TotalMilliseconds) ms"
        (@('todo', 'none', 'done' | ForEach-Object { $k = $_; @($r.All | Where-Object { $_.Kind -eq $k }).Count }) -join ' ') | Should Be '41 41 82'
        $sw.Elapsed.TotalSeconds -lt 15 | Should Be $true
    }
}

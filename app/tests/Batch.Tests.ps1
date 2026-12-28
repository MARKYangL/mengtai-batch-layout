# The whole batch as Main.ps1 runs it, with a stand-in window and a scripted person answering the questions.
. (Join-Path $PSScriptRoot '..\src\TitleParse.ps1')
. (Join-Path $PSScriptRoot '..\src\Scan.ps1')
. (Join-Path $PSScriptRoot '..\src\DtpNames.ps1')
. (Join-Path $PSScriptRoot '..\src\Steps.ps1')
. (Join-Path $PSScriptRoot '..\src\Laid.ps1')
. (Join-Path $PSScriptRoot '..\src\Others.ps1')
. (Join-Path $PSScriptRoot '..\src\Sort.ps1')
. (Join-Path $PSScriptRoot '..\src\Groups.ps1')

# Only the functions of Main.ps1, without opening its window.
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '..\src\Main.ps1'), [ref]$null, [ref]$null)
foreach ($n in 'Get-OrderRows', 'Get-CheckedRows', 'Get-RowsName', 'Get-DaySequence', 'Get-OpenDocOrders', 'Start-Batch', 'Export-Report', 'Get-ReportFolder', 'Get-OpenDocNumbers', 'Save-OpenDoc', 'Set-OpenDoc', 'Read-OpenDoc', 'Test-OpenDoc', 'Get-NameFor', 'Get-OpenDocSays', 'Get-RowSays', 'Clear-Ticks') {
    $fn = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
    if ($fn) { . ([scriptblock]::Create($fn.Extent.Text)) }
}

function Show-Ask([string]$text, [string]$buttons = 'OK', [string]$icon, [string]$default) {
    $script:Asked += $text
    if ($buttons -eq 'OK') { return 'OK' }
    $a = $script:Answers[0]; $script:Answers = @($script:Answers | Select-Object -Skip 1)
    return $a
}
function Show-Info($text) { [void](Show-Ask $text) }
function Set-RowResult($row, $text) { $row.Cells['result'].Value = $text }
function Set-Progress { }; function Show-Mini { }; function Update-SuggestedName { $script:txtName.Text = Get-RowsName @(Get-CheckedRows); $script:LastSuggested = $script:txtName.Text }; function Update-Summary { }
function Set-GridLocks { }; function Open-GroupsOf { }
function Get-SentLog { return @{} }; function Add-SentLog($p) { if (Test-Fails 'log') { throw '磁盘满了' }; $script:Did += "记录$(Split-Path -Leaf $p)" }
function Get-DtpDocName { return $script:Doc }; function Get-DayFolder { return (Join-Path (Join-Path $TestDrive '当天打印文件') '12.26') }
function Get-AutoDayFolder { return (Get-DayFolder) }; function Confirm-SaveTo { return $script:SaveDay }
function Confirm-PrintFolder { return $true }
# What the look at the layout files found: folder number -> @(kind, text, twin).
function Wait-LaidScan {
    $script:LaidScan = @{ Done = @{ IsCompleted = $true }; Complete = (-not $script:Gap); Unreadable = @($script:Gap | Where-Object { $_ }) }
    foreach ($f in $script:Folders) { $l = @($script:Laid[$f.Number]); if ($l[0]) { $f.LaidKind = $l[0]; $f.LaidText = $l[1]; $f.LaidTwin = $l[2] } }
}
function Test-OcrLanguage { return $script:Lang }
function Set-LayoutBaseline { }; function Save-LayoutSettings { }; function Write-RunLog { }
function Test-StopRequested { return $false }
function Read-LayoutTitle { return @{ Images = 0; Exact = $true; Text = '' } }
function Start-Sleep { }
function Save-DtpDocument($p) { $script:Did += '存tpf'; $script:SavedAs = [IO.Path]::GetFileNameWithoutExtension($p); $script:SavedIn = Split-Path -Parent $p }
function Export-DtpPrintFile($p) { $script:Did += '出prn' }
# Each step takes its next result from $script:Fail (step name -> list of $true = fails).
function Test-Fails($step) { $l = @($script:Fail[$step]); if ($l.Count -eq 0) { return $false }; $script:Fail[$step] = @($l | Select-Object -Skip 1); return [bool]$l[0] }
function Add-FilesToLayout($paths, $folder) { if (Test-Fails 'drop') { throw '没放成' }; $script:Did += '放' }
function Wait-LayoutCount($n) {
    $s = 'match'; if (Test-Fails 'unclear') { $s = 'unclear' } elseif (Test-Fails 'differs') { $s = 'differs' }
    return @{ State = $s; Images = $(if ($s -eq 'match') { $n } elseif ($s -eq 'differs') { $n - 1 } else { $null }); Copies = $n; Text = 'IOO' }
}
function Send-Layout { if (Test-Fails 'send') { throw '认不出' }; $script:Did += '发送' }
function Wait-LayoutSuccess { return -not (Test-Fails 'success') }
function Clear-LayoutList { if (Test-Fails 'clear') { throw '认不出红叉' }; $script:Did += '清空' }

function Start-TestBatch([hashtable]$fail, [string[]]$answers, [int]$folders = 2, [hashtable]$laid = @{}, [string]$gap = '', [scriptblock]$before = {}) {
    $script:Laid = $laid; $script:Gap = $gap; $script:LaidGapSeen = $null; $script:Doc = ''; $script:OpenDoc = $null
    $script:Fail = $fail; $script:Answers = $answers; $script:Asked = @(); $script:Did = @(); $script:Lang = @('zh-Hans-CN')
    $script:Folders = @(1..$folders | ForEach-Object { [PSCustomObject]@{ Name = "GOFO-$_"; Path = "C:/x/$_"; Number = $_; PsdCount = 100; PsdFiles = @(); Status = 'ok'; Leftover = @(); MissingPsd = @(); LaidKind = 'none'; LaidText = ''; LaidTwin = ''; Touched = $false } })
    $script:GroupDir = Join-Path $TestDrive '八组'
    New-Item -ItemType Directory -Path $script:GroupDir -Force | Out-Null
    $rows = @($script:Folders | ForEach-Object { @{ Tag = $_; Cells = @{ pick = @{ Value = $true }; result = @{ Value = '' } } } })
    $script:grid = @{ Rows = $rows; ReadOnly = $false }
    foreach ($n in 'btnStart', 'btnPick', 'btnSort', 'btnRefresh', 'btnStop', 'lblStatus') { Set-Variable -Scope Script -Name $n -Value @{ Enabled = $true; Text = ''; ForeColor = '' } }
    $script:txtName = @{ Text = '1 test' }; $script:chkTpf = @{ Checked = $true }; $script:chkPrn = @{ Checked = $true }
    $script:cmbMethod = @{ SelectedIndex = 0 }
    $script:form = New-Object PSObject -Property @{ WindowState = '' }; $script:form | Add-Member ScriptMethod Activate { }
    $script:mini = New-Object PSObject; $script:mini | Add-Member ScriptMethod Hide { }
    $script:LastSuggested = $null; $script:SaveDay = Get-DayFolder; $script:SavedIn = ''
    $script:Groups = @()
    . $before
    Start-Batch
    return ($script:Did -join ' ')
}
if (-not ('System.Windows.Forms.Application' -as [type])) {
    try { Add-Type -AssemblyName System.Windows.Forms } catch { Add-Type 'namespace System.Windows.Forms { public static class Application { public static void DoEvents() { } } }' }
}

Describe '整批：停住以后怎么接着排' {
    $one = '放 发送 记录1 清空'; $two = '放 发送 记录2 清空'; $save = '存tpf 出prn'
    It '一切正常，一次都不问' {
        Start-TestBatch @{} @() | Should Be "$one $two $save"
        $script:Asked.Count | Should Be 1   # only the closing message
    }
    It '核对表单独放在 当天打印文件\核对表 里，组文件夹里不放东西，最后写明在哪' {
        Start-TestBatch @{} @() | Out-Null
        $dir = Join-Path (Join-Path (Join-Path $TestDrive '当天打印文件') '核对表') '12.26'
        $files = @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue)
        ($files.Count -ge 1) | Should Be $true
        @(Get-ChildItem -LiteralPath $script:GroupDir).Count | Should Be 0
        $script:Asked[-1].Contains($dir) | Should Be $true
    }
    It '100 读不清，看一眼确认后继续' {
        Start-TestBatch @{ unclear = @($true) } @('Yes') | Should Be "$one $two $save"
        ($script:Asked[0] -like '*不代表数量不对*100*') | Should Be $true
        $script:grid.Rows[0].Tag.MtImages | Should Be '100（人工确认）'
        $script:grid.Rows[1].Tag.MtImages | Should Be 100
    }
    It '读不清，选再读一次就好了' { Start-TestBatch @{ unclear = @($true, $false) } @('No') | Should Be "$one $two $save" }
    It '数量真的不对：没有【是】可选，取消后不发送也不存文件' {
        Start-TestBatch @{ differs = @($true) } @('Cancel') | Should Be '放'
        ($script:Asked[0] -like '*99*100*') | Should Be $true
    }
    It '发送认不出，人工发送后只清空，不会重复发送' { Start-TestBatch @{ send = @($true) } @('Yes') | Should Be "放 记录1 清空 $two $save" }
    It '等不到成功，人工确认后不会重复发送' { Start-TestBatch @{ success = @($true) } @('Yes') | Should Be "$one $two $save" }
    It '清空认不出红叉，重试后继续' { Start-TestBatch @{ clear = @($true) } @('Retry') | Should Be "$one $two $save" }
    It '拖放没成功，人工拖进去后继续' { Start-TestBatch @{ drop = @($true) } @('Yes') | Should Be "发送 记录1 清空 $two $save" }
    It '中途取消：前面排好的有记录，不自动存文件' { Start-TestBatch @{ send = @($false, $true) } @('Cancel') | Should Be "$one 放" }
    It '停在清空列表点了取消：这一单已经记下，勾也去掉，下次不会再排' {
        Start-TestBatch @{ clear = @($true) } @('Cancel') | Should Be '放 发送 记录1'
        $script:grid.Rows[0].Cells['pick'].Value | Should Be $false
        $script:grid.Rows[1].Cells['pick'].Value | Should Be $true
        $script:grid.Rows[0].Cells['result'].Value | Should Be '✓ 已发送（停在清空列表）'
        ($script:Asked[-1] -like '*已经发送的 1 个*没存*') | Should Be $true
        ($script:OpenDoc.Numbers -join ',') | Should Be '1'
    }
    It '还没看到成功就取消：不算排过，勾还在' {
        Start-TestBatch @{ success = @($true) } @('Cancel') | Should Be '放 发送'
        $script:grid.Rows[0].Cells['pick'].Value | Should Be $true
        $script:OpenDoc | Should Be $null
    }
    It '清空重试几次，只记一次' { Start-TestBatch @{ clear = @($true, $true) } @('Retry', 'Retry') | Should Be "$one $two $save" }
    It '最后一个停在清空：说清楚只差存文件' {
        Start-TestBatch @{ clear = @($false, $true) } @('Cancel') | Should Be "$one 放 发送 记录2"
        ($script:Asked[-1] -like '*只差存文件*') | Should Be $true
    }
    It '全部存好以后，不再记得打开的文档' { Start-TestBatch @{} @() | Out-Null; $script:OpenDoc | Should Be $null }
    It '记录存不进去：照样排完，最后说出来' {
        Start-TestBatch @{ log = @($true) } @() | Should Be "放 发送 清空 $two $save"
        ($script:Asked[-1] -like '*记录没存上*磁盘满了*') | Should Be $true
    }
}

# In Pester 3 and 4 a mock lasts for its whole Describe, so each of these has one of its own.
Describe '整批：不顺的时候 1' {
    It '打印文件夹没定下来：不开始排版' {
        Mock Confirm-PrintFolder { $false }
        Start-TestBatch @{} @() | Should Be ''
    }
}
Describe '整批：不顺的时候 2' {
    It '核对表存不进去：最后说出来' {
        Mock Export-Report { throw '磁盘满了' }
        Start-TestBatch @{} @() | Out-Null
        ($script:Asked[-1] -like '*核对表没存成*磁盘满了*') | Should Be $true
    }
}
Describe '整批：不顺的时候 3' {
    It 'Windows 没有中文识别：开始前就说明怎么装' {
        Mock Test-OcrLanguage { @('en-US') }
        Start-TestBatch @{} @() | Should Be ''
        ($script:Asked[0] -like '*中文*') | Should Be $true
    }
}

Describe '整批：存到哪个文件夹' {
    It '自己选的文件夹：存在那里，核对表还在当天打印文件里' {
        $vip = Join-Path $TestDrive 'VIP'
        Start-TestBatch @{} @() 1 @{} '' { $script:SaveDay = $vip } | Should Match '存tpf 出prn$'
        $script:SavedIn | Should Be $vip; Test-Path -LiteralPath $vip | Should Be $true
        @(Get-ChildItem -LiteralPath (Get-ReportFolder)).Count | Should Not Be 0; Get-ReportFolder | Should Match '当天打印文件\\核对表|当天打印文件/核对表'
    }
    It '排到半夜过了 12 点：还是存在开始时的文件夹' {
        $first = Join-Path $TestDrive '12.26'
        Start-TestBatch @{} @() 1 @{} '' { $script:SaveDay = $first; Mock Get-DayFolder { Join-Path $TestDrive '12.27' } } | Should Match '存tpf'
        $script:SavedIn | Should Be $first
    }
    It '没定下来：不开始，什么都不发送' { Start-TestBatch @{} @() 1 @{} '' { $script:SaveDay = '' } | Should Be ''; $script:lblStatus.Text | Should Match '没有开始' }
    It '两个自动存的开关都关了：不用问存到哪' {
        Start-TestBatch @{} @() 1 @{} '' { $script:SaveDay = ''; $script:chkTpf.Checked = $false; $script:chkPrn.Checked = $false } | Should Be '放 发送 记录1 清空'
    }
}

Describe '整批：开始前对照已经排过的' {
    $one = '放 发送 记录1 清空'; $two = '放 发送 记录2 清空'; $save = '存tpf 出prn'
    $done1 = @{ 1 = @('done', '排过：1 八组 1', '') }
    It '勾了排过的：问一次，写明出自哪个文件' {
        Start-TestBatch @{} @('Cancel') 2 $done1 | Should Be ''
        ($script:Asked[0] -like '*GOFO-1*排过：1 八组 1*') | Should Be $true
    }
    It '选跳过：只排别的' { Start-TestBatch @{} @('No') 2 $done1 | Should Be "$two $save"; $script:grid.Rows[0].Cells['pick'].Value | Should Be $false }
    It '选再排一次：照排' { Start-TestBatch @{} @('Yes') 2 $done1 | Should Be "$one $two $save" }
    It '全都排过又选跳过：不开始' { Start-TestBatch @{} @('No') 1 $done1 | Should Be '' }
    It '只排过一部分：不会给【跳过】，只能整个照排或回去看' {
        $part = @{ 1 = @('part', '只排过 3/100 张：1', '') }
        Start-TestBatch @{} @('No') 2 $part | Should Be ''
        $script:grid.Rows[0].Cells['pick'].Value | Should Be $true
        Start-TestBatch @{} @('Yes') 2 $part | Should Be "$one $two $save"
    }
    It '同样的单打包了两次：两个都勾才问，只勾一个不问' {
        Start-TestBatch @{} @('No') 2 @{ 2 = @('twin', '重复，和「GOFO-1」一样', 'C:/x/1') } | Should Be "$one $save"
        Start-TestBatch @{} @() 2 @{ 2 = @('twin', '重复，和「GOFO-9」一样', 'C:/x/9') } | Should Be "$one $two $save"
    }
    It '有排版文件读不出来：先说，再由人决定' {
        Start-TestBatch @{} @('No') 2 @{} 'C:/x/坏.tpf' | Should Be ''
        ($script:Asked[0] -like '*坏.tpf*没标全*') | Should Be $true
        Start-TestBatch @{} @('Yes') 2 @{} 'C:/x/坏.tpf' | Should Be "$one $two $save"
    }
}

Describe '整批：像没存完的 PSD，自己点了才照样排' {
    $one = '放 发送 记录1 清空'; $two = '放 发送 记录2 清空'; $save = '存tpf 出prn'
    function Set-Odd([int]$n, [string[]]$broken, [string[]]$missing) {
        $f = $script:Folders[$n - 1]; $f.Status = 'error'; $f.PsdCount = 2; $f.PsdFiles = [string[]]@("C:/x/$n/a.psd", "C:/x/$n/c.psd")
        $f | Add-Member -NotePropertyName BrokenPsd -NotePropertyValue $broken; $f.MissingPsd = [string[]]@($missing + @($broken | ForEach-Object { "$_（没存完，是坏的，要重新转）" }))
    }
    $odd1 = { Set-Odd 1 @('b.psd', 'd.psd') @() }
    It '选照样排：先写明是哪几张，再连这几张一起排，数量也算进去' {
        Start-TestBatch @{} @('Yes') 2 @{} '' $odd1 | Should Be "$one $two $save"
        ($script:Asked[0] -like '*GOFO-1*b.psd、d.psd*照样排*') | Should Be $true; ($script:Asked[0] -like '*GOFO-2*') | Should Be $false
        $f = $script:Folders[0]; "$($f.PsdCount) $($f.MtImages) $(@($f.PsdFiles | ForEach-Object { Split-Path -Leaf $_ }) -join ',')" | Should Be '4 4 a.psd,b.psd,c.psd,d.psd'
    }
    It '选跳过：和以前一样只排别的' { Start-TestBatch @{} @('No') 2 @{} '' $odd1 | Should Be "$two $save"; $script:grid.Rows[0].Cells['pick'].Value | Should Be $false; $script:Folders[0].PsdCount | Should Be 2 }
    It '不会自己勾上' { foreach ($k in 'none', 'part') { Test-LaidTick 'error' $k | Should Be $false } }
    It '选取消：不开始，勾还在' { Start-TestBatch @{} @('Cancel') 2 @{} '' $odd1 | Should Be ''; $script:grid.Rows[0].Cells['pick'].Value | Should Be $true; $script:Folders[0].PsdCount | Should Be 2 }
    It '只勾了它又跳过：不开始' { Start-TestBatch @{} @('No') 1 @{} '' $odd1 | Should Be '' }
    It '里面还真的缺图：做法不变，只能跳过' {
        Start-TestBatch @{} @('Yes') 2 @{} '' { Set-Odd 1 @('b.psd') @('e.png') } | Should Be "$two $save"
        ($script:Asked[0] -like '*缺 PSD 或没有 PSD*GOFO-1*跳过*') | Should Be $true; ($script:Asked[0] -like '*照样*') | Should Be $false
    }
    It '一个真的缺、一个像没存完：分开问' {
        Start-TestBatch @{} @('Yes', 'Yes') 3 @{} '' { Set-Odd 1 @() @('e.png'); Set-Odd 2 @('b.psd') @() } | Should Be "$two 放 发送 记录3 清空 $save"
        $script:Asked.Count | Should Be 3
    }
    It '停住后再开始：会再问，不会放重' {
        Start-TestBatch @{ drop = @($true) } @('Yes', 'Cancel') 1 @{} '' $odd1 | Should Be ''
        $script:Answers = @('Yes'); $script:Asked = @(); $script:Did = @(); Start-Batch
        $script:Did -join ' ' | Should Be "$one $save"; $script:Folders[0].PsdCount | Should Be 4; ($script:Asked[0] -like '*b.psd、d.psd*') | Should Be $true
    }
}

Describe '接着排时文档名包括已经在文档里的' {
    $rows = @(@{ Tag = @{ Number = 18 } }, @{ Tag = @{ Number = 28 } })
    BeforeEach { $script:GroupDir = 'C:/x/八组'; $script:OpenDoc = $null; $script:Doc = 'untitled.tpf'; Save-OpenDoc $rows }
    It '文档还开着：算进去' { (Get-OpenDocNumbers) -join ',' | Should Be '18,28' }
    It '再停一次：接着累加' { Save-OpenDoc @(@{ Tag = @{ Number = 38 } }); (Get-OpenDocNumbers) -join ',' | Should Be '18,28,38' }
    It '关掉工具再打开：还记得' {
        function Write-DataFile([string]$name, [string]$text) { [IO.File]::WriteAllText((Join-Path $script:DataDir $name), $text) }
        $script:DataDir = Join-Path $TestDrive 'data'; New-Item -ItemType Directory -Path $script:DataDir -Force | Out-Null
        Save-OpenDoc @(@{ Tag = @{ Number = 38 } }); $script:OpenDoc = $null; Read-OpenDoc
        (Get-OpenDocNumbers) -join ',' | Should Be '18,28,38'
        $script:OpenDoc = $null; [IO.File]::SetLastWriteTime((Join-Path $script:DataDir 'open_doc.json'), (Get-Date).AddHours(-13)); Read-OpenDoc
        $script:OpenDoc | Should Be $null
    }
    It '文档在蒙泰里关了：忘掉；蒙泰没开：先留着' {
        function Get-DtpDocName { throw '找不到蒙泰主窗口' }
        Test-OpenDoc; ($null -ne $script:OpenDoc) | Should Be $true
        function Get-DtpDocName { return '' }
        Test-OpenDoc; $script:OpenDoc | Should Be $null
    }
    It '文档关了：不算' { $script:Doc = ''; @(Get-OpenDocNumbers).Count | Should Be 0 }
    It '自己存成别的名字了：不算' { $script:Doc = '1 八组 18-28.tpf'; @(Get-OpenDocNumbers).Count | Should Be 0 }
    It '换了一个组：不算' { $script:GroupDir = 'C:/x/九组'; @(Get-OpenDocNumbers).Count | Should Be 0 }
}

Describe '文档名' {
    $auto = { Update-SuggestedName }
    $openWith1 = { $script:Doc = 'untitled.tpf'; $script:OpenDoc = @{ Group = $script:GroupDir; Title = 'untitled.tpf'; Numbers = @(1) }; $script:grid.Rows[0].Cells['pick'].Value = $false }
    It '跳过排过的以后，名字只剩要排的' {
        [void](Start-TestBatch @{} @('No') 3 @{ 1 = @('done', '排过：x', '') } '' $auto); $script:SavedAs | Should Be '1 八组 2-3'
    }
    It '自己填的名字：跳过时不改，问的时候说明' {
        [void](Start-TestBatch @{} @('No') 3 @{ 1 = @('done', '排过：x', '') } '' { Update-SuggestedName; $script:txtName.Text = '我的名字' })
        $script:SavedAs | Should Be '我的名字'; ($script:Asked[0] -like '*自己填的【我的名字】*不会跟着改*') | Should Be $true
    }
    It '往没存的文档里接着排：先说里面有哪些、名字会写成什么，点是才改' {
        [void](Start-TestBatch @{} @('Yes') 3 @{} '' { . $openWith1; Update-SuggestedName; $script:Shown = $script:txtName.Text })
        $script:Shown | Should Be '1 八组 2-3'   # before the start only what is ticked
        ($script:Asked[0] -like '*已经有之前发送的 1，*名字会写成【1 八组 1-3】*') | Should Be $true
        $script:SavedAs | Should Be '1 八组 1-3'
    }
    It '不接着排：名字不动' {
        Start-TestBatch @{} @('No') 3 @{} '' { . $openWith1; Update-SuggestedName } | Should Be ''
        $script:txtName.Text | Should Be '1 八组 2-3'
    }
    It '最后一个停在清空：说出存的时候用的名字' {
        [void](Start-TestBatch @{ clear = @($false, $false, $true) } @('Yes', 'Cancel') 3 @{} '' { Update-SuggestedName; $script:Doc = 'untitled.tpf' })
        ($script:Asked[-1] -like '*名字可以用【1 八组 1-3】*') | Should Be $true
    }
    $mixed = { $script:GroupDir = Join-Path $TestDrive '九组'; $i = 0; foreach ($g in '九组', '十组', '九组') { $f = $script:Folders[$i++]; $f.Name = "GOFO-$i，$($g)多件" } }
    It '九组文件夹里还有十组：都勾就写两个组，跳过十组就只写九组' {
        [void](Start-TestBatch @{} @() 3 @{} '' { . $mixed; Update-SuggestedName }); $script:SavedAs | Should Be '1 九组-十组 1、2、3'
        [void](Start-TestBatch @{} @('No') 3 @{ 2 = @('done', '排过：x', '') } '' { . $mixed; Update-SuggestedName }); $script:SavedAs | Should Be '1 九组 1、3'
    }
    It '先排了十组停住，再接着排九组：存的名字两个组都写' {
        [void](Start-TestBatch @{} @('Yes') 3 @{} '' { . $mixed; $script:Doc = 'untitled.tpf'; $script:OpenDoc = @{ Group = $script:GroupDir; Title = 'untitled.tpf'; Numbers = @(2); Says = @('十组') }; $script:grid.Rows[1].Cells['pick'].Value = $false; Update-SuggestedName })
        $script:SavedAs | Should Be '1 九组-十组 1、2、3'
        [void](Start-TestBatch @{} @('Yes') 3 @{} '' { . $mixed; $script:Doc = 'untitled.tpf'; $script:OpenDoc = @{ Group = $script:GroupDir; Title = 'untitled.tpf'; Numbers = @(2) }; $script:grid.Rows[1].Cells['pick'].Value = $false; Update-SuggestedName })
        $script:SavedAs | Should Be '1 九组-十组 1、2、3'   # remembered by the version before this one
    }
}

# The folder of a day with its groups in the list. 红组 and 九组 have the same numbers.
Describe '总文件夹：几个组一起排' {
    # Orders of the list as group -> numbers; $pick: 红组1 and so on.
    function Set-Day([System.Collections.Specialized.OrderedDictionary]$groups, [string[]]$pick) {
        $script:GroupDir = 'C:\x\12.26'
        $script:Groups = @(foreach ($g in $groups.Keys) { [PSCustomObject]@{ IsGroup = $true; Path = "C:\x\12.26\$g"; Label = $g; Open = $false } })
        $script:Folders = @(foreach ($g in $script:Groups) { foreach ($n in $groups[$g.Label]) {
            [PSCustomObject]@{ Name = "CBS-$n，$($g.Label)多件-10000$n"; Path = "$($g.Path)\CBS-$n，$($g.Label)多件-10000$n"; Number = $n; PsdCount = 100; PsdFiles = @(); Status = 'ok'; Leftover = @(); MissingPsd = @()
                LaidKind = 'none'; LaidText = ''; LaidTwin = ''; LaidMark = $null; Touched = $false; Group = $g; Wanted = $true } } })
        $rows = @(foreach ($g in $script:Groups) { @{ Tag = $g; Cells = @{ pick = @{ Value = $true }; result = @{ Value = '' } } }
            foreach ($f in $script:Folders) { if ($f.Group.Label -eq $g.Label) { @{ Tag = $f; Cells = @{ pick = @{ Value = ($pick -contains "$($g.Label)$($f.Number)") }; result = @{ Value = '' } } } } } })
        $script:grid = @{ Rows = $rows; ReadOnly = $false }
        Update-SuggestedName
    }
    $day = [ordered]@{ '九组' = @(1, 2, 3); '红组' = @(1, 2, 3) }
    function Ticked { return (@(Get-CheckedRows | ForEach-Object { "$($_.Tag.Group.Label)$($_.Tag.Number)" }) -join ',') }
    # The orders in the way they went into Mengtai: 九组1 红组1 九组2
    function Went { return (@($script:Did | Where-Object { $_ -like '记录*' } | ForEach-Object { if ($_ -match '-(\d+)，(..)多件') { "$($Matches[2])$($Matches[1])" } }) -join ' ') }
    It '两个组各勾几个：按编号排，不是一个组排完再排下一个；存成一个文件，名字两个组都写' {
        Start-TestBatch @{} @() 1 @{} '' { Set-Day $day @('九组1', '九组2', '红组1') } | Should Be '放 发送 记录CBS-1，九组多件-100001 清空 放 发送 记录CBS-1，红组多件-100001 清空 放 发送 记录CBS-2，九组多件-100002 清空 存tpf 出prn'
        $script:SavedAs | Should Be '1 九组-红组 1-2'
        Ticked | Should Be ''
        @($script:Folders | Where-Object { $_.Wanted }).Count | Should Be 3   # what was not laid out stays as it was
    }
    $three = [ordered]@{ '八组' = @(8, 18, 28, 108); '九组' = @(9, 19, 29); '十组' = @(10, 20, 30) }
    $threeAll = @(foreach ($g in $three.Keys) { foreach ($n in $three[$g]) { "$g$n" } })
    It '八组九组十组一起排：8、9、10、18、19、20，小号在最前面，108 在 30 后面' {
        [void](Start-TestBatch @{} @() 1 @{} '' { Set-Day $three $threeAll })
        Went | Should Be '八组8 九组9 十组10 八组18 九组19 十组20 八组28 九组29 十组30 八组108'
    }
    It '九组 49 到 69、十组 20 到 50：十组的 20 最先' {
        [void](Start-TestBatch @{} @() 1 @{} '' { Set-Day ([ordered]@{ '九组' = @(49, 59, 69); '十组' = @(20, 30, 40, 50) }) @('九组49', '九组59', '九组69', '十组20', '十组30', '十组40', '十组50') })
        Went | Should Be '十组20 十组30 十组40 九组49 十组50 九组59 九组69'
    }
    It '排到一半停住：再开始时从没排的小号接着，还是按编号' {
        [void](Start-TestBatch @{ send = @($false, $false, $false, $false, $true) } @('Cancel') 1 @{} '' { Set-Day $three $threeAll })
        Went | Should Be '八组8 九组9 十组10 八组18'
        Ticked | Should Be '八组28,八组108,九组19,九组29,十组20,十组30'
        $left = @((Ticked) -split ',')
        [void](Start-TestBatch @{} @() 1 @{} '' { Set-Day $three $left })
        Went | Should Be '九组19 十组20 八组28 九组29 十组30 八组108'
    }
    It '中间一个没发送成功，人工确认后：后面的顺序不变' {
        [void](Start-TestBatch @{ send = @($false, $true) } @('Yes') 1 @{} '' { Set-Day $three @('八组8', '八组18', '九组9', '十组10') })
        Went | Should Be '八组8 九组9 十组10 八组18'
    }
    It '只勾一个组：和以前一样' { [void](Start-TestBatch @{} @() 1 @{} '' { Set-Day $three @('九组9', '九组19', '九组29') }); Went | Should Be '九组9 九组19 九组29' }
    It '组那一行自己不算一个单' { [void](Start-TestBatch @{} @() 1 @{} '' { Set-Day $day @('红组3') }); $script:SavedAs | Should Be '1 红组 3' }
    It '红组 1 排完停住，九组 1 还没排：接着排的名字两个组都写，不会把红组 1 认成九组 1' {
        [void](Start-TestBatch @{ send = @($false, $true) } @('Cancel') 1 @{} '' { Set-Day $day @('红组1', '红组3'); $script:Doc = 'untitled.tpf'; $script:Answers = @('Yes', 'Cancel') })
        ($script:OpenDoc.Orders | ForEach-Object { $_.Path }) -join '|' | Should Be 'C:\x\12.26\红组\CBS-1，红组多件-100001'
        Ticked | Should Be '红组3'
        $open = $script:OpenDoc
        [void](Start-TestBatch @{} @('Yes') 1 @{} '' { Set-Day $day @('九组2'); $script:Doc = 'untitled.tpf'; $script:OpenDoc = $open })
        ($script:Asked[0] -like '*之前发送的 红组 1，*名字会写成【1 九组-红组 1、2】*') | Should Be $true
        $script:SavedAs | Should Be '1 九组-红组 1、2'
    }
    It '关掉工具再打开：还记得是哪个组的' {
        function Write-DataFile([string]$name, [string]$text) { [IO.File]::WriteAllText((Join-Path $script:DataDir $name), $text) }
        $script:DataDir = Join-Path $TestDrive 'data2'; New-Item -ItemType Directory -Path $script:DataDir -Force | Out-Null
        $script:OpenDoc = $null; $script:Doc = 'untitled.tpf'; Set-Day $day @('红组2'); Save-OpenDoc @(Get-CheckedRows)
        $script:OpenDoc = $null; Read-OpenDoc
        Get-RowsName @() $true | Should Be '1 红组 2'
        $script:DataDir = ''
    }
    It '核对表：写明是哪个组，跳过的编号按组写' {
        [void](Start-TestBatch @{} @() 1 @{} '' { Set-Day $day @('九组1', '九组3', '红组1', '红组2') })
        $dir = Join-Path (Join-Path (Join-Path $TestDrive '当天打印文件') '核对表') '12.26'
        $t = @(Import-Csv -LiteralPath (Get-ChildItem -LiteralPath $dir -Filter '*九组-红组 1-2、3*' -File -ErrorAction SilentlyContinue | Select-Object -First 1).FullName -Encoding UTF8)
        ($t | ForEach-Object { $_.'组' }) -join ',' | Should Be '九组,九组,红组,红组,'
        $t[-1].'结果' | Should Be '九组 2'
    }
    It '和别的组重复、别的文件夹里又排过：开始前要问' {
        $dup = { Set-Day $day @('红组1'); $f = $script:Folders[3]; $f.LaidKind = 'twin'; $f.LaidTwin = $script:Folders[0].Path; $f.LaidText = '「九组」里也有一份，别的文件夹排过：1 八组 1'; $f.LaidMark = @{ Kind = 'again' } }
        Start-TestBatch @{} @('Cancel') 1 @{} '' $dup | Should Be ''
        ($script:Asked[0] -like '*之前排过*别的文件夹排过：1 八组 1*') | Should Be $true
    }
}

# The whole batch as Main.ps1 runs it, with a stand-in window and a scripted person answering the questions.
. (Join-Path $PSScriptRoot '..\src\TitleParse.ps1')
. (Join-Path $PSScriptRoot '..\src\Scan.ps1')
. (Join-Path $PSScriptRoot '..\src\DtpNames.ps1')
. (Join-Path $PSScriptRoot '..\src\Steps.ps1')

# Only the functions of Main.ps1, without opening its window.
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '..\src\Main.ps1'), [ref]$null, [ref]$null)
foreach ($n in 'Get-CheckedRows', 'Start-Batch', 'Export-Report', 'Get-ReportFolder') {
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
function Set-Progress { }; function Show-Mini { }; function Update-SuggestedName { }; function Update-Summary { }
function Get-SentLog { return @{} }; function Add-SentLog($p) { $script:Did += "记录$(Split-Path -Leaf $p)" }
function Get-DtpDocName { return '' }; function Get-DayFolder { return (Join-Path (Join-Path $TestDrive '当天打印文件') '12.26') }
function Confirm-PrintFolder { return $true }
function Test-OcrLanguage { return $script:Lang }
function Set-LayoutBaseline { }; function Save-LayoutSettings { }; function Write-RunLog { }
function Test-StopRequested { return $false }
function Read-LayoutTitle { return @{ Images = 0; Exact = $true; Text = '' } }
function Start-Sleep { }
function Save-DtpDocument($p) { $script:Did += '存tpf' }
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

function Start-TestBatch([hashtable]$fail, [string[]]$answers, [int]$folders = 2) {
    $script:Fail = $fail; $script:Answers = $answers; $script:Asked = @(); $script:Did = @(); $script:Lang = @('zh-Hans-CN')
    $script:Folders = @(1..$folders | ForEach-Object { [PSCustomObject]@{ Name = "GOFO-$_"; Path = "C:/x/$_"; Number = $_; PsdCount = 100; PsdFiles = @(); Status = 'ok'; Leftover = @(); MissingPsd = @() } })
    $script:GroupDir = Join-Path $TestDrive '八组'
    New-Item -ItemType Directory -Path $script:GroupDir -Force | Out-Null
    $rows = @($script:Folders | ForEach-Object { @{ Tag = $_; Cells = @{ pick = @{ Value = $true }; result = @{ Value = '' } } } })
    $script:grid = @{ Rows = $rows; ReadOnly = $false }
    foreach ($n in 'btnStart', 'btnPick', 'btnRefresh', 'btnStop', 'lblStatus') { Set-Variable -Scope Script -Name $n -Value @{ Enabled = $true; Text = ''; ForeColor = '' } }
    $script:txtName = @{ Text = '1 test' }; $script:chkTpf = @{ Checked = $true }; $script:chkPrn = @{ Checked = $true }
    $script:cmbMethod = @{ SelectedIndex = 0 }
    $script:form = New-Object PSObject -Property @{ WindowState = '' }; $script:form | Add-Member ScriptMethod Activate { }
    $script:mini = New-Object PSObject; $script:mini | Add-Member ScriptMethod Hide { }
    Start-Batch
    return ($script:Did -join ' ')
}
if (-not ('System.Windows.Forms.Application' -as [type])) {
    try { Add-Type -AssemblyName System.Windows.Forms } catch { Add-Type 'namespace System.Windows.Forms { public static class Application { public static void DoEvents() { } } }' }
}

Describe '整批：停住以后怎么接着排' {
    $one = '放 发送 清空 记录1'; $two = '放 发送 清空 记录2'; $save = '存tpf 出prn'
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
    It '打印文件夹没定下来：不开始排版' {
        Mock Confirm-PrintFolder { $false }
        Start-TestBatch @{} @() | Should Be ''
    }
    It '核对表存不进去：最后说出来' {
        Mock Export-Report { throw '磁盘满了' }
        Start-TestBatch @{} @() | Out-Null
        ($script:Asked[-1] -like '*核对表没存成*磁盘满了*') | Should Be $true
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
    It '发送认不出，人工发送后只清空，不会重复发送' { Start-TestBatch @{ send = @($true) } @('Yes') | Should Be "放 清空 记录1 $two $save" }
    It '等不到成功，人工确认后不会重复发送' { Start-TestBatch @{ success = @($true) } @('Yes') | Should Be "$one $two $save" }
    It '清空认不出红叉，重试后继续' { Start-TestBatch @{ clear = @($true) } @('Retry') | Should Be "$one $two $save" }
    It '拖放没成功，人工拖进去后继续' { Start-TestBatch @{ drop = @($true) } @('Yes') | Should Be "发送 清空 记录1 $two $save" }
    It '中途取消：前面排好的有记录，不自动存文件' { Start-TestBatch @{ send = @($false, $true) } @('Cancel') | Should Be "$one 放" }
    It 'Windows 没有中文识别：开始前就说明怎么装' {
        Mock Test-OcrLanguage { @('en-US') }
        Start-TestBatch @{} @() | Should Be ''
        ($script:Asked[0] -like '*中文*') | Should Be $true
    }
}

# The steps for one folder, and what the person can choose when a step stops. Needs Driver.ps1 first;
# Set-RowResult (shows the state of a row) and Add-SentLog (remembers a sent folder) come from Main.ps1.

# Runs one folder from step $startStep. Returns the index of the step that failed, or -1 when done.
function Invoke-FolderSteps($row, [int]$startStep) {
    $f = $row.Tag
    $steps = @(
        @{ Name = '放文件'; Run = { Add-FilesToLayout $f.PsdFiles $f.Path } },
        @{ Name = '核对数量'; Run = {
            $r = Wait-LayoutCount $f.PsdCount
            $f | Add-Member -NotePropertyName MtImages -NotePropertyValue $r.Images -Force
            $f | Add-Member -NotePropertyName MtCopies -NotePropertyValue $r.Copies -Force
            $seen = "（识别到：'$($r.Text)'）" + $(if ($r.Picture) { "`n标题栏的图在桌面：$($r.Picture)" } else { '' })
            if ($r.State -eq 'unclear') {
                $script:CountUnclear = $true
                throw "没读清蒙泰标题栏上的数字，不代表数量不对。$seen"
            }
            if ($r.State -ne 'match') { throw "蒙泰显示 总图片数:$($r.Images)，文件夹里 PSD 是 $($f.PsdCount) 个。$seen" }
        } },
        @{ Name = '发送'; Run = { Send-Layout } },
        @{ Name = '等排版成功'; Run = { if (-not (Wait-LayoutSuccess)) { throw '30 秒内标题栏没有出现"成功"。' } } },
        @{ Name = '清空列表'; Run = { Clear-LayoutList } }
    )
    if ($startStep -eq 0) {
        $f | Add-Member -NotePropertyName MtImages -NotePropertyValue $null -Force
        $f | Add-Member -NotePropertyName MtCopies -NotePropertyValue $null -Force
        $f | Add-Member -NotePropertyName SentNow -NotePropertyValue $false -Force
    }
    for ($s = $startStep; $s -lt $steps.Count; $s++) {
        $script:CountUnclear = $false
        # Laid out (seen by the program or by the person): written down now, not after the list is cleared, so a stop
        # or a crash from here on does not lead to the same folder being laid out again.
        if ($s -eq 4 -and -not $f.SentNow) {
            $f.SentNow = $true
            try { Add-SentLog $f.Path } catch { $script:SentLogError = $_.Exception.Message; Write-RunLog "没记下 $($f.Name)：$($script:SentLogError)" }
        }
        Set-RowResult $row ("进行中：" + $steps[$s].Name)
        try { & $steps[$s].Run }
        catch {
            $script:LastError = $_.Exception.Message
            $script:LastStepName = $steps[$s].Name
            Write-RunLog "停在 $($f.Name) 的 $($steps[$s].Name)：$($script:LastError)"
            return $s
        }
    }
    return -1
}

# What to ask after a failed step. Text: the question; Buttons: message box buttons; Yes/No/Retry: the step to go on with.
# "Yes" always means the person did or checked that step with their own eyes, so one bad look never costs the batch.
function Get-StepQuestion([int]$failed, $folder) {
    $n = $folder.PsdCount
    switch ($failed) {
        0 { return @{ Buttons = 'YesNoCancel'; Yes = 1; No = 0; Text = "【是】我已经手动把这个文件夹拖进排版列表了，继续核对数量；`n【否】再放一次（列表要先是空的）；`n【取消】停止。" } }
        1 { if ($script:CountUnclear) { return @{ Buttons = 'YesNoCancel'; Yes = 2; No = 1; Confirmed = $true; Text = "文件夹里 PSD 是 $n 个。请看蒙泰排版窗口标题栏的【总图片数】（挡住了就把这个窗口挪开）：`n【是】蒙泰也是 $n，继续发送；`n【否】再读一次；`n【取消】停止。" } } }
        2 { return @{ Buttons = 'YesNoCancel'; Yes = 4; No = 2; Text = "【是】我已经手动点了发送，而且看到排版成功，继续清空列表；`n【否】还没发送，让程序再试一次；`n【取消】停止。" } }
        3 { return @{ Buttons = 'YesNoCancel'; Yes = 4; No = 2; Text = "请看一下蒙泰：`n【是】已经排版成功了，继续清空列表；`n【否】没成功，重新点发送；`n【取消】停止。" } }
        4 { return @{ Buttons = 'RetryCancel'; Retry = 4; Text = "可以在蒙泰里手动清空列表，再点【重试】接着排；点【取消】停止。" } }
    }
    return @{ Buttons = 'RetryCancel'; Retry = $failed; Text = "处理好以后点【重试】从这一步继续，点【取消】停止。" }
}

# A corner of the screen for the small progress window that does not touch the upper part of the layout window
# (title, buttons, settings, first rows) or the path of the drag. $null when there is none.
function Get-MiniSpot([System.Drawing.Rectangle]$screen, [System.Drawing.Rectangle]$layout, [System.Drawing.Size]$size, [double]$scale) {
    $left = $screen.Left + 12; $right = $screen.Right - $size.Width - 12
    $top = $screen.Top + 12; $bottom = $screen.Bottom - $size.Height - 12
    $used = New-Object System.Drawing.Rectangle $layout.X, $layout.Y, $layout.Width, ([int][Math]::Min($layout.Height, 530 * $scale))
    $dragX = $layout.X + [int](400 * $scale)
    $drag = New-Object System.Drawing.Rectangle $dragX, $layout.Y, ([Math]::Max(1, $layout.Right - $dragX)), $layout.Height
    $spots = @(@($left, $bottom), @($left, $top), @($right, $bottom), @($right, $top))
    foreach ($whole in $true, $false) {   # best not over the layout window at all, else only over its unused part
        foreach ($p in $spots) {
            $r = New-Object System.Drawing.Rectangle $p[0], $p[1], $size.Width, $size.Height
            $hit = $(if ($whole) { $r.IntersectsWith($layout) } else { $r.IntersectsWith($used) -or $r.IntersectsWith($drag) })
            if (-not $hit) { return (New-Object System.Drawing.Point $p[0], $p[1]) }
        }
    }
    return $null
}

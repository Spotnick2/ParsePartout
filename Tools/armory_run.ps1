<#
armory_run.ps1 - What the scheduled task "Parse Partout Armory" runs (#36, docs/ARMORY.md
section 3). `armory_pack.py install` copies it to %LOCALAPPDATA%\ParsePartoutArmory\app\run.ps1,
beside the installed armory_pack.py, and the task calls it with Python's absolute path.

It runs `armory_pack.py run` and passes its exit code back. When the run fails, a Windows
notification shows the day's log's last line (the log is in ..\log).
#>
param([Parameter(Mandatory)][string]$Python)

$app = $PSScriptRoot
& $Python (Join-Path $app 'armory_pack.py') run
$code = $LASTEXITCODE

if ($code -ne 0) {
    $why = "exit code $code"
    $log = Get-ChildItem -Path (Join-Path (Split-Path $app -Parent) 'log') -Filter '*.log' -ErrorAction SilentlyContinue |
        Sort-Object Name | Select-Object -Last 1
    if ($log) {
        $last = Get-Content -LiteralPath $log.FullName -Tail 1 -ErrorAction SilentlyContinue
        if ($last) { $why = $last }
    }
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        $n = New-Object System.Windows.Forms.NotifyIcon
        $n.Icon = [System.Drawing.SystemIcons]::Warning
        $n.Visible = $true
        $n.ShowBalloonTip(30000, 'Parse Partout Armory', $why, [System.Windows.Forms.ToolTipIcon]::Warning)
        Start-Sleep -Seconds 15
        $n.Dispose()
    } catch {
        # No notification: the log, `armory_pack.py status` and the in-game footer still tell.
    }
}
exit $code

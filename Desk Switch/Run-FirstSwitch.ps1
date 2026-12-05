# Runs the installer's first switch to Clear with a time cap so Install.vbs can't hang forever.
# Exit codes: the switch's own code, or 124 when it is still running past the cap (it is left running).
param([int]$TimeoutSeconds = 30)
$engine = Join-Path $PSScriptRoot 'Switch-Desk.ps1'
$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$args2 = "-NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$engine`" -Profile `"Clear`""
try {
    $p = Start-Process -FilePath $psExe -ArgumentList $args2 -WindowStyle Hidden -PassThru
    $null = $p.Handle   # keep the handle so ExitCode is readable after exit
    if (-not $p.WaitForExit($TimeoutSeconds * 1000)) {
        # Do NOT stop it: killing mid-move can leave desktop files half moved. Let it finish on its own.
        try { Add-Content -LiteralPath (Join-Path $PSScriptRoot 'switch.log') -Value ("{0} INSTALL-SLOW first switch to Clear still running after {1}s; left running" -f (Get-Date -Format s), $TimeoutSeconds) } catch {}
        exit 124
    }
    $p.WaitForExit()
    exit $p.ExitCode
}
catch { exit 1 }

if (!([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Requesting admin rights..."
    try {
        # -NoExit keeps the elevated window open after the restore so its logs stay visible
        Start-Process (Get-Process -Id $PID).Path -Verb RunAs -WorkingDirectory $PSScriptRoot -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`"" | Out-Null
    } catch {
        throw "Admin rights were declined, operation aborted."
    }
    exit
}

& (Join-Path $PSScriptRoot "setup-dev-drive.ps1")
& (Join-Path $PSScriptRoot "install-base.ps1")
& (Join-Path $PSScriptRoot "install-k8s.ps1")
& (Join-Path $PSScriptRoot "install-jetbrains.ps1")

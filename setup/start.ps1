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

wsl --status > $null 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "WSL is not installed yet. Installing WSL without a distribution..."
    wsl --install --no-distribution
}
Write-Host "Updating WSL..."
wsl --update

Write-Host "Installing software..."

& (Join-Path $PSScriptRoot "install-base.ps1")
& (Join-Path $PSScriptRoot "install-k8s.ps1")
& (Join-Path $PSScriptRoot "install-jetbrains.ps1")

Write-Host "Software installation finished."
Write-Host "Don't forget to create your WSL distribution and user (see the 'Install WSL2' section of the README)."

if (Test-Path -LiteralPath 'D:\' -PathType Container) {
    & (Join-Path $PSScriptRoot "setup-dev-drive.ps1")
} else {
    Write-Host "The Dev Drive D:\ does not exist yet."
    Write-Host "Create it by following the 'Setup a dev drive D:\' section of the README, then run `setup-dev-drive.ps1`."
}

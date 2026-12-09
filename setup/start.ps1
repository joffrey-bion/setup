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

wsl --status > $null 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "WSL is not installed yet. Installing WSL without a distribution..."
    wsl --install --no-distribution
}
Write-Host "Updating WSL..."
wsl --update

Write-Host "Installing software..."

# Make sure hashes are up-to-date
winget source update

& (Join-Path $PSScriptRoot "install-base.ps1")
& (Join-Path $PSScriptRoot "install-k8s.ps1")
& (Join-Path $PSScriptRoot "install-jetbrains.ps1")

Write-Host "Software installation finished."
Write-Host "Don't forget to create your WSL distribution and user (see the 'Install a WSL distro' section of the README)."

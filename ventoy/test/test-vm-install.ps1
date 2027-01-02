<#
.SYNOPSIS
Tests the Ventoy drive setup and the unattended Windows installation in a local Hyper-V VM.

.DESCRIPTION
End-to-end test of the bootable drive without physical hardware: creates (or recreates)
the test VM (create-test-vm.ps1), sets up a virtual Ventoy disk by running create-usb.ps1
on a mounted VHDX (create-test-boot-disk.ps1), attaches the Ventoy disk to the VM, then
starts the VM and opens its console.

The VM is created before the Ventoy disk: on a re-run, the previous test VM is often still
running and holds a lock on the Ventoy disk image, so it must be stopped and removed first.
The VM's disk image is preserved across runs, so a Windows installation it contains is
reused; the Ventoy disk is created on the first run and updated afterwards.

Requires administrator privileges, and asks for elevation when not already elevated.

.EXAMPLE
PS> .\test-vm-install.ps1

.EXAMPLE
PS> .\test-vm-install.ps1 -VmName WindowsSetupTest -VirtualDisksDir D:\VirtualDisks
#>
[CmdletBinding()]
param(
    # Name of the test VM.
    [string]$VmName = 'WindowsSetupTest',

    # Folder where the Ventoy test disk image (ventoy.vhdx) and the VM's disk image (vm.vhdx) are stored.
    [string]$VirtualDisksDir = 'D:\VirtualDisks',

    # Internal: keep the window open at the end (set when the script relaunches itself elevated).
    [switch]$Pause
)

$ErrorActionPreference = 'Stop'

# Resolve user-provided paths before the possible relaunch below: the elevated instance starts in
# a different working directory, where relative paths would no longer resolve.
$VirtualDisksDir = $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($VirtualDisksDir)

function Test-IsAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    [Security.Principal.WindowsPrincipal]::new($identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-IsAdmin)) {
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    $arguments += " -VmName `"$VmName`""
    $arguments += " -VirtualDisksDir `"$VirtualDisksDir`""
    if (-not $Pause) { $arguments += ' -Pause' }
    Write-Host 'Administrator privileges are required: approving the UAC prompt continues the test in a new window.'
    $hostExe = (Get-Process -Id $PID).Path
    if (-not $hostExe) { $hostExe = 'powershell.exe' }
    try {
        $elevated = Start-Process -FilePath $hostExe -ArgumentList $arguments -Verb RunAs -PassThru -Wait
        exit $elevated.ExitCode
    } catch {
        throw 'Elevation was canceled. Run this script again from an elevated PowerShell to retry.'
    }
}

$ventoyDiskImagePath = Join-Path $VirtualDisksDir 'ventoy.vhdx'
$vmDiskImagePath = Join-Path $VirtualDisksDir 'vm.vhdx'

try {
    # We need to ensure old VMs are cleaned up before updating the ventoy disk, because we need to mount the ventoy
    # disk to update it, and a leftover VM might still hold the disk image.
    Write-Host "Creating or updating the test VM $VmName..."
    & (Join-Path $PSScriptRoot 'create-test-vm.ps1') -VmName $VmName -VhdPath $vmDiskImagePath -SizeBytes 1TB
    if ($LASTEXITCODE -ne 0) { throw 'Creating or updating the test VM failed (see the messages above).' }

    Write-Host "Creating or updating the Ventoy disk at $ventoyDiskImagePath..."
    & (Join-Path $PSScriptRoot 'create-test-boot-disk.ps1') -VhdPath $ventoyDiskImagePath
    if ($LASTEXITCODE -ne 0) { throw 'Creating or updating the Ventoy disk failed (see the messages above).' }

    Write-Host "Mounting the Ventoy drive onto VM $VmName..."
    Add-VMHardDiskDrive -VMName $VmName -Path $ventoyDiskImagePath

    Write-Host "Starting VM $VmName..."
    Start-VM -Name $VmName
    vmconnect.exe localhost $VmName

    if ($Pause) { Read-Host 'Press Enter to close this window' | Out-Null }
    exit 0
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    if ($Pause) { Read-Host 'Press Enter to close this window' | Out-Null }
    exit 1
}

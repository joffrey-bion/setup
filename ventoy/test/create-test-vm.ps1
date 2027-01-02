<#
.SYNOPSIS
Creates a Generation 2 Hyper-V VM for testing a bootable drive.

.DESCRIPTION
Creates the VM's disk image at -VhdPath when missing, removes any existing VM with the same
name, and creates the VM configured for a Windows installation test: Secure Boot disabled
(to avoid Ventoy issues), 4 virtual processors, and a virtual TPM. The bootable test drive
is not attached here: the caller attaches it to the VM once it has been set up.

The VM's disk image is preserved across runs, so a Windows installation it contains is
reused even though the VM itself is recreated.

Requires administrator privileges.

.EXAMPLE
PS> .\create-test-vm.ps1 -VmName WindowsSetupTest -VhdPath D:\VirtualDisks\vm.vhdx -SizeBytes 1TB
#>
[CmdletBinding()]
param(
    # Name of the VM to create.
    [Parameter(Mandatory)]
    [string]$VmName,

    # Path of the VM's disk image, created when missing.
    [Parameter(Mandatory)]
    [string]$VhdPath,

    # Size of the VM's disk image, only used when the file is created.
    # The VHDX file doesn't actually take up that space in -Dynamic mode.
    [Parameter(Mandatory)]
    [long]$SizeBytes
)

$ErrorActionPreference = 'Stop'

try {
    New-Item -ItemType Directory -Force (Split-Path $VhdPath) | Out-Null

    if (Test-Path $VhdPath) {
        Write-Host "Using the existing VM disk image at $VhdPath."
    } else {
        Write-Host "Creating new VM disk image at $VhdPath..."
        New-VHD -Path $VhdPath -SizeBytes $SizeBytes -Dynamic
    }

    $existingVm = Get-VM -Name $VmName -ErrorAction SilentlyContinue
    if ($existingVm) {
        Write-Host "Removing the existing VM $VmName..."
        if ($existingVm.State -ne 'Off') { Stop-VM -Name $VmName -TurnOff -Force }
        Remove-VM -Name $VmName -Force
    }

    Write-Host "Creating new VM '$VmName'..."
    New-VM -Name $VmName -Generation 2 -MemoryStartupBytes 8GB -VHDPath $VhdPath

    # We disable Secure Boot to avoid Ventoy issues
    Set-VMFirmware -VMName $VmName -EnableSecureBoot Off

    # Windows requires at least 2 cores
    Set-VMProcessor -VMName $VmName -Count 4

    # Enable virtual TPM (required for Windows install)
    Set-VMKeyProtector -VMName $VmName -NewLocalKeyProtector
    Enable-VMTPM -VMName $VmName

    # Give the VM a network connection
    Connect-VMNetworkAdapter -VMName $vmName -SwitchName "Default Switch"

    Write-Host "VM '$VmName' is ready." -ForegroundColor Green
    exit 0
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

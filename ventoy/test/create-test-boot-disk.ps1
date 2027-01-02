<#
.SYNOPSIS
Sets up a VHDX disk image as a Ventoy drive, for testing the bootable drive in a VM.

.DESCRIPTION
Creates the VHDX file at -VhdPath when missing, mounts it, and runs create-usb.ps1 on the
mounted disk with -NoUsbCheck. When the image already contains a Ventoy installation,
create-usb.ps1 updates it instead of reinstalling. The image is dismounted again at the
end, ready to be attached to a VM.

Requires administrator privileges.

.EXAMPLE
PS> .\create-test-boot-disk.ps1 -VhdPath D:\VirtualDisks\ventoy.vhdx
#>
[CmdletBinding()]
param(
    # Path of the VHDX file to create (when missing) and set up as a Ventoy drive.
    [Parameter(Mandatory)]
    [string]$VhdPath,

    # Size of the virtual disk, only used when the file is created.
    [long]$SizeBytes = 32GB
)

$ErrorActionPreference = 'Stop'

# The Ventoy CLI has no option to prevent Windows from opening an Explorer window for every
# volume that appears while the disk is being set up (the mounted image, freshly formatted
# partitions, letters being assigned...). These two functions work around that by turning
# AutoPlay off for the duration of the script (restoring the previous state afterwards, even
# on failure). This also covers the create-usb.ps1 run: it suppresses and restores the same
# values on top of ours, and nested save/restore composes correctly.
function Disable-AutoPlay {
    $policies = @(
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer'; Name = 'NoDriveTypeAutoRun'; Off = 255 },
        @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers'; Name = 'DisableAutoplay'; Off = 1 }
    )
    foreach ($policy in $policies) {
        $existing = Get-ItemProperty -Path $policy.Path -Name $policy.Name -ErrorAction SilentlyContinue
        [pscustomobject]@{
            Path  = $policy.Path
            Name  = $policy.Name
            Value = if ($existing) { $existing.($policy.Name) } else { $null }
        }
        if (-not (Test-Path $policy.Path)) { New-Item -Path $policy.Path -Force | Out-Null }
        New-ItemProperty -Path $policy.Path -Name $policy.Name -Value $policy.Off -PropertyType DWord -Force | Out-Null
    }
}

function Restore-AutoPlay {
    param([pscustomobject[]]$Saved)
    foreach ($entry in $Saved) {
        if ($null -ne $entry.Value) {
            Set-ItemProperty -Path $entry.Path -Name $entry.Name -Value $entry.Value
        } else {
            Remove-ItemProperty -Path $entry.Path -Name $entry.Name -ErrorAction SilentlyContinue
        }
    }
}

$autoplayState = $null
try {
    $autoplayState = Disable-AutoPlay

    New-Item -ItemType Directory -Force (Split-Path $VhdPath) | Out-Null

    if (Test-Path $VhdPath) {
        Write-Host "Using the existing disk image at $VhdPath."
    } else {
        New-VHD -Path $VhdPath -SizeBytes $SizeBytes -Dynamic
    }

    if (-not (Get-VHD -Path $VhdPath).Attached) {
        Mount-VHD -Path $VhdPath
    }

    $disk = Get-DiskImage -ImagePath $VhdPath | Get-Disk
    try {
        & (Join-Path $PSScriptRoot '..\create-usb.ps1') -DiskNumber $disk.Number -NoUsbCheck
        if ($LASTEXITCODE -ne 0) { throw 'Setting up the Ventoy test disk failed (see the messages above).' }
    } finally {
        # The image must be dismounted before it can be attached to a VM.
        Dismount-VHD -Path $VhdPath
    }
    exit 0
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
} finally {
    if ($autoplayState) { Restore-AutoPlay $autoplayState }
}

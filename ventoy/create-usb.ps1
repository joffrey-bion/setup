<#
.SYNOPSIS
Downloads Ventoy and sets up a bootable Ventoy USB drive with this repository's configuration.

.DESCRIPTION
Automates the steps of how-to-build.md:
- installs Ventoy on the selected USB drive, or updates it when Ventoy is already installed
  (ventoy.ps1, which downloads the Ventoy release package from GitHub when missing)
- prepares the usb-overlay folder: generates the unattended answer file, downloads the Windows 11 ISOs
  into usb-overlay\ISO\Windows when missing or outdated, and updates the ISO paths in ventoy.json
  (prepare-usb-overlay.ps1)
- copies the usb-overlay configuration (ventoy.json, theme, unattended scripts, ISOs) to the drive
- copies mmx64.efi from the VTOYEFI partition to /ISO/Tools/MokManager.efi
- checks that all the files referenced by ventoy.json are present on the drive

A full install erases everything on the selected drive, and asks for confirmation first.
AutoPlay is temporarily disabled while the script runs, so that Windows doesn't open an
Explorer window for the volumes appearing on the drive.
Requires administrator privileges, and asks for elevation when not already elevated.

.EXAMPLE
PS> .\create-usb.ps1
#>
[CmdletBinding()]
param(
    # Number of the disk to set up, as shown by Get-Disk (0 is a valid number). If omitted, disks are listed for interactive selection (all of them with -NoUsbCheck, USB ones otherwise).
    [int]$DiskNumber = -1,

    # Ventoy version to download, e.g. '1.1.19'. Defaults to the latest GitHub release. Passed to ventoy.ps1.
    [string]$VentoyVersion,

    # Folder where the Ventoy release zip and its extracted files are cached.
    # Passed to ventoy.ps1, which defaults to the '.ventoy' folder next to it.
    [string]$VentoyCache,

    # Force a full Ventoy install even if the drive already contains one (erases the whole drive).
    [switch]$Install,

    # Force a Ventoy update instead of an install. The files already on the drive are preserved.
    [switch]$Update,

    # Allow setting up a non-USB disk (e.g. a disk passed through to a VM for testing). When no -DiskNumber is given, all disks are listed for interactive selection instead of only USB ones.
    [switch]$NoUsbCheck,

    # Internal: keep the window open at the end (set when the script relaunches itself elevated).
    [switch]$Pause
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

if ($Install -and $Update) {
    throw 'Options -Install and -Update are mutually exclusive.'
}
# Resolve user-provided paths before the possible relaunch below: the elevated instance starts in
# a different working directory, where relative paths would no longer resolve.
if ($VentoyCache) {
    $VentoyCache = $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($VentoyCache)
}

function Test-IsAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    [Security.Principal.WindowsPrincipal]::new($identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-IsAdmin)) {
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($DiskNumber -ge 0) { $arguments += " -DiskNumber $DiskNumber" }
    if ($VentoyVersion) { $arguments += " -VentoyVersion `"$VentoyVersion`"" }
    if ($VentoyCache) { $arguments += " -VentoyCache `"$VentoyCache`"" }
    if ($Install) { $arguments += ' -Install' }
    if ($Update) { $arguments += ' -Update' }
    if ($NoUsbCheck) { $arguments += ' -NoUsbCheck' }
    if (-not $Pause) { $arguments += ' -Pause' }
    Write-Host 'Administrator privileges are required: approving the UAC prompt continues the setup in a new window.'
    $hostExe = (Get-Process -Id $PID).Path
    if (-not $hostExe) { $hostExe = 'powershell.exe' }
    try {
        $elevated = Start-Process -FilePath $hostExe -ArgumentList $arguments -Verb RunAs -PassThru -Wait
        exit $elevated.ExitCode
    } catch {
        throw 'Elevation was canceled. Run this script again from an elevated PowerShell to retry.'
    }
}

function Get-FreeDriveLetter {
    $usedLetters = [System.IO.DriveInfo]::GetDrives() | ForEach-Object { [char]$_.Name[0] }
    foreach ($code in 90..65) {
        if ($usedLetters -notcontains [char]$code) { return [char]$code }
    }
    throw 'No free drive letters are available.'
}

# The Ventoy CLI has no option to prevent Windows from opening an Explorer window for every
# volume that appears while the drive is being set up (freshly formatted partitions, letters
# being assigned...). These two functions work around that by turning AutoPlay off for the
# duration of the script (restoring the previous state afterwards, even on failure).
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

function Test-DiskIsVentoy {
    param([int]$Number)
    # A Ventoy disk is always [data partition][32MB VTOYEFI boot partition], and the data partition is
    # labeled 'Ventoy'. The size check alone is not enough: e.g. a Windows install media has a small
    # boot partition too, and so does any EFI system disk.
    $partitions = @(Get-Partition -DiskNumber $Number -ErrorAction SilentlyContinue | Sort-Object Offset)
    if ($partitions.Count -ne 2) { return $false }
    if ($partitions[1].Size -gt 40MB) { return $false }
    if ($partitions[0].DriveLetter) {
        $volume = Get-Volume -DriveLetter $partitions[0].DriveLetter -ErrorAction SilentlyContinue
        return ($volume.FileSystemLabel -eq 'Ventoy')
    }
    return $true
}

function Select-TargetDisk {
    param([int]$Number = -1, [switch]$AllowNonUsb)
    $includeNonUsb = [bool]$AllowNonUsb

    if ($Number -ge 0) {
        $disk = Get-Disk -Number $Number -ErrorAction SilentlyContinue
        if (-not $disk) { throw "No disk with number $Number was found." }
        if (-not $AllowNonUsb -and $disk.BusType -ne 'USB') {
            throw "Disk $Number ($($disk.FriendlyName)) is not a USB disk (bus type: $($disk.BusType)). Use -NoUsbCheck to target it anyway."
        }
    } else {
        $candidates = @(Get-Disk | Where-Object { $_.BusType -eq 'USB' -or $includeNonUsb })
        if ($candidates.Count -eq 0 -and -not $includeNonUsb) {
            $wantsNonUsb = Read-Host 'No USB disk was found. Do you want to set up a non-USB disk instead? (y/N)'
            if ($wantsNonUsb -notmatch '^[yY]') { throw 'No USB disk was found. Plug one in and retry.' }
            $includeNonUsb = $true
            $candidates = @(Get-Disk)
        }
        if ($candidates.Count -eq 0) { throw 'No disk was found.' }
        Write-Host "$(if ($includeNonUsb) { 'Disks:' } else { 'USB disks:' })"
        foreach ($candidate in $candidates) {
            $letters = (Get-Partition -DiskNumber $candidate.Number -ErrorAction SilentlyContinue |
                Where-Object DriveLetter | ForEach-Object { "$($_.DriveLetter):" }) -join ', '
            if (-not $letters) { $letters = 'no volumes' }
            $ventoyNote = if (Test-DiskIsVentoy -Number $candidate.Number) { ' [Ventoy detected]' } else { '' }
            $busNote = if (-not $includeNonUsb) { '' }
                elseif ($candidate.BusType -eq 'USB') { ' [USB]' }
                else { " [Type: $($candidate.BusType)]" }
            Write-Host ("  Disk {0}: {1} ({2:N1} GB) - {3}{4}{5}" -f $candidate.Number, $candidate.FriendlyName, ($candidate.Size / 1GB), $letters, $ventoyNote, $busNote)
        }
        $prompt = 'Enter the number of the disk to set up'
        # Never offer a non-USB disk as the Enter default: it must be picked explicitly.
        $defaultCandidate = if ($candidates.Count -eq 1 -and $candidates[0].BusType -eq 'USB') { $candidates[0] } else { $null }
        if ($defaultCandidate) { $prompt += " (Enter = $($defaultCandidate.Number))" }
        $answer = Read-Host $prompt
        if (-not $answer -and $defaultCandidate) { $answer = "$($defaultCandidate.Number)" }
        if (-not $answer) { throw 'No disk was selected.' }
        $disk = $candidates | Where-Object { "$($_.Number)" -eq $answer }
        if (-not $disk) { throw "No disk with number '$answer'." }
    }

    $systemDiskNumber = (Get-Partition -DriveLetter $env:SystemDrive[0]).DiskNumber
    if ($disk.Number -eq $systemDiskNumber) { throw "Refusing to set up the system disk (disk $systemDiskNumber)." }
    return $disk
}

function Confirm-DiskOperation {
    param([pscustomobject]$Disk, [string]$Operation)
    $description = "disk $($Disk.Number): $($Disk.FriendlyName) ($([math]::Round($Disk.Size / 1GB, 1)) GB)"
    if ($Operation -eq 'Install') {
        Write-Host "WARNING: everything on $description will be ERASED!" -ForegroundColor Yellow
        Write-Host 'Ventoy will be installed with Secure Boot support.'
        $answer = Read-Host "Type 'yes' to confirm the disk wipe"
        if (-not $answer -or $answer.ToLower() -ne 'yes') { throw 'Aborted: nothing was written.' }
    } else {
        Read-Host "About to update Ventoy on $description. The files on the drive will be preserved. Press Enter to continue" | Out-Null
    }
}

function Get-VentoyDataPartition {
    param([int]$DiskNumber)
    $partitions = @()
    for ($attempt = 0; $attempt -lt 30 -and $partitions.Count -eq 0; $attempt++) {
        $partitions = @(Get-Partition -DiskNumber $DiskNumber -ErrorAction SilentlyContinue)
        if ($partitions.Count -eq 0) { Start-Sleep -Milliseconds 500 }
    }
    if ($partitions.Count -eq 0) { throw "No partitions were found on disk $DiskNumber after the Ventoy operation." }
    $dataPartition = $partitions | Sort-Object Size -Descending | Select-Object -First 1
    if (-not $dataPartition.DriveLetter) {
        $letter = Get-FreeDriveLetter
        Set-Partition -DiskNumber $DiskNumber -PartitionNumber $dataPartition.PartitionNumber -NewDriveLetter $letter
        $dataPartition = Get-Partition -DiskNumber $DiskNumber -PartitionNumber $dataPartition.PartitionNumber
    }
    return $dataPartition
}

function Copy-MokManagerToUsb {
    param([int]$DiskNumber, [int]$DataPartitionNumber, [string]$TargetDir)
    $efiPartition = Get-Partition -DiskNumber $DiskNumber |
        Where-Object { $_.PartitionNumber -ne $DataPartitionNumber } |
        Sort-Object Size | Select-Object -First 1
    if (-not $efiPartition) { return $false }
    $letter = Get-FreeDriveLetter
    try {
        Set-Partition -DiskNumber $efiPartition.DiskNumber -PartitionNumber $efiPartition.PartitionNumber -NewDriveLetter $letter
    } catch {
        return $false
    }
    try {
        # Recent Ventoy releases name it mmx64.efi (the shim-standard name); older ones MokManager.efi.
        $source = @("$letter`:\EFI\BOOT\MokManager.efi", "$letter`:\EFI\BOOT\mmx64.efi") |
            Where-Object { Test-Path $_ } | Select-Object -First 1
        if (-not $source) { return $false }
        Copy-Item -Path $source -Destination (Join-Path $TargetDir 'MokManager.efi') -Force
        return $true
    } finally {
        try {
            Remove-PartitionAccessPath -DiskNumber $efiPartition.DiskNumber -PartitionNumber $efiPartition.PartitionNumber -AccessPath "$letter`:\" -ErrorAction Stop
        } catch {
            mountvol "$letter`:\" /D
        }
    }
}

function Get-MissingReferencedFiles {
    param([string]$UsbRoot, [string]$VentoyJsonPath)
    $config = Get-Content -Path $VentoyJsonPath -Raw | ConvertFrom-Json
    $referenced = @()
    $referenced += $config.menu_alias | ForEach-Object { $_.image }
    $referenced += $config.menu_tip.tips | ForEach-Object { $_.image }
    $referenced += $config.auto_install | ForEach-Object { $_.template }
    $referenced += $config.theme.file
    $referenced = $referenced | Where-Object { $_ } | Sort-Object -Unique
    $referenced | Where-Object {
        $relativePath = $_ -replace '^/', ''
        -not (Test-Path (Join-Path $UsbRoot $relativePath))
    }
}

$autoplayState = $null
try {
    $autoplayState = Disable-AutoPlay

    $disk = Select-TargetDisk -Number $DiskNumber -AllowNonUsb:$NoUsbCheck

    $operation = if ($Install) { 'Install' }
        elseif ($Update) { 'Update' }
        elseif (Test-DiskIsVentoy -Number $disk.Number) { 'Update' }
        else { 'Install' }
    if ($operation -eq 'Update' -and -not $Update) {
        Write-Host "Ventoy is already installed on disk $($disk.Number): it will be updated (pass -Install to reinstall from scratch)."
    }
    Confirm-DiskOperation -Disk $disk -Operation $operation

    # ventoy.ps1 downloads the Ventoy release package when missing (using $VentoyCache as cache folder),
    # then invokes the Ventoy CLI on the disk.
    $ventoyArgs = @{ Operation = $operation; DiskNumber = $disk.Number }
    if ($VentoyVersion) { $ventoyArgs.VentoyVersion = $VentoyVersion }
    if ($VentoyCache) { $ventoyArgs.Cache = $VentoyCache }
    if ($NoUsbCheck) { $ventoyArgs.NoUsbCheck = $true }
    & (Join-Path $PSScriptRoot 'ventoy.ps1') @ventoyArgs
    if ($LASTEXITCODE -ne 0) { throw "The Ventoy $operation operation failed (see the messages above)." }

    $dataPartition = Get-VentoyDataPartition -DiskNumber $disk.Number
    $usbRoot = "$($dataPartition.DriveLetter):\"

    $overlayDir = Join-Path $PSScriptRoot 'usb-overlay'
    $ventoyJsonPath = Join-Path $overlayDir 'ventoy\ventoy.json'

    # prepare-usb-overlay.ps1 generates/modifies everything in the overlay folder
    # (answer file, ISO downloads, ventoy.json ISO paths).
    & (Join-Path $PSScriptRoot 'prepare-usb-overlay.ps1') `
        -OverlayDir $overlayDir `
        -WinhanceConfig (Join-Path $PSScriptRoot '..\winhance\config.winhance') `
        -AnswerFileName 'unattended-debloated-wsl-dev-drive.xml'
    $isoFiles = @(Get-ChildItem -Path (Join-Path $overlayDir 'ISO\Windows') -Filter '*.iso' -File)

    # ISOs re-downloaded since the last copy have a newer timestamp, so robocopy alone can't tell they are
    # unchanged: skip by name the ISO files already present on the drive instead of re-copying multi-GB files.
    $driveIsoNames = @(Get-ChildItem -Path (Join-Path $usbRoot 'ISO\Windows') -Filter '*.iso' -File -ErrorAction SilentlyContinue |
        ForEach-Object { $_.Name })
    $skippedIsos = @($isoFiles | Where-Object { $driveIsoNames -contains $_.Name })
    $robocopyArguments = @($overlayDir, $usbRoot, '/E', '/NFL', '/NDL', '/NP')
    if ($skippedIsos.Count -gt 0) {
        Write-Host "Skipping the copy of the $($skippedIsos.Count) ISO file(s) already present on the drive."
        $robocopyArguments += '/XF'
        $robocopyArguments += @($skippedIsos | ForEach-Object { $_.Name })
    }
    Write-Host "Copying the configuration overlay (including the $($isoFiles.Count - $skippedIsos.Count) ISO file(s)) to $usbRoot..."
    robocopy @robocopyArguments
    if ($LASTEXITCODE -gt 7) { throw "Failed to copy the configuration overlay (robocopy exit code $LASTEXITCODE)." }

    $toolsDir = Join-Path $usbRoot 'ISO\Tools'
    New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
    if (Copy-MokManagerToUsb -DiskNumber $disk.Number -DataPartitionNumber $dataPartition.PartitionNumber -TargetDir $toolsDir) {
        Write-Host 'Copied mmx64.efi from the VTOYEFI partition to /ISO/Tools/MokManager.efi.'
    } else {
        Write-Warning "/EFI/BOOT/mmx64.efi was not found in the VTOYEFI partition of disk $($disk.Number). /ISO/Tools/MokManager.efi will be missing (it helps with Secure Boot enrollment on some machines)."
    }

    $missingFiles = @(Get-MissingReferencedFiles -UsbRoot $usbRoot -VentoyJsonPath $ventoyJsonPath)
    if ($missingFiles.Count -gt 0) {
        Write-Warning 'Some files referenced by ventoy.json are missing from the USB drive:'
        foreach ($missingFile in $missingFiles) { Write-Host "  - $missingFile" -ForegroundColor Yellow }
        Write-Host 'Rename the files on the drive (or update ventoy.json in the repository) so they match.' -ForegroundColor Yellow
    } else {
        Write-Host 'All the files referenced by ventoy.json are present on the USB drive.'
    }

    Write-Host ''
    Write-Host "Done! The Ventoy USB drive is ready at $usbRoot" -ForegroundColor Green
    if ($Pause) { Read-Host 'Press Enter to close this window' | Out-Null }
    exit 0
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    if ($Pause) { Read-Host 'Press Enter to close this window' | Out-Null }
    exit 1
} finally {
    if ($autoplayState) { Restore-AutoPlay $autoplayState }
}

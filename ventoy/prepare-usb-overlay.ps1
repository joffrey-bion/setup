<#
.SYNOPSIS
Prepares a USB drive's overlay folder for a Ventoy USB drive.

.DESCRIPTION
Generates or updates everything in the given overlay directory:
- the unattended answer file, generated from the given Winhance config file via the Winhance CLI
  (in the overlay's scripts\ subfolder)
- the Windows 11 ISO images in the overlay's ISO\Windows subfolder, when missing or outdated
  (download-win-ISOs.ps1)
- the ISO image paths in the overlay's ventoy\ventoy.json, so they match the actual ISO file names

No administrator privileges are needed.

.EXAMPLE
PS> .\prepare-usb-overlay.ps1 -OverlayDir .\usb-overlay -WinhanceConfig ..\winhance\config.winhance -AnswerFileName unattended-debloated-wsl-dev-drive.xml
#>
[CmdletBinding()]
param(
    # Directory holding the USB drive's overlay contents (ventoy\ventoy.json, ISO\Windows, scripts\...).
    [Parameter(Mandatory)]
    [string]$OverlayDir,

    # Winhance config file to generate the unattended answer file from.
    [Parameter(Mandatory)]
    [string]$WinhanceConfig,

    # Name of the generated unattended answer file (always created in the overlay's scripts\ subfolder).
    [Parameter(Mandatory)]
    [string]$AnswerFileName
)

$ErrorActionPreference = 'Stop'

function Update-VentoyJson {
    param([string]$VentoyJsonPath, [object[]]$IsoFiles)
    if (@($IsoFiles).Count -eq 0) { return }
    $content = [IO.File]::ReadAllText($VentoyJsonPath)
    $updated = $content
    foreach ($arch in 'x64', 'arm64') {
        $archIsos = @($IsoFiles | Where-Object { $_.Name -match "_$($arch)_" })
        if ($archIsos.Count -gt 1) {
            Write-Warning "More than one $arch ISO was found in the ISO folder: the ISO paths in ventoy.json were not updated for $arch."
            continue
        }
        if ($archIsos.Count -eq 0) { continue }
        $pattern = "/ISO/Windows/[^`"/\s]*_$($arch)_[^`"/\s]*\.iso"
        if (-not [regex]::IsMatch($updated, $pattern)) {
            Write-Warning "No $arch ISO path found in ventoy.json: update the ISO image paths in it manually."
            continue
        }
        $updated = [regex]::Replace($updated, $pattern, "/ISO/Windows/$($archIsos[0].Name)")
    }
    if ($updated -ne $content) {
        [IO.File]::WriteAllText($VentoyJsonPath, $updated, [Text.UTF8Encoding]::new($false))
        Write-Host "Updated the ISO paths in $VentoyJsonPath (remember to commit the change)."
    }
}

$ventoyJsonPath = Join-Path $OverlayDir 'ventoy\ventoy.json'
if (-not (Test-Path $ventoyJsonPath)) { throw "Missing $ventoyJsonPath" }

if (-not (Test-Path $WinhanceConfig)) { throw "Missing $WinhanceConfig" }
$winhanceExe = Join-Path $env:ProgramFiles 'Winhance\Winhance.exe'
if (-not (Test-Path $winhanceExe)) { throw "Winhance was not found at $winhanceExe (install it from https://winhance.net first)." }

Write-Host 'Generating the unattended answer files...'
$answerFilePath = Join-Path $OverlayDir "scripts\$AnswerFileName"
& $winhanceExe --config $WinhanceConfig --generate-autounattend $answerFilePath

# Ventoy requires answer files with variables to be UTF-8 encoded
$answerFile = [IO.File]::ReadAllText($answerFilePath)
[IO.File]::WriteAllText($answerFilePath, $answerFile, [Text.UTF8Encoding]::new($false))
Write-Host "Created $answerFilePath"

Write-Host 'Checking the Windows 11 ISOs (downloading any missing or outdated one)...'
$isoDir = Join-Path $OverlayDir 'ISO\Windows'
& (Join-Path $PSScriptRoot 'download-win-ISOs.ps1') -OutputDir $isoDir
$isoFiles = @(Get-ChildItem -Path $isoDir -Filter '*.iso' -File)

# The ISO paths referenced by ventoy.json must match the actual file names, so that the boot menu
# finds the images once the overlay is on the drive.
Update-VentoyJson -VentoyJsonPath $ventoyJsonPath -IsoFiles $isoFiles

<#
.SYNOPSIS
Installs or updates Ventoy on a disk via the Ventoy CLI, downloading the Ventoy release package when it is missing.

.DESCRIPTION
Provisions the Ventoy release package from GitHub: the release zip and its extracted files are
cached in the '.ventoy' folder next to this script (or in the folder given by -Cache), and only
downloaded/extracted when missing. The Ventoy2Disk CLI is then invoked to install Ventoy on the
given disk, or to update the Ventoy installation already on it.

Requires administrator privileges.

.EXAMPLE
PS> .\ventoy.ps1 -Operation Install -DiskNumber 2

.EXAMPLE
PS> .\ventoy.ps1 -Operation Update -DiskNumber 2 -VentoyVersion 1.1.19 -Cache D:\ventoy-cache
#>
[CmdletBinding()]
param(
    # Whether to install Ventoy from scratch (erasing the whole disk) or update the existing installation.
    [Parameter(Mandatory)]
    [ValidateSet('Install', 'Update')]
    [string]$Operation,

    # Number of the disk to operate on, as shown by Get-Disk (0 is a valid number).
    [Parameter(Mandatory)]
    [int]$DiskNumber,

    # Ventoy version to download, e.g. '1.1.19'. Defaults to the latest GitHub release.
    [string]$VentoyVersion,

    # Folder where the Ventoy release zip and its extracted files are cached.
    # Defaults to the '.ventoy' folder next to this script.
    [string]$Cache,

    # Allow installing on a non-USB disk (e.g. a disk passed through to a VM for testing).
    [switch]$NoUsbCheck
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

function Get-VentoyPackage {
    param([string]$Version, [string]$CacheDir)

    New-Item -ItemType Directory -Path $CacheDir -Force | Out-Null

    $latestRelease = $null
    if (-not $Version) {
        $latestRelease = Invoke-RestMethod -Uri 'https://api.github.com/repos/ventoy/Ventoy/releases/latest'
        $Version = $latestRelease.tag_name.TrimStart('v')
    }
    $zipName = "ventoy-$Version-windows.zip"
    if ($latestRelease) {
        $asset = $latestRelease.assets | Where-Object { $_.name -eq $zipName } | Select-Object -First 1
        if (-not $asset) { throw "No '$zipName' asset found in the latest Ventoy release ($($latestRelease.tag_name))." }
        $downloadUrl = $asset.browser_download_url
        $expectedSize = [long]$asset.size
    } else {
        $downloadUrl = "https://github.com/ventoy/Ventoy/releases/download/v$Version/$zipName"
        $expectedSize = -1
    }
    $zipPath = Join-Path $CacheDir $zipName
    if ((Test-Path $zipPath) -and ($expectedSize -lt 0 -or (Get-Item $zipPath).Length -eq $expectedSize)) {
        Write-Host "Using the cached $zipName."
    } else {
        Write-Host "Downloading Ventoy $Version..."
        $partialPath = "$zipPath.partial"
        Invoke-WebRequest -Uri $downloadUrl -OutFile $partialPath
        Move-Item -Path $partialPath -Destination $zipPath -Force
    }
    $rootPath = Join-Path $CacheDir "ventoy-$Version"
    if (-not (Test-Path (Join-Path $rootPath 'Ventoy2Disk.exe'))) {
        if (Test-Path $rootPath) { Remove-Item -Path $rootPath -Recurse -Force }
        Expand-Archive -Path $zipPath -DestinationPath $CacheDir
    }

    foreach ($requiredFile in 'Ventoy2Disk.exe', 'boot\boot.img', 'ventoy\ventoy.disk.img.xz', 'ventoy\version') {
        if (-not (Test-Path (Join-Path $rootPath $requiredFile))) {
            throw "The Ventoy package at $rootPath is missing '$requiredFile'."
        }
    }
    $packageVersion = (Get-Content -Path (Join-Path $rootPath 'ventoy\version') -TotalCount 1).Trim()
    $processorArch = $env:PROCESSOR_ARCHITEW6432
    if (-not $processorArch) { $processorArch = $env:PROCESSOR_ARCHITECTURE }
    # The default Ventoy2Disk.exe is a 32-bit x86 binary that also works on x64; ARM64 Windows needs the native binary.
    $exeRelativePath = if ($processorArch -eq 'ARM64') { 'altexe\Ventoy2Disk_ARM64.exe' } else { 'Ventoy2Disk.exe' }
    $exePath = Join-Path $rootPath $exeRelativePath
    if (-not (Test-Path $exePath)) { throw "The Ventoy package at $rootPath is missing '$exeRelativePath'." }

    [pscustomobject]@{ Version = $packageVersion; Root = $rootPath; Exe = $exePath }
}

function Invoke-VentoyCli {
    param([pscustomobject]$Package, [ValidateSet('Install', 'Update')][string]$Operation, [int]$DiskNumber, [switch]$NoUsbCheck)

    foreach ($staleFile in 'cli_percent.txt', 'cli_done.txt', 'cli_log.txt') {
        Remove-Item -Path (Join-Path $Package.Root $staleFile) -Force -ErrorAction SilentlyContinue
    }
    $cliArguments = @('VTOYCLI')
    $cliArguments += if ($Operation -eq 'Install') { '/I' } else { '/U' }
    $cliArguments += "/PhyDrive:$DiskNumber"
    # The USB check only applies to installs; /U on a non-Ventoy disk fails on its own with a clear log message.
    if ($NoUsbCheck -and $Operation -eq 'Install') { $cliArguments += '/NoUSBCheck' }

    $activity = if ($Operation -eq 'Install') { 'Installing Ventoy' } else { 'Updating Ventoy' }
    $percentFile = Join-Path $Package.Root 'cli_percent.txt'
    # Normal window style (instead of Hidden) so that any error dialog Ventoy2Disk might pop up stays visible.
    $process = Start-Process -FilePath $Package.Exe -ArgumentList $cliArguments -WorkingDirectory $Package.Root -WindowStyle Normal -PassThru
    while (-not $process.HasExited) {
        Start-Sleep -Milliseconds 500
        $percent = Get-Content -Path $percentFile -TotalCount 1 -ErrorAction SilentlyContinue
        if ($percent) {
            Write-Host "`r$activity... $percent%   " -NoNewline
        } elseif (((Get-Date) - $process.StartTime).TotalSeconds -gt 60) {
            Write-Host "`r$activity... (no progress reported for a minute: look for a hidden Ventoy2Disk dialog)   " -NoNewline
        }
    }
    $process.WaitForExit()
    Write-Host "`r$activity... done.        "
    if ($process.ExitCode -ne 0) {
        $log = Join-Path $Package.Root 'cli_log.txt'
        if (Test-Path $log) {
            Write-Host '--- Last lines of the Ventoy CLI log ---' -ForegroundColor DarkGray
            Get-Content -Path $log -Tail 30
        }
        throw "Ventoy $Operation failed (exit code $($process.ExitCode))."
    }
}

try {
    if (-not $Cache) { $Cache = Join-Path $PSScriptRoot '.ventoy' }
    $package = Get-VentoyPackage -Version $VentoyVersion -CacheDir $Cache
    Write-Host "Ventoy $($package.Version) is ready at $($package.Root)."
    Invoke-VentoyCli -Package $package -Operation $Operation -DiskNumber $DiskNumber -NoUsbCheck:$NoUsbCheck
    exit 0
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

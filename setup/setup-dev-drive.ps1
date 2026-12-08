$devDriveMinSize = 50GB

function Format-Size([long]$Bytes) {
    '{0:N1} GB' -f ($Bytes / 1GB)
}

<#
Returns whether the user can answer prompts. Read-Host blocks forever when stdin is redirected to a pipe that is never
closed, and fails when PowerShell runs with -NonInteractive.
#>
function Test-InteractiveSession {
    $nonInteractiveFlag = [Environment]::GetCommandLineArgs() | Where-Object { $_ -match '^-noni' }
    [Environment]::UserInteractive -and -not [Console]::IsInputRedirected -and -not $nonInteractiveFlag
}

function Confirm-Choice([string]$Question) {
    if (-not (Test-InteractiveSession)) {
        Write-Host "$Question [y/N] N (non-interactive session)"
        return $false
    }
    (Read-Host "$Question [y/N]") -match '^(y|yes)$'
}

function Test-DevDrive {
    $status = fsutil.exe devdrv query D: 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Could not query Dev Drive status for D:: $status"
    }
    [bool]($status -match 'is a trusted developer volume|is formatted as a developer volume')
}

function Read-WindowsPartitionSize([long]$MinGB, [long]$MaxGB, [long]$DefaultGB) {
    while ($true) {
        $answer = Read-Host "Size of the Windows partition C: in GB, between $MinGB and $MaxGB [$DefaultGB]"
        if (-not $answer) {
            return $DefaultGB * 1GB
        }
        $sizeGB = 0
        if ([long]::TryParse($answer, [ref]$sizeGB) -and $sizeGB -ge $MinGB -and $sizeGB -le $MaxGB) {
            return $sizeGB * 1GB
        }
        Write-Host "Please enter a whole number of GB between $MinGB and $MaxGB."
    }
}

<#
Resizes the Windows partition C: to a size chosen by the user, and creates a Dev Drive D: in the rest of the
space available on the same disk.
#>
function New-DevDrivePartition {
    $windowsPartition = Get-Partition -DriveLetter C
    $supportedSize = Get-PartitionSupportedSize -DriveLetter C
    $windowsVolume = Get-Volume -DriveLetter C

    $minGB = [long][math]::Ceiling($supportedSize.SizeMin / 1GB)
    $maxGB = [long][math]::Floor(($supportedSize.SizeMax - $devDriveMinSize) / 1GB)
    if ($maxGB -lt $minGB) {
        throw "There is not enough space next to C: for a Dev Drive (minimum $(Format-Size $devDriveMinSize))."
    }
    $defaultGB = [math]::Min($maxGB, [math]::Max($minGB, [long][math]::Floor($supportedSize.SizeMax / 2 / 1GB)))

    Write-Host "C: and D: can share $(Format-Size $supportedSize.SizeMax) in total."
    Write-Host "C: currently uses $(Format-Size ($windowsVolume.Size - $windowsVolume.SizeRemaining)) of $(Format-Size $windowsVolume.Size)."
    $windowsSize = Read-WindowsPartitionSize -MinGB $minGB -MaxGB $maxGB -DefaultGB $defaultGB

    if ($windowsSize -ne $windowsPartition.Size) {
        Write-Host "Resizing C: to $(Format-Size $windowsSize)..."
        Resize-Partition -DriveLetter C -Size $windowsSize -ErrorAction Stop
    }
    Write-Host "Creating the Dev Drive D:..."
    $devPartition = New-Partition -DiskNumber $windowsPartition.DiskNumber -UseMaximumSize -DriveLetter D -ErrorAction Stop
    Format-Volume -Partition $devPartition -FileSystem ReFS -DevDrive -NewFileSystemLabel Dev -Confirm:$false -ErrorAction Stop | Out-Null
}

<#
Formats the existing D: volume as a Dev Drive, after the user confirms that its contents can be erased.
Returns whether D: was formatted.
#>
function Convert-ToDevDrive([IO.DriveInfo]$Drive) {
    if ($Drive.TotalSize -lt $devDriveMinSize) {
        throw "D: is too small ($(Format-Size $Drive.TotalSize)) to become a Dev Drive (minimum $(Format-Size $devDriveMinSize))."
    }
    $usedSize = $Drive.TotalSize - $Drive.TotalFreeSpace
    Write-Host "D: ($($Drive.VolumeLabel), $($Drive.DriveFormat), $(Format-Size $usedSize) used of $(Format-Size $Drive.TotalSize)) is not a Dev Drive."
    Write-Host "Turning it into a Dev Drive requires formatting it, which ERASES EVERYTHING on D:."
    if (-not (Confirm-Choice 'Format D: as a Dev Drive?')) {
        return $false
    }
    Write-Host "Formatting D: as a Dev Drive..."
    Format-Volume -DriveLetter D -FileSystem ReFS -DevDrive -NewFileSystemLabel Dev -Confirm:$false -ErrorAction Stop | Out-Null
    $true
}

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'setup-dev-drive.ps1 must be run as administrator.'
}

$drive = [IO.DriveInfo]::new('D')
if ($drive.DriveType -eq [IO.DriveType]::NoRootDirectory) {
    if (-not (Confirm-Choice 'D: does not exist. Create a Dev Drive D: by resizing the Windows partition C:?')) {
        Write-Host 'Skipping the Dev Drive setup. Run setup-dev-drive.ps1 again to set it up later.'
        return
    }
    New-DevDrivePartition
} elseif ($drive.DriveType -ne [IO.DriveType]::Fixed) {
    throw "D: is a $($drive.DriveType) drive and cannot become a Dev Drive. Free the D: letter and run setup-dev-drive.ps1 again."
} elseif (-not (Test-DevDrive)) {
    if (-not (Convert-ToDevDrive $drive)) {
        Write-Host 'Skipping the Dev Drive setup. Run setup-dev-drive.ps1 again to set it up later.'
        return
    }
}

# Using -Force to make the script idempotent
mkdir -Force D:\projects
mkdir -Force D:\projects\jetbrains
mkdir -Force D:\projects\perso

mkdir -Force D:\packages
mkdir -Force D:\packages\cargo
mkdir -Force D:\packages\gradle
mkdir -Force D:\packages\konan
mkdir -Force D:\packages\maven
mkdir -Force D:\packages\npm
mkdir -Force D:\packages\yarn

setx /M CARGO_HOME "D:\packages\cargo"
setx /M GRADLE_USER_HOME "D:\packages\gradle"
setx /M KONAN_DATA_DIR "D:\packages\konan"
setx /M MAVEN_OPTS "-Dmaven.repo.local=D:\packages\maven"
setx /M npm_config_cache "D:\packages\npm"
setx /M YARN_CACHE_FOLDER "D:\packages\yarn"

mkdir -Force "$env:USERPROFILE\.m2"
@"
<settings xmlns="http://maven.apache.org/SETTINGS/1.0.0"
          xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
          xsi:schemaLocation="http://maven.apache.org/SETTINGS/1.0.0
                              http://maven.apache.org/xsd/settings-1.0.0.xsd">
    <localRepository>D:\packages\maven</localRepository>
</settings>
"@ | Set-Content -Path "$env:USERPROFILE\.m2\settings.xml" -Encoding UTF8

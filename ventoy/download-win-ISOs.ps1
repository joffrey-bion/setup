<#
.SYNOPSIS
Downloads the latest Windows 11 ISO images in English (United States) to the given output directory.

.DESCRIPTION
Queries Microsoft's download API for the current Windows 11 multi-edition ISO images (x64 and/or arm64)
and downloads them into the given output folder.

Before resolving any download link (which Microsoft rate limits), the script checks whether an already
downloaded ISO matches the SHA-256 hash that the download page publishes for the current release, and
the latest build number from the un-gated SKU listing endpoint: a fully downloaded, up-to-date ISO
skips the link resolution entirely. No state is kept in the output folder.

The download links returned by Microsoft are one-time URLs that expire after 24 hours, but the ISOs
themselves are kept, so re-running this script only downloads what is missing.

This is the same download flow as the official download page, as implemented by Fido.ps1 (Rufus).
No administrator privileges are needed.

.EXAMPLE
PS> .\download-win-ISOs.ps1 -OutputDir isos
#>
[CmdletBinding()]
param(
    # Architectures to download the ISOs for.
    [ValidateSet('Both', 'x64', 'arm64')]
    [string]$Architecture = 'Both',

    # Folder where the ISOs are saved.
    [Parameter(Mandatory)]
    [string]$OutputDir,

    # Resolve the download links even when the local ISOs already look up to date
    # (e.g. to catch a brand-new release before the published checks see it).
    [switch]$SkipCheck
)

$ErrorActionPreference = 'Stop'

# Microsoft download protection constants, as used by the official download page.
$MicrosoftOrgId = 'y6jn8c31'
$OvDfInstanceId = '560dc9f3-1aa5-4a2f-b63c-9e18f8d0e175'
$ConnectorProfileId = '606624d44113'
# Both URLs carry an explicit 'en-us' locale: without it, Microsoft geo-redirects to a localized page.
$DownloadPageUrl = 'https://www.microsoft.com/en-us/software-download/windows11'
$Arm64DownloadPageUrl = 'https://www.microsoft.com/en-us/software-download/windows11arm64'
$ConnectorApiBaseUrl = 'https://www.microsoft.com/software-download-connector/api'

# Product edition IDs of 'Windows 11 (multi-edition ISO)' for the current release (26H2). Microsoft
# uses separate product IDs per architecture, and changes them on every release.
$EditionIds = @{ x64 = 3813; arm64 = 3816 }
# Microsoft download type codes, as returned in the download options.
$DownloadTypes = @{ x64 = 1; arm64 = 2 }

function New-MicrosoftSession {
    # The download API only accepts requests whose session ID was whitelisted first,
    # which involves Microsoft's tracking endpoints (org id, mdt.js token, and reply).
    $sessionId = [guid]::NewGuid().ToString()
    $null = Invoke-WebRequest -UseBasicParsing -Uri "https://vlscppe.microsoft.com/tags?org_id=$MicrosoftOrgId&session_id=$sessionId"
    $mdt = Invoke-RestMethod -UseBasicParsing -Uri "https://ov-df.microsoft.com/mdt.js?instanceId=$OvDfInstanceId&PageId=si&session_id=$sessionId"
    $w = [regex]::Match($mdt, '[?&]w=([A-F0-9]+)').Groups[1].Value
    $rticks = [regex]::Match($mdt, 'rticks\=\"\+?(\d+)').Groups[1].Value
    if (-not $w -or -not $rticks) { throw 'Could not parse the Microsoft download session token (mdt.js).' }
    $null = Invoke-WebRequest -UseBasicParsing -Uri "https://ov-df.microsoft.com/?session_id=$sessionId&CustomerId=$OvDfInstanceId&PageId=si&w=$w&mdt=$([DateTimeOffset]::Now.ToUnixTimeMilliseconds())&rticks=$rticks"
    return $sessionId
}

function Invoke-ConnectorApi {
    param([string]$RelativeUrl)
    $uri = "$ConnectorApiBaseUrl/$RelativeUrl"
    $response = Invoke-RestMethod -UseBasicParsing -Headers @{ Referer = $DownloadPageUrl } -Uri $uri
    if (-not $response) { throw 'The Microsoft download API returned no response.' }
    if ($response.Errors) {
        $errorType = [int](@($response.Errors)[0].Type)
        if ($errorType -eq 8) {
            throw "Microsoft refused this download request (Sentinel): too many ISO download links were recently requested from this IP address. Wait a few hours for the limit to reset, then run this script again."
        }
        if ($errorType -eq 9) {
            throw "Microsoft refused this download request (message 715-123130). This IP address may have been banned from downloading ISOs (VPNs and repeated requests can trigger this); try again later or from another network."
        }
        throw "The Microsoft download API returned an error: $(@($response.Errors)[0].Value)"
    }
    return $response
}

function Get-IsoDownloadInfo {
    param([string]$Arch)
    # x64 and arm64 are separate products, each of which needs its own whitelisted session.
    # The requests can get rejected transiently (e.g. 'Sentinel marked this request as rejected' when
    # too many download links were requested from this IP recently): only time and a brand new session
    # fix it, so back off progressively and retry the whole flow.
    $lastError = $null
    for ($attempt = 1; $attempt -le 4; $attempt++) {
        if ($attempt -gt 1) { Start-Sleep -Seconds ($attempt * 10) }
        try {
            $sessionId = New-MicrosoftSession
            $skuResponse = Invoke-ConnectorApi "getskuinformationbyproductedition?profile=$ConnectorProfileId&productEditionId=$($EditionIds[$Arch])&SKU=undefined&friendlyFileName=undefined&Locale=en-US&sessionID=$sessionId"
            $sku = @($skuResponse.Skus) | Where-Object { $_.LocalizedLanguage -eq 'English (United States)' } | Select-Object -First 1
            if (-not $sku) { throw "English (United States) is not available for the $Arch edition." }
            $linksResponse = Invoke-ConnectorApi "GetProductDownloadLinksBySku?profile=$ConnectorProfileId&productEditionId=undefined&SKU=$($sku.Id)&friendlyFileName=undefined&Locale=en-US&sessionID=$sessionId"
            $download = @($linksResponse.ProductDownloadOptions) | Where-Object { $_.DownloadType -eq $DownloadTypes[$Arch] } | Select-Object -First 1
            if (-not $download) { throw "The Microsoft download API did not return a $Arch ISO link." }
            return [pscustomobject]@{ Url = $download.Uri; FileName = [IO.Path]::GetFileName(([Uri]$download.Uri).AbsolutePath) }
        } catch {
            # Sentinel rate limits and IP bans are not worth retrying: they need time, not retries.
            if ($_.Exception.Message -like 'Microsoft refused this download request*') { throw }
            $lastError = $_.Exception.Message
        }
    }
    throw "Could not resolve the $Arch ISO download after 4 attempts: $lastError"
}

function Get-LatestIsoBuild {
    param([string]$Arch)
    # The SKU listing endpoint exposes the build of the ISO currently offered (e.g. 'Windows 11 Client -
    # Build 26300.9457', or 'Windows 11 ARM 64 26H2 26300.9457') without consuming the rate-limited
    # 'GetProductDownloadLinksBySku' quota, and without even needing a whitelisted session.
    $response = Invoke-ConnectorApi "getskuinformationbyproductedition?profile=$ConnectorProfileId&productEditionId=$($EditionIds[$Arch])&SKU=undefined&friendlyFileName=undefined&Locale=en-US&sessionID=$([guid]::NewGuid())"
    $sku = @($response.Skus) | Where-Object { $_.LocalizedLanguage -eq 'English (United States)' } | Select-Object -First 1
    if (-not $sku -or $sku.ProductDisplayName -notmatch '(\d{5,6}\.\d{4,6})') {
        throw "Could not determine the build of the latest $Arch ISO."
    }
    return [version]$Matches[1]
}

function Get-IsoBuildFromFileName {
    param([string]$FileName)
    # e.g. 'Windows11_Client_x64_en-us_26300_9457.iso' -> 26300.9457, or $null when the name has no build.
    if ($FileName -match '_(\d{5,6})_(\d{4,6})\.iso$') { return [version]"$($Matches[1]).$($Matches[2])" }
    return $null
}

function Get-ExpectedIsoHash {
    param([string]$Arch)
    # The download page publishes 'Hash values for the ISO files for Each Language' for the current
    # release, where 'English' is English (United States) ('English International' is en-GB).
    $pageUrl = if ($Arch -eq 'x64') { $DownloadPageUrl } else { $Arm64DownloadPageUrl }
    $html = Invoke-WebRequest -UseBasicParsing -Uri $pageUrl
    if ($html.Content -notmatch '<td>English\s+64-bit</td>\s*<td>([0-9A-Fa-f]{64})</td>') {
        throw "Could not find the English (United States) ISO SHA-256 hash on $pageUrl."
    }
    return $Matches[1]
}

function Test-IsoIsUpToDate {
    param([string]$Arch, [string]$OutputDir, [version]$LatestBuild, [string]$ExpectedHash)
    # A matching SHA-256 proves both that the local ISO is the latest build and that it was fully
    # downloaded. Files known to carry an older build (from their name) are not hashed at all.
    foreach ($file in @(Get-ChildItem -Path $OutputDir -Filter "*_$($Arch)_*.iso" -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)) {
        $localBuild = Get-IsoBuildFromFileName -FileName $file.Name
        if ($localBuild -and $localBuild -lt $LatestBuild) { continue }
        if ((Get-FileHash -Path $file.FullName -Algorithm SHA256).Hash -eq $ExpectedHash) {
            return $true
        }
    }
    return $false
}

function Save-Iso {
    param([string]$Url, [string]$TargetPath)
    # Returns $true when the file was downloaded or resumed, and $false when it was already complete.
    try {
        $contentLength = (Invoke-WebRequest -UseBasicParsing -Method Head -Uri $Url).Headers['Content-Length']
    } catch {
        throw "Could not check the download of $(Split-Path $TargetPath -Leaf) ($($_.Exception.Message)). Note that download links expire after 24h: re-run this script to get a fresh one."
    }
    if (-not $contentLength) { throw "Could not determine the size of $(Split-Path $TargetPath -Leaf)." }
    $expectedSize = [long](@($contentLength)[0])
    if (Test-Path $TargetPath) {
        $existingSize = (Get-Item $TargetPath).Length
        if ($existingSize -eq $expectedSize) {
            Write-Host "  $(Split-Path $TargetPath -Leaf) is already downloaded."
            return $false
        }
        # A file bigger than expected is corrupt: restart from scratch. A smaller one is a partial
        # download of this same ISO (another build would have another file name): let curl resume it.
        if ($existingSize -gt $expectedSize) {
            Remove-Item -Path $TargetPath -Force
        }
    }
    $pathRoot = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($TargetPath))
    $driveInfo = [System.IO.DriveInfo]::GetDrives() | Where-Object { $_.Name -eq $pathRoot } | Select-Object -First 1
    if ($driveInfo -and $driveInfo.AvailableFreeSpace -lt $expectedSize) {
        throw "Not enough free space on $pathRoot`: $([math]::Round($expectedSize / 1GB, 1)) GB needed, $([math]::Round($driveInfo.AvailableFreeSpace / 1GB, 1)) GB available."
    }
    Write-Host ("  downloading $(Split-Path $TargetPath -Leaf) ({0:N1} GB)..." -f ($expectedSize / 1GB))
    curl.exe --fail --location --continue-at - --retry 5 --retry-delay 3 --connect-timeout 30 --output $TargetPath $Url
    if ($LASTEXITCODE -ne 0) {
        throw "Downloading $(Split-Path $TargetPath -Leaf) failed (curl exit code $LASTEXITCODE). Note that download links expire after 24h: re-run this script to get a fresh one."
    }
    $actualSize = (Get-Item $TargetPath).Length
    if ($actualSize -ne $expectedSize) {
        throw "Incomplete download of $(Split-Path $TargetPath -Leaf): expected $expectedSize bytes, got $actualSize. Re-run this script to resume it."
    }
    return $true
}

if (-not (Get-Command curl.exe -ErrorAction SilentlyContinue)) {
    throw 'curl.exe is required to download the ISOs, but was not found on this system.'
}

New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

$architectures = if ($Architecture -eq 'Both') { @('x64', 'arm64') } else { @($Architecture) }
foreach ($arch in $architectures) {
    $latestBuild = $null
    $expectedHash = $null
    $isUpToDate = $false
    if (-not $SkipCheck) {
        try {
            Write-Host "Checking whether the $arch ISO is already downloaded and up to date (hashing multi-GB files takes a moment)..."
            $latestBuild = Get-LatestIsoBuild -Arch $arch
            $expectedHash = Get-ExpectedIsoHash -Arch $arch
            $isUpToDate = Test-IsoIsUpToDate -Arch $arch -OutputDir $OutputDir -LatestBuild $latestBuild -ExpectedHash $expectedHash
        } catch {
            Write-Warning "Could not check whether the $arch ISO is up to date ($($_.Exception.Message)): resolving the download link to be sure."
        }
    }
    if ($isUpToDate) {
        Write-Host "The $arch ISO is already the latest build ($latestBuild): skipping the download."
        continue
    }
    Write-Host "Resolving the Windows 11 $arch ISO download link..."
    $iso = Get-IsoDownloadInfo -Arch $arch
    $targetPath = Join-Path $OutputDir $iso.FileName
    $downloaded = Save-Iso -Url $iso.Url -TargetPath $targetPath
    if (-not $downloaded -and $expectedHash) {
        Write-Warning "The local $arch ISO is complete but does not match the SHA-256 hash published by Microsoft: it may be corrupt. Delete it to force a re-download."
    }
}

Write-Host ''
Write-Host 'Done!' -ForegroundColor Green
Write-Host 'The ISOs are in the output folder, ready to be set up on a Ventoy USB drive by create-usb.ps1.'

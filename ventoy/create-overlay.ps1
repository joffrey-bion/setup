$sourcePath = Join-Path $PSScriptRoot '..\winhance\unattended-winhance.xml'
$targetPath = Join-Path $PSScriptRoot 'usb-overlay\scripts\unattended-debloated-wsl-dev-drive.xml'

$answerFile = [IO.File]::ReadAllText($sourcePath)

# Ventoy requires answer files with variables to be UTF-8 encoded
[IO.File]::WriteAllText($targetPath, $answerFile, [Text.UTF8Encoding]::new($false))
Write-Host "Created $targetPath"

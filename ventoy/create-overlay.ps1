$sourcePath = Join-Path $PSScriptRoot '..\winhance\unattended-winhance.xml'
$targetPath = Join-Path $PSScriptRoot 'usb-overlay\scripts\unattended-debloated-wsl-dev-drive.xml'

<#
Returns the keyboard layout ID (KLID, e.g. 00020409) selected in the Winhance config embedded in the given
answer file, or $null if none is selected.
#>
function Get-WinhanceKeyboardLayout([string]$AnswerFile) {
    $config = ([xml]$AnswerFile).unattend.Extensions.Config | ConvertFrom-Json
    $setting = $config.Customize.Features.TimeRegionLanguage.Items | Where-Object Id -eq 'region-keyboard-layout'
    $setting.SelectedKey
}

<#
Adds an InputLocale element to each International-Core(-WinPE) component that doesn't have one, at the position
required by the unattend schema (right after SetupUILanguage, or first otherwise).
#>
function Add-InputLocale([string]$AnswerFile, [string]$InputLocale) {
    $componentPattern = '(?s)<component name="Microsoft-Windows-International-Core(?:-WinPE)?"[^>]*>.*?</component>'
    [regex]::Replace($AnswerFile, $componentPattern, [Text.RegularExpressions.MatchEvaluator] {
        param($match)
        $component = $match.Value
        if ($component -match '<InputLocale>' -or $component -notmatch '^<component[^>]*>(\r?\n)([ \t]*)') {
            return $component
        }
        $element = "$($Matches[1])$($Matches[2])<InputLocale>$InputLocale</InputLocale>"
        if ($component -match '</SetupUILanguage>') {
            return ([regex]'</SetupUILanguage>').Replace($component, "</SetupUILanguage>$element", 1)
        }
        ([regex]'^<component[^>]*>').Replace($component, "`$0$element", 1)
    })
}

$answerFile = [IO.File]::ReadAllText($sourcePath)

# Workaround for https://github.com/memstechtips/Winhance/issues/848
# Ventoy replaces this variable at boot with the first internal disk, so we never wipe the Ventoy drive.
# We prefer $$VT_WINDOWS_DISK_1ST_NONVTOY$$ over $$VT_WINDOWS_DISK_1ST_NONUSB$$ to make it easier to test in VMs where
# the Ventoy disk might not be seen as USB.
$answerFile = $answerFile.Replace('<DiskID>0</DiskID>', '<DiskID>$$VT_WINDOWS_DISK_1ST_NONVTOY$$</DiskID>')

# Workaround for https://github.com/memstechtips/Winhance/issues/839#issuecomment-7481832579
$keyboardLayout = Get-WinhanceKeyboardLayout $answerFile
if ($keyboardLayout -match '^[0-9A-Fa-f]{8}$') {
    # InputLocale is "<language ID>:<KLID>", and the language ID is the low word of the KLID
    $answerFile = Add-InputLocale $answerFile "$($keyboardLayout.Substring(4)):$keyboardLayout"
} else {
    Write-Warning "No valid keyboard layout selected in the Winhance config (got '$keyboardLayout'), InputLocale not added."
}

# Fail before writing if the post-processing broke the XML
[xml]$answerFile | Out-Null

# Ventoy requires answer files with variables to be UTF-8 encoded
[IO.File]::WriteAllText($targetPath, $answerFile, [Text.UTF8Encoding]::new($false))
Write-Host "Created $targetPath"

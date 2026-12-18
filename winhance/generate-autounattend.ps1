$winhance = Join-Path $env:ProgramFiles 'Winhance\Winhance.exe'

$configFile = Join-Path $PSScriptRoot 'config.winhance'
$outputFile = Join-Path $PSScriptRoot 'unattended-winhance.xml'

& $winhance @arguments --config $configFile --generate-autounattend $outputFile

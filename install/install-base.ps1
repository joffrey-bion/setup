if (!([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Requesting admin rights..."
    try {
        # -NoExit keeps the elevated window open after the restore so its logs stay visible
        Start-Process (Get-Process -Id $PID).Path -Verb RunAs -WorkingDirectory $PSScriptRoot -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`"" | Out-Null
    } catch {
        throw "Admin rights were declined, operation aborted."
    }
    exit
}

winget install -e --id 7zip.7zip
winget install -e --id Adobe.Acrobat.Reader.64-bit
winget install -e --id AgileBits.1Password
winget install -e --id Anthropic.ClaudeCode
winget install -e --id Cloudflare.Warp
winget install -e --id Discord.Discord
winget install -e --id Ditto.Ditto
winget install -e --id DigitalOcean.Doctl
winget install -e --id Docker.DockerDesktop
winget install -e --id Git.Git
winget install -e --id GitHub.cli
winget install -e --id GnuPG.GnuPG
winget install -e --id Google.Chrome
winget install -e --id JetBrains.Toolbox
winget install -e --id Kubernetes.kubectl
winget install -e --id Kubernetes.krew
winget install -e --id Microsoft.PowerToys
winget install -e --id Notepad++.Notepad++
winget install -e --id OlegDanilov.RapidEnvironmentEditor
winget install -e --id SimonKnuth.Scanner
winget install -e --id SlackTechnologies.Slack
winget install -e --name WhatsApp # The ID is obscure
winget install -e --id WinDirStat.WinDirStat

# Windows 11 Setup

This README contains instructions for the initial setup of Windows and software installation.

It only contains things that can be shared publicly, and is thus accessible without authentication, so we can use 
whatever browser is available on a fresh machine.
Sensitive backup files to restore are placed in another (private) repository called
[backup](https://github.com/joffrey-bion/backup).

> [!CAUTION]
> **Before you reset!** 
> You have probably forgotten something. Go check the [before-reset checklist](./before-reset.md) first.

## Boot from the Ventoy USB drive

If the USB drive is not available, create a new drive following the instructions in 
[ventoy/README.md](./ventoy/README.md).

1. Boot from the USB drive
2. Select the Windows 11 image corresponding to the matchine's architecture (e.g. x64)
3. Select the normal mode
4. Select `unattended-debloated.xml` to install a debloated Windows (cleaned by Winhance)

> [!TIP]
> On the `Name your device` page, enter your PC name and select `Show advanced options`.
> There, you can customize the `User folder name` before continuing with your Microsoft account.

> [!NOTE]
> The debloat answer file will do the following:
>
> * Basic "autounattend" configuration to go through the Windows installation process faster:
>    * Auto-accepts Terms and Conditions
>    * Sets language/region settings to English with sane Time and currency formats
>    * Sets the US International keyboard layout
>    * It does NOT: format the drive (this is still interactive)
> * Remove a bunch of pre-installed bloat software (including Edge) 
> * Configures lots of Windows features and settings (disabling ads/promotion, improving privacy and performance, and 
>   some general custom preferences)
> * Pre-downloads the `setup` folder from this repository, to make it easier to install software after the Windows
>   re-installation.

## Update Windows

[Open Windows Update](https://intradeus.github.io/http-protocol-redirector/?r=ms-settings:windowsupdate) and check and install updates.

## Setup a dev drive D:\

Go to [Settings > Storage > Disks & volumes](https://intradeus.github.io/http-protocol-redirector/?r=ms-settings:disksandvolumes)
and create a dev drive `D:` from there (you can shrink the current `C:\` partition to create unallocated space for the 
future `D:\`).

> More info on the [official Windows page](https://learn.microsoft.com/en-us/windows/dev-drive/).

Then, create the file structure by running [setup-dev-drive.ps1](setup/setup-dev-drive.ps1) in PowerShell.

## Install WSL2 (before Docker Desktop)

1. Open an admin PowerShell
2. Run `wsl --install` to install WSL itself (and the default Ubuntu distro)
3. Run `wsl --update` to make sure the kernel is the latest (especially if WSL was already installed)
4. Once Ubuntu started, set up a username and password (independent of the Windows ones, e.g. `jbion`)
5. Then update the software and distribution:
   
   ```bash
   sudo apt update && sudo apt upgrade
   ```

(More info in the [official installation doc](https://docs.microsoft.com/en-us/windows/wsl/install))

## Install software

Run [install-base.ps1](setup/install-base.ps1) and optionally [install-jetbrains.ps1](setup/install-jetbrains.ps1)
in an admin PowerShell.

## Chrome

> [!WARNING]
> **Do not pin to taskbar** initially, wait until multiple accounts are setup.

1. Open Chrome and log in with personal Google account to get access to passwords and whatnot.
2. Open Chrome (again) and log in with the JetBrains Google account.
3. Maybe pin both to the taskbar now

## Restore backup files

For more sensitive things like SSH and GPG keys, env variables with tokens, etc., head over to the private repo:
https://github.com/joffrey-bion/backup/

## Set UTF-8 as default encoding

While there is a registry value to edit, it's undocumented and might not be enough.
The best way is to through the official UI, which is... absurdly Byzantine:

<img width="1168" height="866" alt="image" src="https://github.com/user-attachments/assets/7ed56305-c096-4bd1-94a3-a09723038be4" />

## JetBrains Toolbox

Open Toolbox and log in as the JetBrains organization through the [Toolbox Enterprise JetBrains portal](https://tbe.labs.jb.gg/).
If presented the option, also log in with the JetBrains account.
![image](https://github.com/user-attachments/assets/84d21b75-70bd-45b3-a992-879f40f48289)

Also log in to Space in Toolbox services.

## IntelliJ IDEA

Install IntelliJ IDEA from JetBrains Toolbox.

1. On first start on the initial IDEA Welcome window (no projects open), go to `Customize` and `All settings...` at the bottom
2. In `Settings Sync`
   1. Click `Enable Settings Sync...`
   2. Check `UI settings`, `Code settings`, `Plugins` (bundled only), and `Tools`
   3. Click `Get Settings from Account`. This should retrieve the color theme and coding style preferences too.
3. In `Version Control > Git`
   1. Clear the protected branches text field
   2. Uncheck `load protection rules from GitHub` (it doesn't know about exceptions and forbids force-push for me too)
4. In `Version Control > GitHub`
   1. Log-in via GitHub
   2. Make sure `Clone git repositories using SSH` is checked
5. In `Tools > Space`
   1. Log in to `jetbrains.team`
   2. Select `SSH` mode for cloning repositories

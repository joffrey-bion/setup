# Windows 11 Setup

This README contains instructions for the initial setup of Windows and software installation.

It only contains things that can be shared publicly, and is thus accessible without authentication, so we can use 
whatever browser is available on a fresh machine.
Sensitive backup files to restore are placed in another (private) repository called
[backup](https://github.com/joffrey-bion/backup).

> [!CAUTION]
> **Before you reset!** 
> You have probably forgotten something. Go check the [before-reset checklist](./before-reset.md) first.

## Reset and re-install Windows

> [!NOTE]
> **Prerequisite: you need the Ventoy USB drive built from this repo.**
> If you don't have it ready, create a new drive following the instructions in [ventoy/README.md](ventoy/README.md).

1. Boot from the USB drive (you might need to customize the boot order in your BIOS).
   If you face `Verification Failed: (0x1A) Security Violation`, see [troubleshooting.md](ventoy/troubleshooting.md).
2. Select the Windows 11 image corresponding to the machine's architecture (e.g. x64)
3. Select `Boot in normal mode`
4. Select `unattended-debloated-wsl-dev-drive.xml` to install a debloated Windows (cleaned by Winhance)

> [!TIP]
> On the `Name your device` page, enter your PC name and select `Show advanced options`.
> There, you can customize the `User folder name` before continuing with your Microsoft account.

<details>
<summary>What will automatically happen</summary>

The `unattended-debloated-wsl-dev-drive.xml` will do the following actions automatically:

* Basic unattended configuration to go through the Windows installation process faster:
   * Sets language/region settings to English with sane time and currency formats
   * Sets the _United States-International_ keyboard layout
   * Selects a full re-installation of Windows (erase all data)
   * Wipes the first non-Ventoy disk and partitions it automatically: recovery + system partitions, then `C:\` for Windows.
     If the disk is large enough (`C:\` would be at least 600GB), `C:\` is limited to 512GB and the rest of the disk
     becomes `D:\`, a [dev drive](https://learn.microsoft.com/en-us/windows/dev-drive/) (ReFS)
   * Auto-accepts the license agreement (EULA)
   * Actual Windows installation and reboot
* Remove a bunch of pre-installed bloatware (including Edge) 
* Configures lots of Windows features and settings (disabling ads/promotion, improving privacy and performance, and 
  some general custom preferences).
* Enables the `VirtualMachinePlatform` feature, so `wsl --install` doesn't need a restart.
* Sets UTF-8 as the code page for programs that are not Unicode aware.
* Downloads the `setup` folder from this repository to the Desktop, and runs `setup/start.ps1` (to set up the dev
  drive, and install WSL and basic software) once at the first sign-in after the automatic restart.
  It runs as admin in a visible window (via a one-time scheduled task), and can be re-run from the Desktop if anything
  fails.
</details>

<details>
<summary>What is still done manually</summary>

* Network connection

(Wait for critical updates, aka Zero Day Package, unskippable)

* "Name your device" (Device name + user folder name in advanced options)

(Wait for regular updates, ~15-20min, skippable)

* Microsoft Account login ("Unlock your Microsoft experience") -- can be done via the phone's passkey
* Windows Hello setup (fingerprint login, if available)
* "Choose privacy settings for your device"
    * Location services (on, necessary for auto timezone)
    * Find my device (off)
    * Diagnostic data (off)
    * Inking & typing (off)
    * Personalized offers (off)
* "Welcome back" -- to restore settings from the MS Account (or _Set up as new PC_)

(Wait for reboot)

* First login
* "Let's customize your experience"
  ([Device usage intent](https://learn.microsoft.com/nl-nl/windows-hardware/customize/desktop/oobe-screen-details-in-windows-11#device-usage-intent)
  page, only if signed in with a Microsoft account earlier)
* "Use your phone from your PC" (Phone Link?)
* "Back up your files with OneDrive"
* "Back up your phone's photos to keep them safe"
* Browser settings import
* Microsoft 365 Personal trial
* Microsoft 365 cloud storage basic
* "Parental controls are available"
* "Your PC is ready" (offers optional setup, but nothing more happens)
</details>

## Update Windows

[Open Windows Update](https://intradeus.github.io/http-protocol-redirector/?r=ms-settings:windowsupdate) and check and install updates.

## Install a WSL distro

WSL itself is already installed and updated by `setup/start.ps1`.

1. Run `wsl --install` in a PowerShell to install the default Ubuntu distro
2. Once Ubuntu started, set up a username and password (independent of the Windows ones, e.g. `jbion`)
3. Then update the software and distribution:
   
   ```bash
   sudo apt update && sudo apt upgrade
   ```

(More info in the [official installation doc](https://docs.microsoft.com/en-us/windows/wsl/install))

## Chrome

> [!WARNING]
> **Do not pin to taskbar** initially, wait until multiple accounts are setup.

1. Open Chrome and log in with personal Google account to get access to passwords and whatnot.
2. Open Chrome (again) and log in with the JetBrains Google account.
3. Maybe pin both to the taskbar now

## Restore backup files

For more sensitive things like SSH and GPG keys, env variables with tokens, etc., head over to the private repo:
https://github.com/joffrey-bion/backup/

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

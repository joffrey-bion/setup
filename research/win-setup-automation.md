# Windows Setup automation

Here is some research on how to automate parts of the Windows installation process.

## Answer file – `autounattend.xml` (external media only)

An [answer file](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/update-windows-settings-and-scripts-create-your-own-answer-file-sxs?view=windows-11)
is a way to automate the Windows installation and configuration.

At its core, it pre-records the answers Windows needs during the very first boot (the Out-of-Box Experience, or OOBE),
hence the name. Here are some of the things that answer files can automate:

* language and region settings
* disk partitioning
* user account creation
* recursive copy of some files from the `$OEM$` directory of the external media
  ([more info](https://schneegans.de/windows/unattend-generator/usage/#oemfolder)).
  Normally useful for OEMs, but we could use it to copy files
* post-installation tasks via scripts, which can be used to debloat Windows, automatically configure Windows, install
  software, etc.

You can generate an answer file in several ways:
* the [autounattend generator](https://schneegans.de/windows/unattend-generator/) provided by Christoph Schneegans
* via [Winhance](https://winhance.net), to crystallize your settings _and_ debloat as part of the Windows installation

> [!WARNING]
> The **push-button reset** feature doesn't support answer files.
> They are only available during a clean installation (from external media).

## Provisioning packages

TODO

## Post-setup script – `SetupComplete.cmd`

TODO

## Extensibility scripts (push-button reset)

TODO
https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/add-a-script-to-push-button-reset-features?view=windows-11

## The original complete flow

🤖 = automatable via `unattend.xml`
⏩ = skippable via `unattend.xml`
🚩 = cannot be automated or skipped via `unattend.xml`

### Windows Preinstallation Environment (WinPE)

* 🤖 *"Select language settings"* (setup language + time/currency format language)
* 🤖 *"Select keyboard settings"*
* 🤖 *"Select setup option"*: install vs repair
* 🤖 *"Applicable notices and license terms"* (EULA)
* 🤖 *"Select location to install Windows 11"* (disk partitioning)
* 🤖 *"Ready to install"* (confirmation to delete everything - `Install` button)

(wait for Windows installation and reboots)

### Windows Out-of-box Experience (OOBE)

* 🤖 *"Is this the right keyboard layout or input method?"* (again)
* 🤖 *"Want to add a second keyboard layout?"*
* ⏩ *"Let's connect you to a network"* (Wi-Fi setup) (`HideWirelessSetupInOOBE`)

(Wait for critical updates, aka Zero Day Package, unskippable)

* *"Name your device"* (🤖 Device name + ⏩ user folder name in advanced options)

(Wait for regular updates, ~15-20min, skippable)

* ⏩ *"Unlock your Microsoft experience"* (Microsoft Account login) -- can be done via the phone's passkey
* *"Want to use your fingerprint to sign in faster and more securely?"* (Windows Hello setup, e.g. fingerprint)
* *"Set up a pin for your device"*
* *"Choose privacy settings for your device"*
    * Location
    * Find my device
    * Diagnostic data
    * Inking & typing
    * Personalized offers
* "Welcome back" -- to restore settings from the MS Account (or _Set up as new PC_)

(Wait for reboot)

* First login
* *"Let's customize your experience"*
  ([Device usage intent](https://learn.microsoft.com/nl-nl/windows-hardware/customize/desktop/oobe-screen-details-in-windows-11#device-usage-intent)
  page, only if signed in with a Microsoft account earlier)
* *"Use your phone from your PC"* (Phone Link?)
* 🚩 *"Always have access to your recent browsing data"* Browser settings import
* 🚩 "Back up your files with OneDrive"
* 🚩 "Back up your phone's photos to keep them safe"
* 🚩 Microsoft 365 Personal trial
* 🚩 Microsoft 365 cloud storage basic
* "Parental controls are available"
* "Your PC is ready" (offers optional setup)

### Get Started flow (after Windows boot and logon)

* *"Add popular apps to your device"*
* *"Pin sites for quick access"* (6 apps to choose from)
* *"Change your look"* (Personalization) (personalization settings link)
* *"Update your PC"* (Windows Update link)
* *"You're all set"*
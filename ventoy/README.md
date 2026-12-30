# How to build a Ventoy disk

[Ventoy](https://www.ventoy.net/en/index.html) is a tool that allows creating bootable USB drives.

A Ventoy drive can contain **multiple ISO files, and multiple answer files per ISO file**.
Such a configuration shows a Grub screen when booting to select the ISO file and the answer file to use (if there are
more than one).

## Automated setup

Run [create-usb.ps1](create-usb.ps1) from an admin PowerShell to set up a USB drive automatically:

```powershell
.\create-usb.ps1
```

The script:
1. Lets you pick the USB disk
2. Provisions the Ventoy utilities
3. Installs Ventoy on the selected disk
   (when Ventoy is already installed on the drive, it runs an update instead, which preserves the files)
4. Generates the unattended answer files into the `usb-overlay` directory
5. Downloads the latest Windows 11 ISOs into the overlay, and updates the ISO paths in `ventoy.json`
6. Copies the `usb-overlay` configuration and `mmx64.efi` (MOK Manager) to the drive
   (ISO files already on the drive under the same name are not copied again)
7. Checks that all the files referenced by `ventoy.json` are present on the drive

Options:
* `-DiskNumber <n>` skips the interactive disk selection
* `-Install`/`-Update` respectively force a full reinstall (erases the drive), or an update of Ventoy on the drive.
  When unspecified, Ventoy is updated if already present, otherwise a full reinstall is performed.
* `-VentoyCache <path>` overrides the cache folder (defaults to a sibling `.ventoy` directory)
* `-VentoyVersion <x.y.zz>` pins a Ventoy release (defaults to the latest version)
* `-NoUsbCheck` allows to install on non-USB disks (e.g. for VM testing)

> [!TIP]
> `download-win-ISOs.ps1` can also be run on its own to pre-download the ISOs.
> It is safe to run often: before resolving any download link (which Microsoft rate limits per IP address), it checks 
> the un-gated SKU listing endpoint for the latest build number and the SHA-256 hash published on the download page, and
> skips everything when a fully downloaded local ISO already matches.
> Use `-Architecture x64` or `-Architecture arm64` to only get one of them, and `-SkipCheck` to force a link resolution 
> (e.g. when a brand-new release just came out).

> [!TIP]
> `ventoy.ps1` can also be run on its own to install or update Ventoy on a disk. It takes care of
> provisioning the Ventoy release package from GitHub, downloading and extracting it only when
> missing (cached in the git-ignored `.ventoy` folder next to the script, or the folder given by
> its `-Cache` option).

<details>
<summary>Former manual steps replaced by the script</summary>

Basic setup:

1. Download & extract Ventoy from https://www.ventoy.net/en/download.html
2. Download the desired Windows ISO image(s) from https://www.microsoft.com/en-us/software-download/windows11.
   It's possible to create a USB drive that supports both x64 and arm64 images, so you can download both.
    * Select the (only) ISO image
    * Choose the `English (United States)` language (it has to match the autounattend answer file configuration)
3. Plug in a USB drive big enough to hold the downloaded Windows ISO images. 
   Usually ~8GB for each image, and probably 2 images for x64 and arm64.
4. Run `Ventoy2Disk.exe`; it will start a small GUI.
5. Choose the USB drive to format and run "Install" (it will erase everything and repartition it!)
6. Copy the Windows ISO files to the `Ventoy` partition, under `/ISO/Windows`.
7. (optional) To help work around Secure Boot issues on Dell machines, copy `/EFI/BOOT/mmx64.efi` from the 
   `VTOYEFI` partition of the Ventoy USB drive to `/ISO/Tools/MokManager.efi` in the regular `Ventoy` partition.
   This is a tool to manage the Machine Owner Key (MOK) database, which can be used to enroll Ventoy's key as trusted.

At this point, you can normally run `VentoyPlugson.exe` to configure various things.
I already did this and created a `ventoy.json` config, which goes together with a bunch of other files.

> [!NOTE]
> This pre-recorded configuration expects the following paths from the steps above:
> ```
> /ISO/Tools/MokManager.efi
> /ISO/Windows/Windows11_Client_x64_en-us_26300_9457.iso
> /ISO/Windows/Windows11_Client_arm64_en-us_26300_9457.iso
> ```

To apply all this, **run `prepare-usb-overlay.ps1 -OverlayDir .\usb-overlay -WinhanceConfig ..\winhance\config.winhance -AnswerFileName unattended-debloated-wsl-dev-drive.xml`,
then copy the `usb-overlay` directory's contents from this repo to the root of the `Ventoy` partition.**

Here is a description of the different parts:

* `ventoy/ventoy.json`: The Ventoy configuration file created with `VentoyPlugson.exe`.
  It references the ISO images and scripts by path, so don't forget to keep it in sync.
* `ventoy/themes`: Ventoy themes, see https://github.com/ventoy/Ventoy/wiki/Theme-Development
* `scripts/unattended-*.xml`: A bunch of unattended XML scripts to streamline Windows installation
  (with more or less opinionated choices, see below).
</details>

## Configuration

To modify the Ventoy configuration, use the `VentoyPlugson.exe` tool from the `.ventoy` installation that is 
automatically provisioned when creating the USB drive.

The tool will udpate the `ventoy/ventoy.json` config on the USB drive, and you can backport that config to the 
`usb-overlay` directory of this repo for future use.

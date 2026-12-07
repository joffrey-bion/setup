# How to build a Ventoy disk

## Basic setup

> [!WARNING]
> Ventoy2Disk will erase everything on the USB drive and repartition it!

1. Download & extract Ventoy from https://www.ventoy.net/en/download.html
2. Download the desired Windows ISO image(s) from https://www.microsoft.com/en-us/software-download/windows11.
   It's possible to create a USB drive that supports both x64 and arm64 images, so you can download both.
3. Plug in a USB drive big enough to hold the downloaded Windows ISO images. 
   Usually ~8GB for each image, and probably 2 images for x64 and arm64.
4. Run `Ventoy2Disk.exe`; it will start a small GUI.
5. Choose the USB drive to format and run "Install" (it will erase everything and repartition it!)
6. Copy the Windows ISO files to the `Ventoy` partition, under `/ISO/Windows`.
7. (optional) To help work around Secure Boot issues on Dell machines, copy `/EFI/BOOT/MokManager.efi` from the 
   `VTOYEFI` partition of the Ventoy USB drive to `/ISO/Tools/MokManager.efi` in the regular `Ventoy` partition.
   This is a tool to manage the Machine Owner Key (MOK) database, which can be used to enroll Ventoy's key as trusted.

## Extra configuration

At this point, you can normally run `VentoyPlugson.exe` to configure various things.
I already did this and created a `ventoy.json` config, which goes together with a bunch of other files.

> [!NOTE]
> This pre-recorded configuration expects the following paths from the steps above:
> ```
> /ISO/Tools/MokManager.efi
> /ISO/Windows/Win11_25H2_English_x64.iso
> /ISO/Windows/Win11_25H2_English_Arm64.iso
> ```

To apply all this, **copy the `usb-overlay` directory's contents from this repo to the root of the `Ventoy` partition.**

Here is a description of the different parts:

* `ventoy/ventoy.json`: The Ventoy configuration file created with `VentoyPlugson.exe`.
  It references the ISO images and scripts by path, so don't forget to keep it in sync.
* `ventoy/themes`: Ventoy themes, see https://github.com/ventoy/Ventoy/wiki/Theme-Development
* `scripts/unattended-*.xml`: A bunch of unattended XML scripts to streamline Windows installation
  (with more or less opinionated choices, see below).

## Debloating with Winhance

One of the answer files that we can reinstall from (see above) is `usb-overlay/scripts/unattended-debloated.xml`.
This file is created with [Winhance](https://winhance.net), which is a powerful utility that allows configuring how
to debloat and configure Windows.

The `unattended-debloated.xml` file can be imported in Winhance to edit and re-export as needed.

It contains, among other things:

* a bunch of bloat software to remove
* configuration for lots of Windows features and settings (in particular disabling annoying things like ads)
* basic autounattend configuration to go through the Windows installation process faster
  (no T&C, language/region settings, etc.)
* a post-install script that pre-downloads the `setup` folder from this repository, to make it easier to install 
  software after the Windows re-installation

# Using the Ventoy disk

## Troubleshooting Secure Boot

On machines with Secure Boot enabled, Ventoy might fail to boot with a message like:

```
Verification Failed: (0x1A) Security Violation
```

You'll need to enroll Ventoy's key as a trusted key in the Machine Owner Key (MOK) database.

1. Press enter on the error screen
2. Two things might happen here
   * You get the UEFI key management screen: go to the next step
   * You get a BitLocker-related error asking you to perform BitLocker recovery. See the BitLocker section below.
3. Press any key on the Shim UEFI key management screen
4. Select `Enroll key from disk` and press Enter
5. Select `VTOYEFI` and press Enter
6. Select `ENROLL_THIS_KEY_IN_MOKMANAGER.cer` and press Enter
7. Accept the enrollment on one or more screens
8. When back to the MOK management screen, select `Reboot`

### BitLocker recovery

When trying to enroll the Ventoy key, sometimes BitLocker gets in the way and asks you to perform a recovery.

1. Go to https://account.microsoft.com/devices/recoverykey in your MS account
2. Find the recovery key for your device (the Recovery Key ID mentioned in the error screen helps identify the key)
3. Enter the recovery key in the BitLocker recovery screen

### Working around Dell's Secure Boot issues

On some Dell laptops, Secure Boot might be trickier and prevent Ventoy not only from booting, but also from enrolling 
the key. Normally the MOK Manager is started to allow enrolling the key, but even this fails sometimes. To work around 
this:

1. Disable Secure Boot temporarily in the BIOS of the target machine
2. Now that you can boot with Ventoy, boot on the MokManager.efi file instead of an ISO, and use it to enroll the key.
   This file was copied from the `VTOYEFI` partition of the Ventoy USB drive (under `<drive>:\EFI\BOOT`) to the `ISO` 
   folder of the regular `Ventoy` partition.
3. Re-enable Secure Boot in the BIOS
4. Reboot the machine and verify that Ventoy is now bootable

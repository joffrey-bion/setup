# Winhance config

The [`winhance.config`](config.winhance) file contains our desired Winhance configuration.

It contains a bunch of custom Windows settings, as well as a list of bloatware to remove.

## Editing the config

The checked-in config file is maintained via the Winhance UI.

1. Install [Winhance](https://winhance.net/) (`irm "https://get.winhance.net" | iex`)
2. Start Winhance
3. Switch to `Builder` mode and choose _"A saved Winhance config file or answer file"_
4. Select the `winhance.config` file from this repo
5. Make the changes in the UI
6. Save the config and overwrite the `winhance.config` file
7. Commit the changes

Some things of note when configuring:

* Winget's `msstore` source (for correct `winget install` behavior) requires setting
  _Customizations > Time, region and language > Home Location_ to some non-empty value.

## Using the config

### Apply to the current machine

You can apply the `winhance.config` to the current machine by using the `Config import` feature from the UI.

Select all changes you want to apply and confirm.

### Generate an XML answer file for future fresh installs

A `unattend.xml` answer file usable in a bootable USB drive can be generated directly from the checked in
config by running the Winhance CLI:

```powershell
$winhanceExe = Join-Path $env:ProgramFiles 'Winhance\Winhance.exe'
& $winhanceExe --config .\winhance.config --generate-autounattend unattend.xml
```

> [!NOTE]
> This is what we do in [prepare-usb-overlay.ps1](../ventoy/prepare-usb-overlay.ps1)

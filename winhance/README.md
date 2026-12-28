# Winhance config

The [`winhance.config`](config.winhance) file is maintained via Winhance.
It can be imported, modified via the UI, and exported.

Some things of note when configuring:

* Winget's `msstore` source requires setting _Customizations > Time, region and language > Home Location_

## Auto-unattend.xml generation

The answer file used to build the Ventoy USB drive is generated directly from the checked in
config by [`prepare-usb-overlay.ps1`](../ventoy/prepare-usb-overlay.ps1) (in the `ventoy` folder),
which invokes the Winhance CLI.

# Winhance config

The [`winhance.config`](config.winhance) file is maintained via Winhance.
It can be imported, modified via the UI, and exported.

Some things of note when configuring:

* Winget's `msstore` source requires setting _Customizations > Time, region and language > Home Location_

## Auto-unattend.xml generation

The [generate-autounattend.ps1](generate-autounattend.ps1) script generates 
[`unattended-winhance.xml`](unattended-winhance.xml) from the checked in config. This answer file can then be used to
build or update a Ventoy USB drive.

# Testing

Use `./test-vm-install.ps1` to automatically set up a VM for testing the Windows re-install flow.

THe script will:

1. Cleanup potential leftover VMs
2. Create a new VM
3. Create a new Ventoy disk image, or update an existing one
4. Attach the Ventoy disk to the VM
5. Start the VM

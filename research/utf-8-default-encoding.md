# UTF-8 code page for shells

By default, Windows uses the Cp-1252 code page in `cmd.exe` and `powershell.exe`, making modern terminal applications
print garbled output.

This can be customized with some "Beta" feature (can you believe this!) through the UI, if you like adventures:

<img width="1168" height="866" alt="image" src="https://github.com/user-attachments/assets/7ed56305-c096-4bd1-94a3-a09723038be4" />

There are technically a few registry values we can edit for this, but they're undocumented:

```  
HKLM:\SYSTEM\CurrentControlSet\Control\Nls\CodePage > ACP
HKLM:\SYSTEM\CurrentControlSet\Control\Nls\CodePage > OEMCP
HKLM:\SYSTEM\CurrentControlSet\Control\Nls\CodePage > MACCP
```

Setting them to 65001 does the job (after a restart).
# Remove site-packages noise from SYSTEM PATH
#Requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'
$regPath = 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'

$key  = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($regPath, $true)
$kind = $key.GetValueKind('Path')
$raw  = $key.GetValue('Path', $null, 'DoNotExpandEnvironmentNames')

if ($kind -ne 'ExpandString') {
    throw "Expected REG_EXPAND_SZ, got $kind"
}

$entries = $raw -split ';'
$kept    = $entries | Where-Object { $_ -notmatch 'lib\\\\site-packages$' }
$new     = $kept -join ';'

if ($raw -eq $new) {
    Write-Host "Nothing to remove."
    exit 0
}

Write-Host "Removing $($entries.Count - $kept.Count) entry/entries"
$entries | Where-Object { $_ -match 'lib\\\\site-packages$' } | ForEach-Object { Write-Host "  [-] $_" -ForegroundColor Red }
$kept    | Where-Object { $_ -match 'python' } | ForEach-Object { Write-Host "  [+] $_" -ForegroundColor Green }

$stamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path $PSScriptRoot "PATH-sys-sitepkgs-$stamp.reg"
& reg.exe export "HKLM\$regPath" $backup /y | Out-Null
Write-Host "Backup: $backup"

$key.SetValue('Path', $new, [Microsoft.Win32.RegistryValueKind]::ExpandString)
$key.Close()
Write-Host "Done. Open a new terminal for it to take effect."
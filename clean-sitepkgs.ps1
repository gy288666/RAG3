$ErrorActionPreference = 'Stop'
$regPath = 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
$key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($regPath, $true)
$raw = $key.GetValue('Path', $null, 'DoNotExpandEnvironmentNames')
$entries = $raw -split ';'
$kept = $entries | Where-Object { $_ -notmatch 'lib\\site-packages$' }
$new = $kept -join ';'
if ($raw -ne $new) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backup = Join-Path $PSScriptRoot "PATH-sys-sitepkgs-$stamp.reg"
    reg.exe export "HKLM\$regPath" $backup /y | Out-Null
    $key.SetValue('Path', $new, [Microsoft.Win32.RegistryValueKind]::ExpandString)
    Write-Host "Removed $($entries.Count - $kept.Count) entries. Backup: $backup"
} else {
    Write-Host "Nothing to remove."
}
$key.Close()
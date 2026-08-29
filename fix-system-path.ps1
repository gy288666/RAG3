# Fix corrupted entries in system PATH (stray double quotes).
#
# Background: the machine PATH contains a lone `"` entry and a Maven path copy
# ending in `bi"`. When cmd.exe parses PATH and hits the unterminated quote,
# every entry after it is silently ignored -- including E:\node_modules.
# Result: child processes cannot find node.exe, so npm package install scripts
# (esbuild, playwright, ...) fail with "'node' is not recognized".
#
# Run as Administrator. A .reg backup is written before any change.

#Requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'

$regPath = 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'

# Entries to delete, matched exactly against the UNEXPANDED raw value.
$badEntries = @('"', '%MAVEN_HOME%\bi"')

# --- 1. Read raw value ---
# DoNotExpandEnvironmentNames is required, otherwise %MAVEN_HOME% and friends
# would be expanded to literal paths and written back that way permanently.
$key  = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($regPath, $false)
$kind = $key.GetValueKind('Path')
$raw  = $key.GetValue('Path', $null, 'DoNotExpandEnvironmentNames')
$key.Close()

if ($kind -ne 'ExpandString') {
    throw "Expected PATH to be REG_EXPAND_SZ but found $kind. Aborting."
}

Write-Host "Current system PATH length: $($raw.Length)" -ForegroundColor Cyan

# --- 2. Backup ---
$stamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path $PSScriptRoot "PATH-backup-$stamp.reg"
& reg.exe export "HKLM\$regPath" $backup /y | Out-Null
Write-Host "Backup written to: $backup" -ForegroundColor Green

# --- 3. Filter ---
$kept    = @()
$removed = @()

foreach ($e in ($raw -split ';')) {
    if ($badEntries -contains $e) { $removed += $e } else { $kept += $e }
}

if ($removed.Count -eq 0) {
    Write-Host "No corrupted entries found. PATH may already be fixed. No changes made." -ForegroundColor Yellow
    exit 0
}

Write-Host ""
Write-Host "Will remove $($removed.Count) entry/entries:" -ForegroundColor Yellow
foreach ($r in $removed) { Write-Host "  [$r]" -ForegroundColor Red }

# Safety check: a valid Maven bin path must survive.
$mavenOk = ($kept -contains '%MAVEN_HOME%\bin') -or ($kept | Where-Object { $_ -match 'apache-maven.*\\bin$' })
if (-not $mavenOk) {
    throw "Safety check failed: no valid Maven bin path would remain. Aborting."
}

$newRaw = $kept -join ';'

# Safety check: no quote characters may remain.
if ($newRaw.Contains([char]34)) {
    throw "Safety check failed: result still contains a double quote. Aborting."
}

Write-Host ""
Write-Host "New PATH length: $($newRaw.Length)  (was $($raw.Length))" -ForegroundColor Cyan

# --- 4. Confirm ---
Write-Host ""
$answer = Read-Host "Type yes to write these changes"
if ($answer -ne 'yes') {
    Write-Host "Cancelled. No changes made." -ForegroundColor Yellow
    exit 0
}

# --- 5. Write back, preserving REG_EXPAND_SZ ---
$key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($regPath, $true)
$key.SetValue('Path', $newRaw, [Microsoft.Win32.RegistryValueKind]::ExpandString)
$key.Close()

Write-Host ""
Write-Host "Done." -ForegroundColor Green
Write-Host "Open a NEW terminal and verify (this one still has the old PATH):" -ForegroundColor Cyan
Write-Host '    cmd /c "node --version"' -ForegroundColor White
Write-Host ""
Write-Host "To roll back:  reg import `"$backup`"" -ForegroundColor DarkGray

# Loads Agent-JUJU .env into the current PowerShell process env. Silent: never prints values.
# Usage: . "$env:USERPROFILE\.claude\skills\agent-juju\scripts\load-env.ps1" -Target qa|preprod
# Same credentials for QA and preprod. With -Target preprod, every *_URL host
# qainternal.yosicare.com is rewritten to preprodinternal.yosicare.com (all internal portals).
param([ValidateSet('qa','preprod')][string]$Target = 'qa')
$envFile = Join-Path $env:USERPROFILE '.claude\agent-juju\.env'
if (-not (Test-Path $envFile)) { Write-Error "Missing $envFile"; return }
$n = 0
Get-Content $envFile | ForEach-Object {
  $line = $_.Trim()
  if ($line -eq '' -or $line.StartsWith('#') -or -not $line.Contains('=')) { return }
  $i = $line.IndexOf('='); $k = $line.Substring(0,$i).Trim(); $v = $line.Substring($i+1).Trim().Trim('"').Trim("'")
  if ($v -eq '') { return }
  if ($Target -eq 'preprod' -and $k -like '*_URL') {
    $v = $v -replace 'qainternal\.yosicare\.com', 'preprodinternal.yosicare.com'
    $v = $v -replace 'qaportal\.yosicare\.com', 'preprodportal.yosicare.com'
  }
  [Environment]::SetEnvironmentVariable($k, $v, 'Process'); $n++
}
$env:JUJU_TARGET = $Target
$env:JUJU_CHECK_PASSWORD_URL = if ($Target -eq 'preprod') { 'https://preprodinternal.yosicare.com/onboard/check_password.php' } else { 'https://qainternal.yosicare.com/onboard/check_password.php' }
Write-Output "Loaded $n variables for target '$Target' (values hidden)."

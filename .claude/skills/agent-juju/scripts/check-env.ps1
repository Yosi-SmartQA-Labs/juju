# Reports which Agent-JUJU env vars are SET or MISSING. Never prints values.
$envFile = Join-Path $env:USERPROFILE '.claude\agent-juju\.env'
if (-not (Test-Path $envFile)) { Write-Output "MISSING FILE: $envFile"; exit 1 }
$missing = 0
Get-Content $envFile | ForEach-Object {
  $line = $_.Trim()
  if ($line -eq '' -or $line.StartsWith('#') -or -not $line.Contains('=')) { return }
  $i = $line.IndexOf('='); $k = $line.Substring(0,$i).Trim(); $v = $line.Substring($i+1).Trim()
  if ($v -eq '') { Write-Output ("MISSING  {0}" -f $k); $missing++ } else { Write-Output ("SET      {0}" -f $k) }
}
Write-Output "--- $missing missing"

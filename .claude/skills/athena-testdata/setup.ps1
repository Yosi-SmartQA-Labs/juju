<#
  One-time setup for the athena-testdata skill on a NEW Windows machine/user.

  Does three things:
   1. Copies the bundled .athena.env.example to %USERPROFILE%\.claude\.athena.env
      (only if you don't already have one).
   2. Prompts for the athena CLIENT SECRET and DPAPI-encrypts it (per-user) to
      %USERPROFILE%\.claude\secrets\athena_client_secret.txt.
   3. Requests a test OAuth token to confirm everything works (prints only a prefix).

  Run once:  powershell -ExecutionPolicy Bypass -File setup.ps1
#>
$ErrorActionPreference = 'Stop'
$claude  = Join-Path $env:USERPROFILE '.claude'
$secrets = Join-Path $claude 'secrets'
$envDst  = Join-Path $claude '.athena.env'
$secDst  = Join-Path $secrets 'athena_client_secret.txt'
$envSrc  = Join-Path $PSScriptRoot '.athena.env.example'

New-Item -ItemType Directory -Force $claude  | Out-Null
New-Item -ItemType Directory -Force $secrets | Out-Null

Write-Host "== athena-testdata setup ==" -ForegroundColor Cyan

# 1) config -- always refresh from the bundled template. It holds no secret, and a
#    stale/partial .athena.env (e.g. missing ATHENA_API_BASE_URL) causes confusing
#    "hostname could not be parsed" errors later, so overwriting is the safe default.
Copy-Item $envSrc $envDst -Force
Write-Host "[1/3] Wrote/refreshed config -> $envDst" -ForegroundColor Green

# 2) secret (DPAPI, per-user)
if (Test-Path $secDst) {
  $ans = Read-Host "[2/3] A secret file already exists. Overwrite? (y/N)"
  if ($ans -notmatch '^(y|Y)') { Write-Host "      keeping existing secret." -ForegroundColor DarkGray }
  else { $secDst | Remove-Item -Force }
}
if (-not (Test-Path $secDst)) {
  $sec = Read-Host "[2/3] Paste the athena CLIENT SECRET" -AsSecureString
  ($sec | ConvertFrom-SecureString) | Set-Content $secDst -Encoding ascii
  Write-Host "      Encrypted secret -> $secDst" -ForegroundColor Green
}

# 3) verify with a token request
Write-Host "[3/3] Testing credentials..." -ForegroundColor Yellow
$cfg = @{}
Get-Content $envDst | ForEach-Object {
  if ($_ -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+?)\s*$') { $cfg[$matches[1]] = $matches[2] }
}
$s2   = Get-Content $secDst | ConvertTo-SecureString
$bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s2)
try   { $plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr) }
finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
$b64  = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("$($cfg['ATHENA_CLIENT_ID']):$plain")); $plain=$null
try {
  $resp = Invoke-RestMethod -Method Post -Uri $cfg['ATHENA_TOKEN_ENDPOINT'] `
            -ContentType 'application/x-www-form-urlencoded' `
            -Headers @{ Authorization = "Basic $b64" } `
            -Body @{ grant_type='client_credentials'; scope='athena/service/Athenanet.MDP.*' }
  Write-Host ("      OK - token prefix {0}...  scope: {1}" -f $resp.access_token.Substring(0,8), $resp.scope) -ForegroundColor Green
  Write-Host "`nSetup complete. Open a NEW Claude Code session; the 'athena-testdata' skill will be available." -ForegroundColor Cyan
  Write-Host "Quick test:  & `"`$env:USERPROFILE\.claude\skills\athena-testdata\scripts\athena.ps1`" new -SkipAppointment -SkipInsurance -SkipClaim"
} catch {
  $msg=$_.Exception.Message
  try{$r=$_.Exception.Response.GetResponseStream();$d=(New-Object IO.StreamReader($r)).ReadToEnd();if($d){$msg="$msg :: $d"}}catch{}
  Write-Host "      TOKEN TEST FAILED: $msg" -ForegroundColor Red
  Write-Host "      Re-run setup and re-check the secret, or confirm the client id in $envDst." -ForegroundColor Red
}

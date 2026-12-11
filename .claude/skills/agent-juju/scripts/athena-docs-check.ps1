# READ-ONLY: list a patient's documents in athena sandbox (all classes) created on/after a date.
# Reuses athena-testdata auth (~/.claude/.athena.env + DPAPI secret). Never prints token/secret/document bytes.
# Usage: powershell -ExecutionPolicy Bypass -File athena-docs-check.ps1 -PatientId 77989 -DepartmentId 1 [-Since 12/09/2026] [-PracticeId 1959031]
param([Parameter(Mandatory)][string]$PatientId, [Parameter(Mandatory)][string]$DepartmentId, [string]$Since = (Get-Date -Format 'MM/dd/yyyy'), [string]$PracticeId = '1959031')
$ErrorActionPreference = 'Stop'
$base = Join-Path $env:USERPROFILE '.claude'
$cfg = @{}
Get-Content (Join-Path $base '.athena.env') | ForEach-Object { if ($_ -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+?)\s*$') { $cfg[$matches[1]] = $matches[2] } }
$sec  = Get-Content (Join-Path $base 'secrets\athena_client_secret.txt') | ConvertTo-SecureString
$bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
try { $cs = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
$b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("$($cfg['ATHENA_CLIENT_ID']):$cs")); $cs = $null
$tok = (Invoke-RestMethod -Method Post -Uri $cfg['ATHENA_TOKEN_ENDPOINT'] -ContentType 'application/x-www-form-urlencoded' -Headers @{ Authorization = "Basic $b64" } -Body @{ grant_type = 'client_credentials'; scope = 'athena/service/Athenanet.MDP.*' }).access_token
$b64 = $null
$hdr = @{ Authorization = "Bearer $tok" }
$api = $cfg['ATHENA_API_BASE_URL']
$sinceDt = [datetime]::ParseExact($Since, 'MM/dd/yyyy', $null)
$r = Invoke-RestMethod -Uri "$api/v1/$PracticeId/patients/$PatientId/documents?departmentid=$DepartmentId&limit=500" -Headers $hdr
$docs = @($r.documents)
"total documents returned: $($docs.Count) (filter since $Since)"
foreach ($d in ($docs | Sort-Object { [long]$_.documentid })) {
  $when = @($d.createddatetime, $d.createddate, $d.documentdate, $d.lastmodifieddatetime) | Where-Object { $_ } | Select-Object -First 1
  $keep = $true; try { $keep = ([datetime]::Parse(($when -split ' ')[0]) -ge $sinceDt) } catch {}
  if ($keep) {
    $desc = @($d.description, $d.documentdescription, $d.documenttypedescription, $d.internalnote) | Where-Object { $_ } | Select-Object -First 1
    "{0} | class={1} sub={2} type={3} route={4} status={5} dept={6} when={7} | {8}" -f $d.documentid, $d.documentclass, $d.documentsubclass, $d.documenttypeid, $d.documentroute, $d.status, $d.departmentid, $when, $desc
  }
}
if ($env:JUJU_DOC_FIELDS) { "fields: " + (($docs | Select-Object -First 1).PSObject.Properties.Name -join ',') }

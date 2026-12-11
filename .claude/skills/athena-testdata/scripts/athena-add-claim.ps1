<#
.SYNOPSIS
  Create a claim for an EXISTING athena patient. Patient must already have
  primary insurance (athena requires it for a claim).

  Provider auto-falls back to any valid billable provider in the department if
  the chosen one is rejected. Uses a unitamount fee (dept fee schedules vary).

.EXAMPLE
  .\athena-add-claim.ps1 -PatientId 72216
.EXAMPLE
  .\athena-add-claim.ps1 -PatientId 72216 -ProcedureCode 10021 -DiagnosisCode Z00.00 -Fee 250 -ProviderId 101
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$PatientId,
  [string]$ProcedureCode = '99213',
  [string]$DiagnosisCode = 'Z00.00',
  [string]$Fee           = '175.00',
  [string]$ProviderId    = 'auto',        # specific id, or 'auto' to pick a billable provider
  [string]$DepartmentId,                  # blank => patient's department
  [string]$PracticeId    = '1959031'
)
$ErrorActionPreference='Stop'
$base="$env:USERPROFILE\.claude"; $cfg=@{}
Get-Content "$base\.athena.env" | %{ if($_ -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+?)\s*$'){$cfg[$matches[1]]=$matches[2]} }
$sec=Get-Content "$base\secrets\athena_client_secret.txt"|ConvertTo-SecureString
$b=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
try{$clientSecret=[Runtime.InteropServices.Marshal]::PtrToStringAuto($b)}finally{[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b)}
$b64=[Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("$($cfg['ATHENA_CLIENT_ID']):$clientSecret")); $clientSecret=$null
$tok=(Invoke-RestMethod -Method Post -Uri $cfg['ATHENA_TOKEN_ENDPOINT'] -ContentType 'application/x-www-form-urlencoded' -Headers @{Authorization="Basic $b64"} -Body @{grant_type='client_credentials';scope='athena/service/Athenanet.MDP.*'}).access_token
$api=$cfg['ATHENA_API_BASE_URL']; $H=@{Authorization="Bearer $tok"}
function Call($m,$p,$body){
  try {
    if($m -eq 'GET'){ Invoke-RestMethod -Method GET -Uri "$api$p" -Headers $H }
    else { Invoke-RestMethod -Method $m -Uri "$api$p" -Headers $H -ContentType 'application/x-www-form-urlencoded' -Body $body }
  } catch {
    $msg=$_.Exception.Message
    try{$s=$_.Exception.Response.GetResponseStream();$d=(New-Object IO.StreamReader($s)).ReadToEnd();if($d){$msg="$msg :: $d"}}catch{}
    throw "athena $m $p failed: $msg"
  }
}
function Get-One { param($o) if($null -ne $o -and ($o.PSObject.Properties.Name -contains 'value') -and $o.value){return $o.value[0]}; $o }

$pt   = Call 'GET' "/v1/$PracticeId/patients/$PatientId" $null
$dept = if($DepartmentId){$DepartmentId}elseif($pt.departmentid){$pt.departmentid}else{$pt.primarydepartmentid}
Write-Host ("Patient {0}: {1} {2}  dept={3}" -f $PatientId,$pt.firstname,$pt.lastname,$dept) -ForegroundColor Cyan

# candidate providers: preferred first, then billable providers in dept's group
$deptObj = Get-One (Call 'GET' "/v1/$PracticeId/departments/$dept" $null)
$grp = "$($deptObj.providergroupid)"
$billable = (Call 'GET' "/v1/$PracticeId/providers?departmentid=$dept&showallproviderids=true" $null).providers |
  Where-Object { $_.billable -eq $true -and ($_.providergrouplist -contains $grp) } | ForEach-Object { "$($_.providerid)" } | Select-Object -Unique
$cands = @()
if($ProviderId -and $ProviderId -ne 'auto'){ $cands += $ProviderId }
$cands += ($billable | Where-Object { $_ -notin $cands })

$charges = '[{"procedurecode":"' + $ProcedureCode + '","icd10code1":"' + $DiagnosisCode + '","units":"1","unitamount":"' + $Fee + '"}]'
$retry = 'not active|provider group|does not exist|is deleted|Supervising provider|not valid|invalid provider'
$claimId=$null
foreach($prov in $cands){
  try {
    Write-Host ("Creating claim proc=$ProcedureCode dx=$DiagnosisCode fee=$Fee provider=$prov") -ForegroundColor Yellow
    $c = Call 'POST' "/v1/$PracticeId/claims" @{ patientid=$PatientId; departmentid=$dept; renderingproviderid=$prov; supervisingproviderid=$prov; claimcharges=$charges }
    $claimId = ($c.claimids -join ','); $used=$prov
    Write-Host ("===== CLAIM CREATED =====  claimid=$claimId  provider=$prov  success=$($c.success)") -ForegroundColor Green
    break
  } catch {
    if("$_" -match $retry){ Write-Host "  provider $prov rejected, trying next..." -ForegroundColor DarkYellow; continue }
    throw
  }
}
if(-not $claimId){ throw "Could not create claim with any billable provider in dept $dept (patient may lack primary insurance)." }
$tok=$null

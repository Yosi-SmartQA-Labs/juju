<#
.SYNOPSIS
  Add a primary (or secondary) insurance to an EXISTING athena patient.
  Policyholder defaults to "self" using the patient's own name/sex/dob.

.EXAMPLE
  .\athena-add-insurance.ps1 -PatientId 72205
.EXAMPLE
  # secondary insurance, specific package + member id:
  .\athena-add-insurance.ps1 -PatientId 72205 -InsurancePackageId 37821 -SequenceNumber 2 -MemberId W123456789
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$PatientId,
  [string]$InsurancePackageId = '1352',     # 1352 = AETNA
  [string]$MemberId,                         # blank => random
  [ValidateSet('1','2','3')][string]$SequenceNumber = '1',   # 1 = primary
  [string]$PracticeId = '1959031'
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
function G($p){ Invoke-RestMethod -Method GET  -Uri "$api$p" -Headers $H }
function P($p,$body){ Invoke-RestMethod -Method POST -Uri "$api$p" -Headers $H -ContentType 'application/x-www-form-urlencoded' -Body $body }

if(-not $MemberId){ $MemberId = 'W' + ('{0:000000000}' -f (Get-Random -Min 1 -Max 999999999)) }
$pt = G "/v1/$PracticeId/patients/$PatientId"
Write-Host ("Patient {0}: {1} {2} ({3})  adding pkg {4} seq {5} member {6}" -f $PatientId,$pt.firstname,$pt.lastname,$pt.sex,$InsurancePackageId,$SequenceNumber,$MemberId) -ForegroundColor Yellow
$ins = P "/v1/$PracticeId/patients/$PatientId/insurances" @{
  insurancepackageid=$InsurancePackageId; insuranceidnumber=$MemberId
  sequencenumber=$SequenceNumber; relationshiptoinsuredid='1'
  insurancepolicyholderfirstname=$pt.firstname; insurancepolicyholderlastname=$pt.lastname
  insurancepolicyholdersex=$pt.sex; insurancepolicyholderdob=$pt.dob
}
Write-Host "===== INSURANCE ADDED =====" -ForegroundColor Green
$ins | Select-Object insuranceid,insuranceplanname,insurancetype,insuranceidnumber,sequencenumber,relationshiptoinsured,insurancepolicyholder | Format-List
$tok=$null

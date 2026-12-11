<#
.SYNOPSIS
  Set / verify a patient's Privacy Information (Privacy Notice, and optionally the
  Release of Billing Information and Assignment of Benefits e-signature checkboxes)
  via  POST /v1/{practiceid}/patients/{patientid}/privacyinformationverified.

  This is the real "patient clicked the Privacy Notice" action. Required by athena:
  signaturedatetime, departmentid, signaturename.

.EXAMPLE
  .\athena-privacy.ps1 -PatientId 74091
.EXAMPLE
  .\athena-privacy.ps1 -PatientId 74091 -DepartmentId 159 -SignatureName "Richard Test" -PatientSignature -InsuredSignature
.EXAMPLE
  # just read the current status:
  .\athena-privacy.ps1 -PatientId 74091 -Show
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$PatientId,
  [string]$DepartmentId,                         # blank => patient's department
  [string]$SignatureName,                        # blank => patient's "First Last"
  [string]$SignatureDateTime,                    # blank => now (MM/dd/yyyy HH:mm:ss)
  [bool]$PrivacyNotice = $true,                  # set the Privacy Notice checkbox
  [switch]$PatientSignature,                     # also set Release of Billing Information
  [switch]$InsuredSignature,                     # also set Assignment of Benefits
  [switch]$Show,                                 # only GET current status, no update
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
function Call($m,$p,$body){
  try { if($m -eq 'GET'){ Invoke-RestMethod -Method GET -Uri "$api$p" -Headers $H } else { Invoke-RestMethod -Method $m -Uri "$api$p" -Headers $H -ContentType 'application/x-www-form-urlencoded' -Body $body } }
  catch { $msg=$_.Exception.Message; try{$s=$_.Exception.Response.GetResponseStream();$d=(New-Object IO.StreamReader($s)).ReadToEnd();if($d){$msg=$d}}catch{}; throw "athena $m $p failed: $msg" }
}
function Get-One { param($o) if($null -ne $o -and ($o.PSObject.Properties.Name -contains 'value') -and $o.value){return $o.value[0]}; $o }

$pt   = Get-One (Call 'GET' "/v1/$PracticeId/patients/$PatientId" $null)
$dept = if($DepartmentId){$DepartmentId}elseif($pt.departmentid){$pt.departmentid}else{$pt.primarydepartmentid}
$name = if($SignatureName){$SignatureName}else{"$($pt.firstname) $($pt.lastname)"}
$when = if($SignatureDateTime){$SignatureDateTime}else{ (Get-Date).ToString('MM/dd/yyyy HH:mm:ss',[cultureinfo]::InvariantCulture) }
Write-Host ("Patient {0}: {1} {2}  dept={3}" -f $PatientId,$pt.firstname,$pt.lastname,$dept) -ForegroundColor Cyan

if(-not $Show){
  $form = @{ departmentid=$dept; signaturename=$name; signaturedatetime=$when }
  if($PrivacyNotice)    { $form['privacynotice']='true' }
  if($PatientSignature) { $form['patientsignature']='true' }
  if($InsuredSignature) { $form['insuredsignature']='true' }
  Write-Host ("Setting privacy: notice={0} patientsig={1} insuredsig={2}  signer='{3}' at {4}" -f $PrivacyNotice,[bool]$PatientSignature,[bool]$InsuredSignature,$name,$when) -ForegroundColor Yellow
  $r = Call 'POST' "/v1/$PracticeId/patients/$PatientId/privacyinformationverified" $form
  Write-Host ("  -> success={0}" -f $r.success) -ForegroundColor Green
}

$st = Call 'GET' "/v1/$PracticeId/patients/$PatientId/privacyinformationverified?departmentid=$dept" $null
Write-Host "===== PRIVACY STATUS =====" -ForegroundColor Cyan
[pscustomobject]@{
  PatientId               = $PatientId
  Department              = $dept
  CheckboxesConfigured    = $st.checkboxesconfigured
  PrivacyNoticeOnFile     = $st.privacynotice.isprivacynoticeonfile
  PrivacyNoticeGivenDate  = $st.privacynotice.privacynoticegivendate
  PatientSignatureOnFile  = $st.patientsignature.ispatientsignatureonfile
  InsuredSignatureOnFile  = $st.insuredsignature.isinsuredsignatureonfile
} | Format-List
$tok=$null

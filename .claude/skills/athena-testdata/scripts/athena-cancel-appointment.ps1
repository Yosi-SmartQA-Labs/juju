<#
.SYNOPSIS
  Cancel an existing athena appointment (sets appointmentstatus = 'x').

.EXAMPLE
  .\athena-cancel-appointment.ps1 -AppointmentId 21552896
.EXAMPLE
  .\athena-cancel-appointment.ps1 -AppointmentId 21552896 -PatientId 72229 -Reason "Patient no-show"
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$AppointmentId,
  [string]$PatientId,                       # blank => auto-derived from the appointment
  [string]$Reason = 'Cancelled by QA test',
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
  try {
    if($m -eq 'GET'){ Invoke-RestMethod -Method GET -Uri "$api$p" -Headers $H }
    else { Invoke-RestMethod -Method $m -Uri "$api$p" -Headers $H -ContentType 'application/x-www-form-urlencoded' -Body $body }
  } catch {
    $msg=$_.Exception.Message
    try{$s=$_.Exception.Response.GetResponseStream();$d=(New-Object IO.StreamReader($s)).ReadToEnd();if($d){$msg="$msg :: $d"}}catch{}
    throw "athena $m $p failed: $msg"
  }
}

$appt = Call 'GET' "/v1/$PracticeId/appointments/$AppointmentId" $null
if(-not $PatientId){ $PatientId = "$($appt.patientid)" }
if(-not $PatientId){ throw "Appointment $AppointmentId has no patient booked (nothing to cancel). Pass -PatientId to force." }
Write-Host ("Cancelling appointment {0} ({1} {2}, patient {3})..." -f $AppointmentId,$appt.date,$appt.starttime,$PatientId) -ForegroundColor Yellow

Call 'PUT' "/v1/$PracticeId/appointments/$AppointmentId/cancel" @{ patientid=$PatientId; cancellationreason=$Reason; ignoreschedulablepermission='true' } | Out-Null

$after = Call 'GET' "/v1/$PracticeId/appointments/$AppointmentId" $null
Write-Host "===== CANCELLED =====" -ForegroundColor Green
Write-Host ("  status = {0} {1}" -f $after.appointmentstatus, $(if($after.appointmentstatus -eq 'x'){'(x = cancelled)'}else{''}))
$after | Select-Object appointmentid,patientid,date,starttime,appointmentstatus,appointmentcancelreason | Format-List
$tok=$null

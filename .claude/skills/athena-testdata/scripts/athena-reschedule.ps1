<#
.SYNOPSIS
  Reschedule an existing athena appointment to a new date/time.
  Opens a fresh slot (reusing the appointment's provider/dept/type unless overridden)
  then moves the booking via athena's /reschedule endpoint. The original
  appointment id becomes status 'x' (rescheduled); a NEW appointmentid is returned.

.EXAMPLE
  .\athena-reschedule.ps1 -AppointmentId 21552896 -NewDate 08/20/2026
.EXAMPLE
  .\athena-reschedule.ps1 -AppointmentId 21552896 -NewDate 08/20/2026 -Time 14:00 -ProviderId 71
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$AppointmentId,
  [string]$NewDate,                         # MM/dd/yyyy; blank => original date + PlusDays
  [int]$PlusDays = 7,
  [string]$Time,                            # blank => reuse original start time
  [string]$DepartmentId,                    # blank => original department
  [string]$AppointmentTypeId,               # blank => original type
  [string]$ProviderId,                      # blank => original provider
  [string]$Reason = 'Rescheduled by QA test',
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
$patientId = "$($appt.patientid)"
if(-not $patientId){ throw "Appointment $AppointmentId has no patient booked (nothing to reschedule)." }
$dept = if($DepartmentId){$DepartmentId}else{"$($appt.departmentid)"}
$type = if($AppointmentTypeId){$AppointmentTypeId}else{"$($appt.appointmenttypeid)"}
$prov = if($ProviderId){$ProviderId}else{"$($appt.providerid)"}
$time = if($Time){$Time}else{"$($appt.starttime)"}
if(-not $NewDate){ $NewDate = ([datetime]::ParseExact($appt.date,'MM/dd/yyyy',[cultureinfo]::InvariantCulture)).AddDays($PlusDays).ToString('MM/dd/yyyy',[cultureinfo]::InvariantCulture) }
Write-Host ("Rescheduling appt {0} ({1} {2}) -> {3} {4}  dept={5} provider={6} type={7}" -f $AppointmentId,$appt.date,$appt.starttime,$NewDate,$time,$dept,$prov,$type) -ForegroundColor Cyan

Write-Host "Opening new slot..." -ForegroundColor Yellow
$slot = Call 'POST' "/v1/$PracticeId/appointments/open" @{ appointmentdate=$NewDate; appointmenttime=$time; departmentid=$dept; providerid=$prov; appointmenttypeid=$type }
$newId = ($slot.appointmentids | Get-Member -MemberType NoteProperty | Select-Object -First 1).Name
if(-not $newId){ throw "No open slot returned for $NewDate $time (slot may already be taken)." }

$res = Call 'PUT' "/v1/$PracticeId/appointments/$AppointmentId/reschedule" @{ newappointmentid=$newId; patientid=$patientId; reschedulereason=$Reason; ignoreschedulablepermission='true'; nopatientcase='true' }
$newAppt = if($res.appointmentid){$res}else{ Call 'GET' "/v1/$PracticeId/appointments/$newId" $null }
Write-Host "===== RESCHEDULED =====" -ForegroundColor Green
Write-Host ("  old appt {0} -> new appt {1}" -f $AppointmentId,$newAppt.appointmentid)
$newAppt | Select-Object appointmentid,patientid,date,starttime,appointmenttype,appointmenttypeid,providerid,departmentid,appointmentstatus | Format-List
$tok=$null

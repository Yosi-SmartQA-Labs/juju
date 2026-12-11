<#
.SYNOPSIS
  Book a RETURNING appointment for an EXISTING athena patient.
  Reuses the patient's most recent appointment's type + provider + department,
  and books a new slot (default: 7 days after that appointment, or -NewDate).

.EXAMPLE
  .\athena-book-returning.ps1 -PatientId 72195
.EXAMPLE
  .\athena-book-returning.ps1 -PatientId 72195 -NewDate 08/20/2026
.EXAMPLE
  # override type/provider instead of reusing the last appointment:
  .\athena-book-returning.ps1 -PatientId 72195 -NewDate 08/20/2026 -AppointmentTypeId 2 -ProviderId 168 -DepartmentId 159
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$PatientId,
  [string]$NewDate,                       # MM/dd/yyyy; blank => reference appt date + PlusDays
  [int]$PlusDays = 7,
  [string]$Time,                          # blank => reuse reference appt time
  [string]$DepartmentId,                  # blank => patient's department
  [string]$AppointmentTypeId,             # blank => reference appt type
  [string]$ProviderId,                    # blank => reference appt provider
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
function G($p){ Call 'GET'  $p $null }
function P($p,$body){ Call 'POST' $p $body }
function U($p,$body){ Call 'PUT'  $p $body }

$pt = G "/v1/$PracticeId/patients/$PatientId"
$dept = if($DepartmentId){$DepartmentId}elseif($pt.departmentid){$pt.departmentid}else{$pt.primarydepartmentid}
Write-Host ("Patient {0}: {1} {2}  dept={3}" -f $PatientId,$pt.firstname,$pt.lastname,$dept) -ForegroundColor Cyan

$appts = (G "/v1/$PracticeId/appointments/booked?patientid=$PatientId&departmentid=$dept&startdate=01/01/2000&enddate=12/31/2035&showpast=true").appointments
if(-not $appts -and (-not $AppointmentTypeId -or -not $ProviderId)){ throw "No existing appointment for patient $PatientId; pass -AppointmentTypeId and -ProviderId explicitly." }
$ref = $appts | Sort-Object { [datetime]::ParseExact($_.date,'MM/dd/yyyy',[cultureinfo]::InvariantCulture) } | Select-Object -Last 1
if($ref){ Write-Host ("Reference appt {0}: {1} {2}  type={3} ({4})  provider={5}" -f $ref.appointmentid,$ref.date,$ref.starttime,$ref.appointmenttypeid,$ref.appointmenttype,$ref.providerid) -ForegroundColor Cyan }

$type = if($AppointmentTypeId){$AppointmentTypeId}else{"$($ref.appointmenttypeid)"}
$prov = if($ProviderId){$ProviderId}else{"$($ref.providerid)"}
$time = if($Time){$Time}elseif($ref){$ref.starttime}else{'10:30'}
if(-not $NewDate){ $NewDate = ([datetime]::ParseExact($ref.date,'MM/dd/yyyy',[cultureinfo]::InvariantCulture)).AddDays($PlusDays).ToString('MM/dd/yyyy',[cultureinfo]::InvariantCulture) }

Write-Host ("Open slot {0} {1}  dept={2} provider={3} type={4}" -f $NewDate,$time,$dept,$prov,$type) -ForegroundColor Yellow
$slot = P "/v1/$PracticeId/appointments/open" @{ appointmentdate=$NewDate; appointmenttime=$time; departmentid=$dept; providerid=$prov; appointmenttypeid=$type }
$apptId = ($slot.appointmentids | Get-Member -MemberType NoteProperty | Select-Object -First 1).Name
if(-not $apptId){ throw "No open slot returned (already taken?)." }
$booked = U "/v1/$PracticeId/appointments/$apptId" @{ patientid=$PatientId; appointmenttypeid=$type; departmentid=$dept; ignoreschedulablepermission='true'; nopatientcase='true' }
Write-Host "===== BOOKED (returning) =====" -ForegroundColor Green
$booked | Select-Object appointmentid,patientid,date,starttime,appointmenttype,appointmenttypeid,providerid,departmentid,appointmentstatus | Format-List
$tok=$null

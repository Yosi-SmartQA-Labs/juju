<#
.SYNOPSIS
  Create an Athena (preview/sandbox) test patient end-to-end:
  patient -> appointment (open slot + book) -> primary insurance -> claim.

.DESCRIPTION
  Reads non-secret config from  %USERPROFILE%\.claude\.athena.env
  Reads the DPAPI-encrypted client secret from
        %USERPROFILE%\.claude\secrets\athena_client_secret.txt
  The secret is decrypted in memory only and never printed.

  One OAuth token is fetched and CACHED for its lifetime, so the whole
  flow uses a single token request (avoids the token-endpoint 429 limit).

  First/last name are FAKE (randomly generated). Provider, department,
  appointment type, date and time are all parameters (with defaults).

.EXAMPLE
  # Everything default (Primary Care w/ Dr. Bricker tomorrow 10:30):
  .\athena-create-testdata.ps1

.EXAMPLE
  # Custom provider / type / department / date / time:
  .\athena-create-testdata.ps1 -ProviderId 145 -AppointmentTypeId 2 `
      -DepartmentId 310 -AppointmentDate 08/12/2026 -AppointmentTime 14:00

.EXAMPLE
  # Skip insurance and/or claim:
  .\athena-create-testdata.ps1 -SkipInsurance -SkipClaim
#>
[CmdletBinding()]
param(
  # --- context ---
  # Defaults to dept 159 / provider 168 (provider group 22 "6 Hills Medical Associates"):
  # the fully-configured part of the sandbox where claims can clear HOLD and the balance
  # can be transferred to the patient in athenaOne. Dept 310/provider 71 leaves claims
  # stuck in HOLD (invalid medical-group NPI, provider missing NPI/supervising).
  [string]$PracticeId        = '1959031',
  [string]$DepartmentId      = '159',
  [string]$ProviderId        = '168',       # or 'auto' to pick any active billable provider

  # --- appointment (all dynamic) ---
  [string]$AppointmentTypeId = '1291',              # 1291 = Primary Care
  [string]$AppointmentDate   = (Get-Date).AddDays(1).ToString('MM/dd/yyyy',[cultureinfo]::InvariantCulture),
  [string]$AppointmentTime   = '10:30',             # 24h HH:mm

  # --- patient (all optional: pass a value to set it, omit to auto-generate) ---
  [ValidateSet('M','F')][string]$Sex = (@('M','F') | Get-Random),
  [string]$FirstName,                               # blank => random first name
  [string]$LastName          = 'Testpatient',       # fixed last name (override as needed)
  [string]$Mobile            = '9147528040',        # default QA testing phone; pass '' for random valid NANP phone
  [string]$Email,                                   # blank => firstname@EmailDomain
  [string]$EmailDomain       = 'yopmail.com',
  [string]$Dob,                                     # blank => random adult DOB
  [string]$Address1          = '137th Cross St',
  [string]$City              = 'NEW YORK',
  [string]$State             = 'NY',
  [string]$Zip               = '10001',

  # --- insurance ---
  [string]$InsurancePackageId = '1352',             # 1352 = AETNA
  [string]$InsuranceMemberId,                       # blank => random

  # --- claim ---
  [string]$ProcedureCode     = '99213',
  [string]$DiagnosisCode     = 'Z00.00',
  [string]$Fee               = '175.00',

  # --- switches ---
  [switch]$SkipAppointment,
  [switch]$SkipInsurance,
  [switch]$SkipClaim
)

$ErrorActionPreference = 'Stop'

# ------------------------------------------------------------------ config
$base       = Join-Path $env:USERPROFILE '.claude'
$envFile    = Join-Path $base '.athena.env'
$secretFile = Join-Path $base 'secrets\athena_client_secret.txt'
if (-not (Test-Path $envFile))    { throw "Missing $envFile" }
if (-not (Test-Path $secretFile)) { throw "Missing $secretFile" }

$cfg = @{}
Get-Content $envFile | ForEach-Object {
  if ($_ -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+?)\s*$') { $cfg[$matches[1]] = $matches[2] }
}
$apiBase       = $cfg['ATHENA_API_BASE_URL']
$tokenEndpoint = $cfg['ATHENA_TOKEN_ENDPOINT']
$clientId      = $cfg['ATHENA_CLIENT_ID']
$writeScope    = 'athena/service/Athenanet.MDP.*'
$missing = @('ATHENA_API_BASE_URL','ATHENA_TOKEN_ENDPOINT','ATHENA_CLIENT_ID') | Where-Object { -not $cfg[$_] }
if ($missing) { throw "Config $envFile is missing: $($missing -join ', '). Re-run setup.ps1 to refresh it (Copy-Item the bundled .athena.env.example over $envFile)." }

# ------------------------------------------------------------------ token (cached)
$script:__tok  = $null
$script:__exp  = [datetime]::MinValue

function Get-AthenaToken {
  if ($script:__tok -and (Get-Date) -lt $script:__exp) { return $script:__tok }

  $sec  = Get-Content $secretFile | ConvertTo-SecureString
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
  try   { $clientSecret = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }

  $b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("$clientId`:$clientSecret"))
  $clientSecret = $null
  $resp = Invoke-RestMethod -Method Post -Uri $tokenEndpoint `
            -ContentType 'application/x-www-form-urlencoded' `
            -Headers @{ Authorization = "Basic $b64" } `
            -Body @{ grant_type='client_credentials'; scope=$writeScope }
  $b64 = $null
  $script:__tok = $resp.access_token
  # refresh 60s before real expiry
  $script:__exp = (Get-Date).AddSeconds([int]$resp.expires_in - 60)
  return $script:__tok
}

function Invoke-Athena {
  param(
    [string]$Method = 'GET',
    [Parameter(Mandatory)][string]$Path,
    [hashtable]$Form
  )
  $tok = Get-AthenaToken
  $uri = "$apiBase$Path"
  $hdr = @{ Authorization = "Bearer $tok" }
  try {
    if ($Method -eq 'GET') {
      return Invoke-RestMethod -Method Get -Uri $uri -Headers $hdr
    } else {
      return Invoke-RestMethod -Method $Method -Uri $uri -Headers $hdr `
               -ContentType 'application/x-www-form-urlencoded' -Body $Form
    }
  } catch {
    $msg = $_.Exception.Message
    try {
      $rs = $_.Exception.Response.GetResponseStream()
      $detail = (New-Object IO.StreamReader($rs)).ReadToEnd()
      if ($detail) { $msg = "$msg :: $detail" }
    } catch {}
    throw "Athena $Method $Path failed: $msg"
  }
}

# ------------------------------------------------------------------ name lookups (for summary)
# athena single-resource GETs sometimes wrap the object as { value: [ {...} ], Count: n }.
function Get-One { param($obj)
  if ($null -ne $obj -and ($obj.PSObject.Properties.Name -contains 'value') -and $obj.value) { return $obj.value[0] }
  return $obj
}
$script:__nameCache = @{}
function Get-DepartmentName { param([string]$Id)
  if ($script:__nameCache.ContainsKey("d$Id")) { return $script:__nameCache["d$Id"] }
  $n = try { (Get-One (Invoke-Athena -Path "/v1/$PracticeId/departments/$Id")).name } catch { $null }
  $script:__nameCache["d$Id"] = $n; $n
}
function Get-ProviderName { param([string]$Id)
  if (-not $Id) { return $null }
  if ($script:__nameCache.ContainsKey("p$Id")) { return $script:__nameCache["p$Id"] }
  $n = try { (Get-One (Invoke-Athena -Path "/v1/$PracticeId/providers/$Id")).displayname } catch { $null }
  $script:__nameCache["p$Id"] = $n; $n
}
function Get-AppointmentTypeName { param([string]$Id)
  try {
    $at = Invoke-Athena -Path "/v1/$PracticeId/appointmenttypes"
    ($at.appointmenttypes | Where-Object { "$($_.appointmenttypeid)" -eq "$Id" } | Select-Object -First 1).name
  } catch { $null }
}

# ------------------------------------------------------------------ provider resolution
# Returns billable provider ids that share department $DepartmentId's provider group,
# so they're valid as rendering/supervising providers on a claim.
function Get-BillableProviderIds {
  param([string]$DeptId)
  $dept = Invoke-Athena -Path "/v1/$PracticeId/departments/$DeptId"
  $grp  = "$($dept.providergroupid)"
  $resp = Invoke-Athena -Path "/v1/$PracticeId/providers?departmentid=$DeptId&showallproviderids=true"
  $resp.providers |
    Where-Object { $_.billable -eq $true -and ($_.providergrouplist -contains $grp) } |
    ForEach-Object { "$($_.providerid)" } | Select-Object -Unique
}

# Build an ordered candidate list: preferred provider first (unless 'auto'), then the
# rest of the billable providers as fallbacks. Retries on the transient/config errors
# athena raises when a provider isn't active/valid for the department.
$script:__provCandidates = $null
function Get-ProviderCandidates {
  param([string]$Preferred)
  if ($null -eq $script:__provCandidates) {
    $script:__provCandidates = @(Get-BillableProviderIds $DepartmentId)
  }
  $list = @()
  if ($Preferred -and $Preferred -ne 'auto') { $list += $Preferred }
  $list += ($script:__provCandidates | Where-Object { $_ -notin $list })
  ,$list
}
$ProviderRetryPattern = 'not active|provider group|does not exist|is deleted|Supervising provider|Check the provider ID|invalid provider|provider is not|is not valid|not valid'

# ------------------------------------------------------------------ fake data helpers
$FirstNames = 'James','Mary','Robert','Patricia','John','Jennifer','Michael','Linda',
              'David','Elizabeth','William','Barbara','Richard','Susan','Joseph','Sarah',
              'Thomas','Karen','Chris','Nancy','Daniel','Lisa','Matthew','Amy'
$LastNames  = 'Smith','Johnson','Williams','Brown','Jones','Garcia','Miller','Davis',
              'Rodriguez','Martinez','Wilson','Anderson','Taylor','Thomas','Moore',
              'Jackson','Martin','Lee','Walker','Hall','Allen','Young','King','Wright'

function New-FakeName { param([string]$Pool) ($Pool -split ' ' | Get-Random) }
function New-NanpPhone {
  # area: first digit 2-9; exchange: first digit 2-9; rest random
  $a = "9{0}{1}" -f (Get-Random -Min 0 -Max 10), (Get-Random -Min 0 -Max 10)
  $e = "{0}{1}{2}" -f (Get-Random -Min 2 -Max 10), (Get-Random -Min 0 -Max 10), (Get-Random -Min 0 -Max 10)
  $s = '{0:0000}' -f (Get-Random -Min 0 -Max 10000)
  "$a$e$s"
}

# ------------------------------------------------------------------ derived values
$stamp = Get-Date -Format 'MMddHHmmss'
$fn    = if ($FirstName) { $FirstName } else { $FirstNames | Get-Random }
$ln    = $LastName                                   # fixed last name (default 'Testpatient')
$email = if ($Email)  { $Email }  else { ("{0}@{1}" -f $fn.ToLower(), $EmailDomain) }  # firstname@domain
$phone = if ($Mobile) { $Mobile } else { New-NanpPhone }
if (-not $Dob) {
  $Dob = (Get-Date).AddYears(-(Get-Random -Min 22 -Max 70)).AddDays(-(Get-Random -Min 0 -Max 365)).ToString('MM/dd/yyyy',[cultureinfo]::InvariantCulture)
}
if (-not $InsuranceMemberId) { $InsuranceMemberId = 'W' + ('{0:000000000}' -f (Get-Random -Min 1 -Max 999999999)) }

Write-Host "=== Athena test-data flow (practice $PracticeId) ===" -ForegroundColor Cyan
if ($SkipInsurance -and -not $SkipClaim) {
  Write-Host "NOTE: -SkipInsurance is set but a claim was requested; athena requires primary insurance for a claim, so the claim will fail. Add -SkipClaim, or drop -SkipInsurance." -ForegroundColor DarkYellow
}

# ------------------------------------------------------------------ 1) patient
Write-Host "[1/4] Creating patient $fn $ln ($Sex)  email=$email  phone=$phone" -ForegroundColor Yellow
$pat = Invoke-Athena -Method POST -Path "/v1/$PracticeId/patients" -Form @{
  departmentid=$DepartmentId; firstname=$fn; lastname=$ln; dob=$Dob; sex=$Sex
  email=$email; mobilephone=$phone
  address1=$Address1; city=$City; state=$State; zip=$Zip
}
$patientId = $pat.patientid
Write-Host "      -> patientid = $patientId" -ForegroundColor Green

# ------------------------------------------------------------------ 2) appointment
$appointmentId = $null
$apptProvider  = $null
if (-not $SkipAppointment) {
  foreach ($prov in (Get-ProviderCandidates $ProviderId)) {
    try {
      Write-Host "[2/4] Open slot $AppointmentDate $AppointmentTime  provider=$prov type=$AppointmentTypeId" -ForegroundColor Yellow
      $slot = Invoke-Athena -Method POST -Path "/v1/$PracticeId/appointments/open" -Form @{
        appointmentdate=$AppointmentDate; appointmenttime=$AppointmentTime
        departmentid=$DepartmentId; providerid=$prov; appointmenttypeid=$AppointmentTypeId
      }
      $appointmentId = ($slot.appointmentids | Get-Member -MemberType NoteProperty | Select-Object -First 1).Name
      if (-not $appointmentId) { throw "No open slot returned (slot may already be taken)." }
      $booked = Invoke-Athena -Method PUT -Path "/v1/$PracticeId/appointments/$appointmentId" -Form @{
        patientid=$patientId; appointmenttypeid=$AppointmentTypeId; departmentid=$DepartmentId
        ignoreschedulablepermission='true'; nopatientcase='true'
      }
      $apptProvider = $prov
      $apptTypeName = $booked.appointmenttype
      Write-Host ("      -> appointmentid = {0}  provider={1}  ({2} {3} {4})" -f $appointmentId,$prov,$booked.appointmenttype,$booked.date,$booked.starttime) -ForegroundColor Green
      break
    } catch {
      if ("$_" -match $ProviderRetryPattern) {
        Write-Host "      provider $prov not usable here, trying next... ($_)" -ForegroundColor DarkYellow
        $appointmentId = $null; continue
      }
      throw
    }
  }
  if (-not $appointmentId) { throw "Could not book appointment with any active provider in dept $DepartmentId." }
} else { Write-Host "[2/4] Appointment skipped" -ForegroundColor DarkGray }

# ------------------------------------------------------------------ 3) insurance
$insuranceId = $null
if (-not $SkipInsurance) {
  Write-Host "[3/4] Adding primary insurance pkg=$InsurancePackageId member=$InsuranceMemberId" -ForegroundColor Yellow
  $ins = Invoke-Athena -Method POST -Path "/v1/$PracticeId/patients/$patientId/insurances" -Form @{
    insurancepackageid=$InsurancePackageId; insuranceidnumber=$InsuranceMemberId
    sequencenumber='1'; relationshiptoinsuredid='1'
    insurancepolicyholderfirstname=$fn; insurancepolicyholderlastname=$ln
    insurancepolicyholdersex=$Sex; insurancepolicyholderdob=$Dob
  }
  $insuranceId = $ins.insuranceid
  Write-Host ("      -> insuranceid = {0}  ({1})" -f $insuranceId,$ins.insuranceplanname) -ForegroundColor Green
} else { Write-Host "[3/4] Insurance skipped" -ForegroundColor DarkGray }

# ------------------------------------------------------------------ 4) claim
$claimId = $null
$claimProvider = $null
if (-not $SkipClaim) {
  $charges = (@(@{ procedurecode=$ProcedureCode; icd10code1=$DiagnosisCode; units='1'; unitamount=$Fee }) | ConvertTo-Json -Compress)
  # ConvertTo-Json on a single-item array can drop the [] in older PS; force array shape:
  if ($charges -notmatch '^\s*\[') { $charges = "[$charges]" }
  # Prefer the requested provider, then the one the appointment used, then fallbacks.
  $claimPref = @()
  if ($ProviderId -and $ProviderId -ne 'auto') { $claimPref += $ProviderId }
  if ($apptProvider -and $apptProvider -notin $claimPref) { $claimPref += $apptProvider }
  $claimCandidates = @($claimPref) + (@(Get-ProviderCandidates 'auto') | Where-Object { $_ -notin $claimPref })
  foreach ($prov in $claimCandidates) {
    try {
      Write-Host "[4/4] Creating claim proc=$ProcedureCode dx=$DiagnosisCode fee=$Fee provider=$prov" -ForegroundColor Yellow
      $claim = Invoke-Athena -Method POST -Path "/v1/$PracticeId/claims" -Form @{
        patientid=$patientId; departmentid=$DepartmentId
        renderingproviderid=$prov; supervisingproviderid=$prov
        claimcharges=$charges
      }
      $claimId = ($claim.claimids -join ','); $claimProvider = $prov
      Write-Host ("      -> claimid = {0}  provider={1}  (success={2})" -f $claimId,$prov,$claim.success) -ForegroundColor Green
      break
    } catch {
      if ("$_" -match $ProviderRetryPattern) {
        Write-Host "      provider $prov rejected for claim, trying next... ($_)" -ForegroundColor DarkYellow
        $claimId = $null; continue
      }
      throw
    }
  }
  if (-not $claimId) { throw "Could not create claim with any active provider in dept $DepartmentId." }
} else { Write-Host "[4/4] Claim skipped" -ForegroundColor DarkGray }

# ------------------------------------------------------------------ summary
Write-Host "`n===== SUMMARY =====" -ForegroundColor Cyan
if (-not $apptTypeName) { $apptTypeName = Get-AppointmentTypeName $AppointmentTypeId }
$deptName = Get-DepartmentName $DepartmentId
$fmt = { param($id) if ($id) { $n = Get-ProviderName $id; if ($n) { "$id - $n" } else { "$id" } } else { $null } }

[pscustomobject]@{
  PatientId       = $patientId
  Name            = "$fn $ln"
  Sex             = $Sex
  DOB             = $Dob
  Email           = $email
  Mobile          = $phone
  Department      = if ($deptName) { "$DepartmentId - $deptName" } else { "$DepartmentId" }
  AppointmentType = "$AppointmentTypeId - $apptTypeName"
  AppointmentId   = $appointmentId
  ApptDateTime    = if ($appointmentId) { "$AppointmentDate $AppointmentTime" } else { '(skipped)' }
  ApptProvider    = (& $fmt $apptProvider)
  ClaimProvider   = (& $fmt $claimProvider)
  InsuranceId     = $insuranceId
  ClaimId         = $claimId
} | Format-List

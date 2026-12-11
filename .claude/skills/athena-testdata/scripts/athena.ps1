<#
.SYNOPSIS
  One-word dispatcher for the athena test-data scripts.

  Commands:
    new         -> athena-create-testdata.ps1     (new patient [+ appt/insurance/claim])
    returning   -> athena-book-returning.ps1      (book appt for existing patient)
    reschedule  -> athena-reschedule.ps1          (move an appt to a new date/time)
    cancel      -> athena-cancel-appointment.ps1  (cancel an appt)
    insurance   -> athena-add-insurance.ps1       (add insurance to existing patient)
    claim       -> athena-add-claim.ps1           (add claim to existing patient)
    privacy     -> athena-privacy.ps1             (set/verify Privacy Notice for a patient)

  All extra parameters pass straight through to the target script.

.EXAMPLE
  .\athena.ps1 new -DepartmentId 310 -ProviderId 71 -AppointmentTypeId 6 -SkipInsurance -SkipClaim
.EXAMPLE
  .\athena.ps1 returning -PatientId 72216 -NewDate 08/22/2026 -ProviderId 101 -AppointmentTypeId 5
.EXAMPLE
  .\athena.ps1 reschedule -AppointmentId 21552896 -NewDate 08/20/2026 -Time 14:00
.EXAMPLE
  .\athena.ps1 cancel -AppointmentId 21552896
.EXAMPLE
  .\athena.ps1 insurance -PatientId 72216
.EXAMPLE
  .\athena.ps1 claim -PatientId 72216 -ProcedureCode 10021 -Fee 250
#>
# NOTE: simple param block (no CmdletBinding) so unmatched args flow into $args
param([string]$Command = 'help')

$dir = $PSScriptRoot
$map = @{
  'new'        = 'athena-create-testdata.ps1'
  'returning'  = 'athena-book-returning.ps1'
  'reschedule' = 'athena-reschedule.ps1'
  'cancel'     = 'athena-cancel-appointment.ps1'
  'insurance'  = 'athena-add-insurance.ps1'
  'claim'      = 'athena-add-claim.ps1'
  'privacy'    = 'athena-privacy.ps1'
}

$key = "$Command".ToLower()
if ($key -eq 'copay' -or $key -eq 'pastdue') {
  # UI-only payment steps (Playwright); athena-payment.ps1 takes -Type
  & (Join-Path $dir 'athena-payment.ps1') -Type $key @args
} elseif ($map.ContainsKey($key)) {
  & (Join-Path $dir $map[$key]) @args
} else {
  Write-Host "athena.ps1 - dispatcher for athena test-data scripts`n" -ForegroundColor Cyan
  Write-Host "Usage:  .\athena.ps1 <command> [params...]`n"
  Write-Host "Commands:"
  Write-Host "  new         new patient (+ optional appt/insurance/claim)"
  Write-Host "  returning   book an appointment for an existing patient  (-PatientId)"
  Write-Host "  reschedule  move an appointment to a new date/time       (-AppointmentId -NewDate)"
  Write-Host "  cancel      cancel an appointment                        (-AppointmentId)"
  Write-Host "  insurance   add insurance to an existing patient          (-PatientId)"
  Write-Host "  claim       add a claim to an existing patient            (-PatientId)"
  Write-Host "  privacy     set/verify the Privacy Notice for a patient   (-PatientId)"
  Write-Host "  copay       add insurance + copay (UI/Playwright)          (-PatientId [-Copay 25] [-Login])"
  Write-Host "  pastdue     create a past-due claim + transfer (UI)        (-PatientId [-Login])"
  Write-Host "`nExamples:"
  Write-Host "  .\athena.ps1 new -DepartmentId 310 -ProviderId 71 -AppointmentTypeId 6 -SkipInsurance -SkipClaim"
  Write-Host "  .\athena.ps1 returning -PatientId 72216 -NewDate 08/22/2026 -ProviderId 101 -AppointmentTypeId 5"
  Write-Host "  .\athena.ps1 reschedule -AppointmentId 21552896 -NewDate 08/20/2026 -Time 14:00"
  Write-Host "  .\athena.ps1 cancel -AppointmentId 21552896"
  Write-Host "  .\athena.ps1 insurance -PatientId 72216"
  Write-Host "  .\athena.ps1 claim -PatientId 72216"
  if ($key -ne 'help') { Write-Host "`nUnknown command: $Command" -ForegroundColor Red }
}

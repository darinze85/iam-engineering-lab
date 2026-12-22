<#
.SYNOPSIS
  Builds one access evidence report (Markdown) from the CSV files the Okta and Entra report scripts wrote.

.DESCRIPTION
  Written by Claude, run by the lab owner. Reads local CSV files only. It makes no API calls.
  The report uses the placeholders <okta-org> and <tenant>. It never contains an org host, tenant ID or admin name.
  User logins are listed in the exception tables because an auditor needs them, so keep the file out of the public repo.
#>
param(
  [string]$OutDir = (Join-Path $HOME 'iam-reports')
)

$ErrorActionPreference = 'Stop'

function Read-Report {
  param([string]$Name)
  $p = Join-Path $OutDir $Name
  # A report with no rows may not leave a file behind, so a missing CSV counts as empty.
  # The run files (read first) show whether the report scripts ran at all.
  if (-not (Test-Path -LiteralPath $p)) { return @() }
  return @(Import-Csv -LiteralPath $p)
}
function Read-Run {
  param([string]$Name)
  if (-not (Test-Path -LiteralPath (Join-Path $OutDir $Name))) { throw "Missing $Name. Run the Okta and Entra report scripts first." }
  return Get-Content -LiteralPath (Join-Path $OutDir $Name) -Raw | ConvertFrom-Json
}
function ConvertTo-MdTable {
  param($Rows, [string[]]$Columns)
  $rows = @($Rows)
  if ($rows.Count -eq 0) { return '_None._' }
  $out = @()
  $out += '| ' + ($Columns -join ' | ') + ' |'
  $out += '|' + (($Columns | ForEach-Object { '---' }) -join '|') + '|'
  foreach ($r in $rows) { $out += '| ' + (($Columns | ForEach-Object { [string]$r.$_ }) -join ' | ') + ' |' }
  return ($out -join "`n")
}

$okRun = Read-Run 'okta-run.json'
$enRun = Read-Run 'entra-run.json'
$okUsers = Read-Report 'okta-users-groups.csv'
$okMfa = Read-Report 'okta-mfa.csv'
$okStale = Read-Report 'okta-stale.csv'
$okRoles = Read-Report 'okta-admin-roles.csv'
$enUsers = Read-Report 'entra-users-groups.csv'
$enMfa = Read-Report 'entra-mfa.csv'
$enStale = Read-Report 'entra-stale.csv'
$enRoles = Read-Report 'entra-directory-roles.csv'

$okNoMfa = @($okMfa | Where-Object { $_.HasActiveFactor -ne 'True' })
$enNoMfa = @($enMfa | Where-Object { $_.IsMfaRegistered -ne 'True' })
$enGuests = @($enUsers | Where-Object { $_.UserType -eq 'Guest' })
$enDisabled = @($enUsers | Where-Object { $_.AccountEnabled -ne 'True' })
$okDeprov = @($okUsers | Where-Object { $_.Status -eq 'DEPROVISIONED' })
$okLive = @($okUsers | Where-Object { $_.Status -ne 'DEPROVISIONED' })

$gen = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm') + ' UTC'
$md = New-Object System.Text.StringBuilder
[void]$md.AppendLine('# Access evidence report')
[void]$md.AppendLine('')
[void]$md.AppendLine("Generated: $gen. Run by: the lab administrator. Read-only: the scripts that produced the data make GET requests and Get-* cmdlets only.")
[void]$md.AppendLine('')
[void]$md.AppendLine('## Summary')
[void]$md.AppendLine('')
[void]$md.AppendLine('| Check | Okta (`<okta-org>`) | Entra (`<tenant>`) |')
[void]$md.AppendLine('|---|---|---|')
[void]$md.AppendLine("| Accounts in scope | $($okLive.Count) (plus $($okDeprov.Count) deprovisioned) | $($enUsers.Count) ($($enGuests.Count) guests, $($enDisabled.Count) disabled) |")
[void]$md.AppendLine("| No MFA enrolled or registered | $($okNoMfa.Count) | $($enNoMfa.Count) |")
[void]$md.AppendLine("| Stale (threshold: $($okRun.StaleDays) days Okta, $($enRun.StaleDays) days Entra) | $($okStale.Count) | $($enStale.Count) |")
$okRolesCell = if ($okRun.RolesCollected -eq $false) { 'not collected' } else { "$($okRoles.Count)" }
[void]$md.AppendLine("| Admin or role assignments | $okRolesCell | $($enRoles.Count) (active and eligible) |")
[void]$md.AppendLine('')
[void]$md.AppendLine('## Privileged access')
[void]$md.AppendLine('')
[void]$md.AppendLine('### Okta admin roles')
[void]$md.AppendLine('')
if ($okRun.RolesCollected -eq $false) { [void]$md.AppendLine('_Not collected. The Read-only Administrator token was refused when reading role assignments (HTTP 403, E0000006). Use the Okta Admin Console (Security > Administrators) for this list._') }
else { [void]$md.AppendLine((ConvertTo-MdTable $okRoles @('Login', 'Role', 'RoleType', 'AssignmentType', 'Status'))) }
[void]$md.AppendLine('')
[void]$md.AppendLine('### Entra directory roles')
[void]$md.AppendLine('')
[void]$md.AppendLine((ConvertTo-MdTable $enRoles @('Principal', 'Role', 'Kind')))
[void]$md.AppendLine('')
[void]$md.AppendLine('## Exceptions')
[void]$md.AppendLine('')
[void]$md.AppendLine('### Okta: no active MFA factor')
[void]$md.AppendLine('')
[void]$md.AppendLine((ConvertTo-MdTable $okNoMfa @('Login', 'Status')))
[void]$md.AppendLine('')
[void]$md.AppendLine('### Entra: not MFA registered')
[void]$md.AppendLine('')
[void]$md.AppendLine((ConvertTo-MdTable $enNoMfa @('UserPrincipalName', 'UserType', 'IsAdmin')))
[void]$md.AppendLine('')
[void]$md.AppendLine('### Okta: stale accounts')
[void]$md.AppendLine('')
[void]$md.AppendLine((ConvertTo-MdTable $okStale @('Login', 'Status', 'LastLogin', 'Reason')))
[void]$md.AppendLine('')
[void]$md.AppendLine('### Entra: stale accounts')
[void]$md.AppendLine('')
[void]$md.AppendLine((ConvertTo-MdTable $enStale @('UserPrincipalName', 'UserType', 'AccountEnabled', 'LatestSignIn', 'Reason')))
[void]$md.AppendLine('')
[void]$md.AppendLine('### Entra: guest accounts')
[void]$md.AppendLine('')
[void]$md.AppendLine((ConvertTo-MdTable $enGuests @('UserPrincipalName', 'AccountEnabled', 'Groups')))
[void]$md.AppendLine('')
[void]$md.AppendLine('## Sources and permissions')
[void]$md.AppendLine('')
[void]$md.AppendLine("- Okta: API token created by a Read-only Administrator, so the token has that role's permissions. Endpoints: users, a user's groups, a user's factors, and a user's roles when the token is allowed to read them.")
[void]$md.AppendLine("- Entra: delegated Microsoft Graph sign-in as the lab admin with scopes $(@($enRun.Scopes) -join ', ').")
[void]$md.AppendLine('')
[void]$md.AppendLine('## Limits of this evidence')
[void]$md.AppendLine('')
[void]$md.AppendLine('- A point-in-time snapshot. It shows nothing about changes between runs.')
[void]$md.AppendLine('- Okta factors are read per user from the factors endpoint. Whether every authenticator type appears there was not checked against the console.')
[void]$md.AppendLine('- Entra sign-in activity is updated with a delay, and "no sign-in recorded" is not proof of never.')
[void]$md.AppendLine('- Break-glass accounts are expected to be stale. They are listed, not excluded.')
[void]$md.AppendLine('- Lab scale: made-up users, not a production population.')

$file = Join-Path $OutDir ("access-evidence-{0}.md" -f (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd'))
Set-Content -LiteralPath $file -Value $md.ToString()

Write-Host 'Access evidence summary'
Write-Host ("  Okta  accounts {0} (+{1} deprovisioned), no MFA {2}, stale {3}, role rows {4}" -f $okLive.Count, $okDeprov.Count, $okNoMfa.Count, $okStale.Count, $okRolesCell)
Write-Host ("  Entra accounts {0} (guests {1}, disabled {2}), no MFA {3}, stale {4}, role rows {5}" -f $enUsers.Count, $enGuests.Count, $enDisabled.Count, $enNoMfa.Count, $enStale.Count, $enRoles.Count)
Write-Host "Report written to $file"

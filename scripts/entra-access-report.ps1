<#
.SYNOPSIS
  Read-only Entra access reports: users and groups, MFA registration, stale accounts, directory roles.

.DESCRIPTION
  Written by Claude, run by the lab owner. Only Get-* cmdlets are used. Nothing is created, changed or deleted.
  Signs in with delegated permissions as the lab admin. Four read-only scopes:
    User.Read.All, Group.Read.All, AuditLog.Read.All, RoleManagement.Read.Directory
  The signed-in account also needs a role that can read reports (for example Global Reader or Reports Reader).
  Do not tick "Consent on behalf of your organization" on the consent screen.
  No tenant ID or admin name is written to any output file.

.PARAMETER StaleDays
  An account is stale when its latest sign-in (interactive or not) is older than this, or none is recorded.

.PARAMETER OutDir
  Where the CSV files go. Keep it outside the Git repo.
#>
param(
  [int]$StaleDays = 30,
  [string]$OutDir = (Join-Path $HOME 'iam-reports')
)

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$scopes = 'User.Read.All', 'Group.Read.All', 'AuditLog.Read.All', 'RoleManagement.Read.Directory'
Connect-MgGraph -Scopes $scopes -NoWelcome
$ctx = Get-MgContext
$missing = @($scopes | Where-Object { $ctx.Scopes -notcontains $_ })
if ($missing.Count -gt 0) { throw ("Missing scopes: {0}" -f ($missing -join ', ')) }
Write-Host ("Connected. Scopes: {0}" -f (($ctx.Scopes | Where-Object { $scopes -contains $_ }) -join ', '))

$nowUtc = (Get-Date).ToUniversalTime()

# Users (-All, so the report does not stop at the first page)
Write-Host 'Reading users...'
$props = 'id', 'displayName', 'userPrincipalName', 'accountEnabled', 'userType', 'createdDateTime', 'department', 'signInActivity'
$users = @(Get-MgUser -All -Property $props | Sort-Object UserPrincipalName)
Write-Host ("Users found: {0}" -f $users.Count)
$upnById = @{}
foreach ($u in $users) { $upnById[$u.Id] = $u.UserPrincipalName }

# 1. Users and groups
Write-Host 'Report 1 of 4: users and groups'
$usersGroups = foreach ($u in $users) {
  $groups = @(Get-MgUserMemberOf -UserId $u.Id -All |
      Where-Object { $_.AdditionalProperties['@odata.type'] -eq '#microsoft.graph.group' } |
      ForEach-Object { $_.AdditionalProperties['displayName'] })
  [pscustomobject]@{
    UserPrincipalName = $u.UserPrincipalName
    DisplayName       = $u.DisplayName
    UserType          = $u.UserType
    AccountEnabled    = $u.AccountEnabled
    Department        = $u.Department
    Created           = $u.CreatedDateTime
    Groups            = ($groups -join '; ')
  }
}
$usersGroups | Export-Csv -LiteralPath (Join-Path $OutDir 'entra-users-groups.csv')

# 2. MFA registration (one report call covers every user)
Write-Host 'Report 2 of 4: MFA registration'
$reg = @(Get-MgReportAuthenticationMethodUserRegistrationDetail -All)
$mfa = foreach ($r in $reg | Sort-Object UserPrincipalName) {
  [pscustomobject]@{
    UserPrincipalName = $r.UserPrincipalName
    UserType          = $r.UserType
    IsAdmin           = $r.IsAdmin
    IsMfaRegistered   = $r.IsMfaRegistered
    IsMfaCapable      = $r.IsMfaCapable
    MethodsRegistered = (@($r.MethodsRegistered) -join '; ')
  }
}
$mfa | Export-Csv -LiteralPath (Join-Path $OutDir 'entra-mfa.csv')

# 3. Stale accounts (latest of interactive and non-interactive sign-in)
Write-Host "Report 3 of 4: stale accounts ($StaleDays days)"
$cutoff = $nowUtc.AddDays(-$StaleDays)
$stale = foreach ($u in $users) {
  $a = $u.SignInActivity
  $times = @()
  if ($a -and $a.LastSignInDateTime) { $times += ([datetime]$a.LastSignInDateTime).ToUniversalTime() }
  if ($a -and $a.LastNonInteractiveSignInDateTime) { $times += ([datetime]$a.LastNonInteractiveSignInDateTime).ToUniversalTime() }
  if ($times.Count -eq 0) {
    [pscustomobject]@{ UserPrincipalName = $u.UserPrincipalName; UserType = $u.UserType; AccountEnabled = $u.AccountEnabled; LatestSignIn = ''; DaysSince = ''; Reason = 'No sign-in recorded' }
  } else {
    $latest = ($times | Sort-Object -Descending | Select-Object -First 1)
    if ($latest -lt $cutoff) {
      [pscustomobject]@{ UserPrincipalName = $u.UserPrincipalName; UserType = $u.UserType; AccountEnabled = $u.AccountEnabled; LatestSignIn = $latest.ToString('o'); DaysSince = [int]($nowUtc - $latest).TotalDays; Reason = "No sign-in for over $StaleDays days" }
    }
  }
}
@($stale) | Export-Csv -LiteralPath (Join-Path $OutDir 'entra-stale.csv')

# 4. Directory role assignments: active and PIM-eligible
Write-Host 'Report 4 of 4: directory roles (active and eligible)'
$defs = @{}
foreach ($d in Get-MgRoleManagementDirectoryRoleDefinition -All) { $defs[$d.Id] = $d.DisplayName }
$nameCache = @{}
function Resolve-Principal {
  param([string]$Id)
  if ($upnById.ContainsKey($Id)) { return $upnById[$Id] }
  if ($nameCache.ContainsKey($Id)) { return $nameCache[$Id] }
  $name = '(principal not in the user list)'
  try {
    $o = Get-MgDirectoryObject -DirectoryObjectId $Id
    if ($o.AdditionalProperties['displayName']) { $name = '{0} ({1})' -f $o.AdditionalProperties['displayName'], ($o.AdditionalProperties['@odata.type'] -replace '#microsoft.graph.', '') }
  } catch { }
  $nameCache[$Id] = $name
  return $name
}
$roles = @()
foreach ($a in Get-MgRoleManagementDirectoryRoleAssignment -All) {
  $roles += [pscustomobject]@{ Principal = (Resolve-Principal $a.PrincipalId); Role = $defs[$a.RoleDefinitionId]; Kind = 'Active (permanent assignment)'; DirectoryScope = $a.DirectoryScopeId }
}
foreach ($e in Get-MgRoleManagementDirectoryRoleEligibilitySchedule -All) {
  $roles += [pscustomobject]@{ Principal = (Resolve-Principal $e.PrincipalId); Role = $defs[$e.RoleDefinitionId]; Kind = 'Eligible (PIM)'; DirectoryScope = $e.DirectoryScopeId }
}
$roles | Sort-Object Principal, Role | Export-Csv -LiteralPath (Join-Path $OutDir 'entra-directory-roles.csv')

[pscustomobject]@{
  GeneratedUtc = $nowUtc.ToString('o')
  StaleDays    = $StaleDays
  Source       = 'Microsoft Graph (Get cmdlets only)'
  Scopes       = $scopes
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $OutDir 'entra-run.json')

Write-Host ''
Write-Host "Done. Files in $OutDir"
Write-Host ("  entra-users-groups.csv     {0} rows" -f @($usersGroups).Count)
Write-Host ("  entra-mfa.csv              {0} rows, {1} not MFA registered" -f @($mfa).Count, @($mfa | Where-Object { -not $_.IsMfaRegistered }).Count)
Write-Host ("  entra-stale.csv            {0} rows" -f @($stale).Count)
Write-Host ("  entra-directory-roles.csv  {0} rows" -f @($roles).Count)
Write-Host 'Run Disconnect-MgGraph when finished.'

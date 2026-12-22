<#
.SYNOPSIS
  Read-only Okta access reports: users and groups, MFA enrollment, stale accounts, admin roles.

.DESCRIPTION
  Written by Claude, run by the lab owner. Every call is a GET. Nothing is created, changed or deleted.
  Needs:
    - $env:Okta_Org  the org URL, e.g. https://<okta-org>.okta.com (comes from ~/.zshrc)
    - a token file (default ~/.okta_report_token, mode 600) holding an API token created by a Read-only Administrator
  The org host and the token are never written to any output file.

.PARAMETER StaleDays
  An account is stale when it has no sign-in for this many days, or has never signed in.

.PARAMETER OutDir
  Where the CSV files go. Keep it outside the Git repo.
#>
param(
  [int]$StaleDays = 30,
  [string]$OutDir = (Join-Path $HOME 'iam-reports'),
  [string]$TokenFile = (Join-Path $HOME '.okta_report_token')
)

$ErrorActionPreference = 'Stop'

if (-not $env:Okta_Org) { throw 'Okta_Org is not set. Open a new terminal tab (it is exported in ~/.zshrc) and start pwsh from it.' }
if (-not (Test-Path -LiteralPath $TokenFile)) { throw "Token file not found: $TokenFile" }

$base = $env:Okta_Org.TrimEnd('/')
$token = (Get-Content -LiteralPath $TokenFile -Raw).Trim()
if (-not $token) { throw 'Token file is empty.' }
$headers = @{ Authorization = "SSWS $token"; Accept = 'application/json' }

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# Read one response header; returns $null when the header is absent.
function Get-Header {
  param($Response, [string]$Name)
  $v = $null
  if ($Response.Headers.TryGetValue($Name, [ref]$v)) { return $v }
  return $null
}

# GET a list endpoint and follow the Link header (rel="next") until there are no more pages.
# Pauses when the rate limit is nearly used up.
function Get-OktaList {
  param([Parameter(Mandatory)][string]$Path)
  $url = "$base$Path"
  $items = New-Object System.Collections.Generic.List[object]
  while ($url) {
    $resp = Invoke-WebRequest -Uri $url -Headers $headers -Method Get
    if ($resp.Content) {
      $body = $resp.Content | ConvertFrom-Json
      foreach ($b in @($body)) { if ($null -ne $b) { $items.Add($b) } }
    }
    $remaining = Get-Header $resp 'x-rate-limit-remaining'
    $resetAt = Get-Header $resp 'x-rate-limit-reset'
    if ($remaining -and $resetAt) {
      if ([int]($remaining | Select-Object -First 1) -le 2) {
        $wait = [long]($resetAt | Select-Object -First 1) - [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 1
        if ($wait -gt 0 -and $wait -lt 120) { Write-Host "Rate limit nearly used, waiting $wait s"; Start-Sleep -Seconds $wait }
      }
    }
    $url = $null
    foreach ($l in @(Get-Header $resp 'Link')) {
      if ($l -match '<([^>]+)>;\s*rel="next"') { $url = $Matches[1] }
    }
  }
  return $items
}

Write-Host 'Reading users...'
$active = Get-OktaList '/api/v1/users?limit=200'
$deprov = Get-OktaList '/api/v1/users?limit=200&filter=status%20eq%20%22DEPROVISIONED%22'
$byId = @{}
foreach ($u in @($active) + @($deprov)) { $byId[$u.id] = $u }
$users = $byId.Values | Sort-Object { $_.profile.login }
Write-Host ("Users found: {0} ({1} deprovisioned)" -f @($users).Count, @($users | Where-Object status -eq 'DEPROVISIONED').Count)

$nowUtc = (Get-Date).ToUniversalTime()
$stamp = $nowUtc.ToString('yyyy-MM-dd')

# 1. Users and groups
Write-Host 'Report 1 of 4: users and groups'
$usersGroups = foreach ($u in $users) {
  $groups = @()
  if ($u.status -ne 'DEPROVISIONED') {
    $groups = @(Get-OktaList "/api/v1/users/$($u.id)/groups" | ForEach-Object { $_.profile.name })
  }
  [pscustomobject]@{
    Login        = $u.profile.login
    Name         = ('{0} {1}' -f $u.profile.firstName, $u.profile.lastName).Trim()
    Status       = $u.status
    Created      = $u.created
    LastLogin    = $u.lastLogin
    Groups       = ($groups -join '; ')
  }
}
$usersGroups | Export-Csv -LiteralPath (Join-Path $OutDir 'okta-users-groups.csv')

# 2. MFA enrollment (factors enrolled per user)
Write-Host 'Report 2 of 4: MFA enrollment'
$mfa = foreach ($u in $users | Where-Object { $_.status -ne 'DEPROVISIONED' }) {
  $factors = @(Get-OktaList "/api/v1/users/$($u.id)/factors")
  $activeFactors = @($factors | Where-Object { $_.status -eq 'ACTIVE' } | ForEach-Object { '{0}/{1}' -f $_.provider, $_.factorType })
  [pscustomobject]@{
    Login            = $u.profile.login
    Status           = $u.status
    ActiveFactors    = ($activeFactors -join '; ')
    HasActiveFactor  = ($activeFactors.Count -gt 0)
  }
}
$mfa | Export-Csv -LiteralPath (Join-Path $OutDir 'okta-mfa.csv')

# 3. Stale accounts
Write-Host "Report 3 of 4: stale accounts ($StaleDays days)"
$cutoff = $nowUtc.AddDays(-$StaleDays)
$stale = foreach ($u in $users | Where-Object { $_.status -ne 'DEPROVISIONED' }) {
  if (-not $u.lastLogin) {
    [pscustomobject]@{ Login = $u.profile.login; Status = $u.status; LastLogin = ''; DaysSince = ''; Reason = 'No sign-in recorded' }
  } else {
    $last = ([datetime]$u.lastLogin).ToUniversalTime()
    if ($last -lt $cutoff) {
      [pscustomobject]@{ Login = $u.profile.login; Status = $u.status; LastLogin = $u.lastLogin; DaysSince = [int]($nowUtc - $last).TotalDays; Reason = "No sign-in for over $StaleDays days" }
    }
  }
}
@($stale) | Export-Csv -LiteralPath (Join-Path $OutDir 'okta-stale.csv')

# 4. Admin role assignments
# A Read-only Administrator token may not be allowed to read role assignments (HTTP 403, E0000006).
# If so, the report records that the roles were not collected instead of stopping.
Write-Host 'Report 4 of 4: admin roles'
$rolesCollected = $true
$roles = @()
try {
  $roles = foreach ($u in $users | Where-Object { $_.status -ne 'DEPROVISIONED' }) {
    foreach ($r in @(Get-OktaList "/api/v1/users/$($u.id)/roles")) {
      [pscustomobject]@{
        Login          = $u.profile.login
        Role           = $r.label
        RoleType       = $r.type
        AssignmentType = $r.assignmentType
        Status         = $r.status
      }
    }
  }
} catch {
  $code = $null
  if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
  if ($code -eq 403) {
    $rolesCollected = $false
    $roles = @()
    Write-Host 'Admin roles NOT collected: this token is not allowed to read role assignments (HTTP 403). Continuing.'
  } else { throw }
}
if ($rolesCollected) { @($roles) | Export-Csv -LiteralPath (Join-Path $OutDir 'okta-admin-roles.csv') }

# run info for the evidence report (no org host, no token)
[pscustomobject]@{
  GeneratedUtc = $nowUtc.ToString('o')
  StaleDays    = $StaleDays
  Source       = 'Okta API (GET only)'
  RolesCollected = $rolesCollected
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $OutDir 'okta-run.json')

Write-Host ''
Write-Host "Done. Files in $OutDir"
Write-Host ("  okta-users-groups.csv  {0} rows" -f @($usersGroups).Count)
Write-Host ("  okta-mfa.csv           {0} rows, {1} without an active factor" -f @($mfa).Count, @($mfa | Where-Object { -not $_.HasActiveFactor }).Count)
Write-Host ("  okta-stale.csv         {0} rows" -f @($stale).Count)
if ($rolesCollected) { Write-Host ("  okta-admin-roles.csv   {0} rows" -f @($roles).Count) } else { Write-Host '  okta-admin-roles.csv   not collected (403)' }

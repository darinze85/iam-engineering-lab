# Topic 7 leaver script: disable an Entra account and revoke its sign-in sessions.
# Written by Claude, run by me. Delegated sign-in as an admin; no secrets in this file.
#
# Usage (PowerShell):
#   ./leaver-disable-revoke.ps1 -UserPrincipalName <test-user>@<tenant-domain> -TenantId <tenant-id>
#
# Scopes requested: User.Read.All, User.EnableDisableAccount.All, User.RevokeSessions.All
# Guard: refuses any user without an employeeId, so it only touches users created by the HR feed.
param(
    [Parameter(Mandatory)] [string] $UserPrincipalName,
    [Parameter(Mandatory)] [string] $TenantId
)
$ErrorActionPreference = 'Stop'
Import-Module Microsoft.Graph.Authentication
Connect-MgGraph -TenantId $TenantId -Scopes 'User.Read.All','User.EnableDisableAccount.All','User.RevokeSessions.All' -NoWelcome
$base = 'https://graph.microsoft.com/v1.0/users/' + $UserPrincipalName
$user = Invoke-MgGraphRequest -Method GET -Uri ($base + '?$select=id,displayName,accountEnabled,employeeId')
if ([string]::IsNullOrEmpty($user.employeeId)) { throw 'Refusing: user has no employeeId, so it was not created by the HR feed.' }
Write-Host ('Before: {0}, accountEnabled={1}' -f $user.displayName, $user.accountEnabled)
Invoke-MgGraphRequest -Method PATCH -Uri $base -Body (@{ accountEnabled = $false } | ConvertTo-Json) -ContentType 'application/json' | Out-Null
Invoke-MgGraphRequest -Method POST -Uri ($base + '/revokeSignInSessions') | Out-Null
$after = Invoke-MgGraphRequest -Method GET -Uri ($base + '?$select=displayName,accountEnabled,signInSessionsValidFromDateTime')
Write-Host ('After: {0}, accountEnabled={1}, sessionsValidFrom={2}' -f $after.displayName, $after.accountEnabled, $after.signInSessionsValidFromDateTime)
Disconnect-MgGraph | Out-Null

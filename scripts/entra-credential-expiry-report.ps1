<#
.SYNOPSIS
  Lists every client secret and certificate on the tenant's app registrations and flags the ones
  that are expired or expire soon. Signs in as an app (certificate), not as a person. Read-only.

.DESCRIPTION
  Written by Claude, run by the lab owner. Only Get-* cmdlets are used.
  Needs:
    - ~/.entra_nhi.conf   two lines: the app registration's client ID, then the tenant ID
    - a certificate (.crt) and its private key (.key) in PEM format; the certificate is uploaded to the app registration
    - the app registration holds the Microsoft Graph application permission Application.Read.All, with admin consent
  The client ID and tenant ID are never printed or written to a file.

.PARAMETER Cert / Key
  Paths of the PEM certificate and its private key. Use the second pair after a rotation.

.PARAMETER WarnDays
  A credential is flagged "Expiring soon" when it ends within this many days.
#>
param(
  [string]$Cert = (Join-Path $HOME '.nhi/lab-nhi1.crt'),
  [string]$Key = (Join-Path $HOME '.nhi/lab-nhi1.key'),
  [string]$ConfFile = (Join-Path $HOME '.entra_nhi.conf'),
  [int]$WarnDays = 90,
  [string]$OutDir = (Join-Path $HOME 'iam-reports')
)

$ErrorActionPreference = 'Stop'
foreach ($f in $Cert, $Key, $ConfFile) { if (-not (Test-Path -LiteralPath $f)) { throw "File not found: $f" } }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$conf = @(Get-Content -LiteralPath $ConfFile | Where-Object { $_.Trim() })
if ($conf.Count -lt 2) { throw 'The conf file needs two lines: client ID, then tenant ID.' }
$clientId = $conf[0].Trim()
$tenantId = $conf[1].Trim()

# Load the certificate with its private key
$pem = [System.Security.Cryptography.X509Certificates.X509Certificate2]::CreateFromPemFile($Cert, $Key)
$certObj = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($pem.Export([System.Security.Cryptography.X509Certificates.X509ContentType]::Pfx))

Connect-MgGraph -ClientId $clientId -TenantId $tenantId -Certificate $certObj -NoWelcome
$ctx = Get-MgContext
Write-Host ("Auth type: {0}" -f $ctx.AuthType)
Write-Host ("Permissions in this session: {0}" -f (@($ctx.Scopes) -join ', '))
if ($ctx.AuthType -ne 'AppOnly') { throw 'Expected an app-only session.' }

$nowUtc = (Get-Date).ToUniversalTime()
$apps = @(Get-MgApplication -All -Property 'id,displayName,appId,passwordCredentials,keyCredentials')
Write-Host ("App registrations read: {0}" -f $apps.Count)

$rows = foreach ($a in $apps) {
  foreach ($c in @($a.PasswordCredentials)) {
    $days = $null
    if ($c.EndDateTime) { $days = [int](([datetime]$c.EndDateTime).ToUniversalTime() - $nowUtc).TotalDays }
    [pscustomobject]@{ App = $a.DisplayName; Type = 'Secret'; CredentialName = $c.DisplayName; Starts = $c.StartDateTime; Ends = $c.EndDateTime; DaysLeft = $days }
  }
  foreach ($c in @($a.KeyCredentials)) {
    $days = $null
    if ($c.EndDateTime) { $days = [int](([datetime]$c.EndDateTime).ToUniversalTime() - $nowUtc).TotalDays }
    [pscustomobject]@{ App = $a.DisplayName; Type = "Certificate ($($c.Type))"; CredentialName = $c.DisplayName; Starts = $c.StartDateTime; Ends = $c.EndDateTime; DaysLeft = $days }
  }
}
$rows = @($rows | ForEach-Object {
    $status = 'OK'
    if ($_.DaysLeft -lt 0) { $status = 'Expired' } elseif ($_.DaysLeft -le $WarnDays) { $status = 'Expiring soon' }
    $_ | Add-Member -NotePropertyName Status -NotePropertyValue $status -PassThru
  } | Sort-Object DaysLeft)

$file = Join-Path $OutDir 'entra-credential-expiry.csv'
$rows | Export-Csv -LiteralPath $file -NoTypeInformation

Write-Host ''
Write-Host ("Credentials found: {0}  (expired {1}, expiring within {2} days {3}, OK {4})" -f $rows.Count,
  @($rows | Where-Object Status -eq 'Expired').Count, $WarnDays, @($rows | Where-Object Status -eq 'Expiring soon').Count, @($rows | Where-Object Status -eq 'OK').Count)
$rows | Select-Object -First 8 | Format-Table App, Type, DaysLeft, Status -AutoSize
Write-Host "Full list: $file"
Disconnect-MgGraph | Out-Null

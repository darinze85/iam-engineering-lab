<#
.SYNOPSIS
  Gets an access token for an Okta OAuth service app (client credentials with a signed JWT)
  and checks what that token can and cannot read. Read-only: only GET requests are sent.

.DESCRIPTION
  Written by Claude, run by the lab owner.
  Needs:
    - $env:Okta_Org   the org URL (exported in ~/.zshrc)
    - ~/.okta_nhi.conf   two lines: the service app's client ID, then the key ID of its public key
    - ~/.okta_nhi_key.pem   the private key (PEM) that Okta showed once when the key was generated
  The token, the private key, the client ID and the org host are never printed or written to a file.
  Prints only: the HTTP status of each call, the scopes in the token, and its lifetime.

.PARAMETER Scope
  The Okta API scope requested. It must already be granted on the app's "Okta API Scopes" tab.
#>
param(
  [string]$Scope = 'okta.users.read',
  [string]$ConfFile = (Join-Path $HOME '.okta_nhi.conf'),
  [string]$KeyFile = (Join-Path $HOME '.okta_nhi_key.pem')
)

$ErrorActionPreference = 'Stop'

if (-not $env:Okta_Org) { throw 'Okta_Org is not set. Start pwsh from a new terminal tab (the variable is exported in ~/.zshrc).' }
foreach ($f in $ConfFile, $KeyFile) { if (-not (Test-Path -LiteralPath $f)) { throw "File not found: $f" } }

$base = $env:Okta_Org.TrimEnd('/')
$conf = @(Get-Content -LiteralPath $ConfFile | Where-Object { $_.Trim() })
if ($conf.Count -lt 2) { throw 'The conf file needs two lines: client ID, then key ID.' }
$clientId = $conf[0].Trim()
$kid = $conf[1].Trim()

function ConvertTo-B64Url {
  param([byte[]]$Bytes)
  return [Convert]::ToBase64String($Bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}
function ConvertFrom-B64Url {
  param([string]$Text)
  $t = $Text.Replace('-', '+').Replace('_', '/')
  switch ($t.Length % 4) { 2 { $t += '==' } 3 { $t += '=' } }
  return [Convert]::FromBase64String($t)
}

# Build and sign the client assertion (RS256)
$rsa = [System.Security.Cryptography.RSA]::Create()
$rsa.ImportFromPem((Get-Content -LiteralPath $KeyFile -Raw))
$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$header = @{ alg = 'RS256'; kid = $kid; typ = 'JWT' } | ConvertTo-Json -Compress
$claims = @{ iss = $clientId; sub = $clientId; aud = "$base/oauth2/v1/token"; iat = $now; exp = $now + 300; jti = [guid]::NewGuid().ToString() } | ConvertTo-Json -Compress
$unsigned = (ConvertTo-B64Url ([Text.Encoding]::UTF8.GetBytes($header))) + '.' + (ConvertTo-B64Url ([Text.Encoding]::UTF8.GetBytes($claims)))
$sig = $rsa.SignData([Text.Encoding]::UTF8.GetBytes($unsigned), [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
$assertion = $unsigned + '.' + (ConvertTo-B64Url $sig)

# Token request
$body = @{
  grant_type            = 'client_credentials'
  scope                 = $Scope
  client_assertion_type = 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer'
  client_assertion      = $assertion
}
$resp = Invoke-WebRequest -Uri "$base/oauth2/v1/token" -Method Post -Body $body -ContentType 'application/x-www-form-urlencoded' -SkipHttpErrorCheck
Write-Host ("Token request: HTTP {0}" -f [int]$resp.StatusCode)
$tok = $resp.Content | ConvertFrom-Json
if (-not $tok.access_token) {
  Write-Host ("No token issued. error: {0}" -f $tok.error)
  Write-Host ("error_description: {0}" -f $tok.error_description)
  return
}

# Show what is in the token (claims only, never the token itself)
$payload = [Text.Encoding]::UTF8.GetString((ConvertFrom-B64Url ($tok.access_token.Split('.')[1]))) | ConvertFrom-Json
Write-Host ("Token type: {0}" -f $tok.token_type)
Write-Host ("Scopes in token: {0}" -f (@($payload.scp) -join ' '))
Write-Host ("Lifetime: {0} seconds" -f ($payload.exp - $payload.iat))

# What can it read? Only GET requests.
$h = @{ Authorization = "Bearer $($tok.access_token)"; Accept = 'application/json' }
$tests = @(
  @{ Label = 'GET users (scope granted)';        Path = '/api/v1/users?limit=1' },
  @{ Label = 'GET apps (scope not granted)';     Path = '/api/v1/apps?limit=1' }
)
foreach ($t in $tests) {
  $r = Invoke-WebRequest -Uri ($base + $t.Path) -Headers $h -Method Get -SkipHttpErrorCheck
  $summary = ''
  if ([int]$r.StatusCode -ge 400 -and $r.Content) {
    try { $summary = ' - ' + ($r.Content | ConvertFrom-Json).errorSummary } catch { }
  }
  Write-Host ("{0}: HTTP {1}{2}" -f $t.Label, [int]$r.StatusCode, $summary)
}

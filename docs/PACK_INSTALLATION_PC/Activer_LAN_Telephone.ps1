$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw 'Installez Docker Desktop, puis ouvrez-le avant de relancer Activer_LAN_Telephone.cmd.'
}
docker info --format '{{.ServerVersion}}' | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw 'Ouvrez Docker Desktop (mode conteneurs Linux) et attendez que le moteur soit pret.'
}

if (-not (Test-Path -LiteralPath '.env')) {
    throw 'Lancez d abord Installer.cmd pour initialiser Tsenako.'
}

Write-Host '=== ACTIVATION HTTPS PRIVEE (SCANNER TELEPHONE & CAISSES ANDROID) ===' -ForegroundColor Cyan
$candidates = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object {
        $_.IPAddress -notlike '127.*' -and
        $_.IPAddress -notlike '169.254.*' -and
        $_.InterfaceAlias -notlike '*WSL*' -and
        $_.InterfaceAlias -notlike '*Docker*' -and
        $_.InterfaceAlias -notlike '*Loopback*'
    } | Select-Object InterfaceAlias, IPAddress

$defaultIp = ''
if ($candidates) {
    Write-Host 'Adresses reseau detectees sur ce PC :'
    $candidates | Format-Table -AutoSize | Out-String | Write-Host
    $wifi = $candidates | Where-Object { $_.InterfaceAlias -like '*Wi-Fi*' -or $_.InterfaceAlias -like '*WiFi*' } | Select-Object -First 1
    if ($wifi) { $defaultIp = $wifi.IPAddress } else { $defaultIp = ($candidates | Select-Object -First 1).IPAddress }
}

$prompt = if ($defaultIp) { "Adresse IP privee du PC sur le Wi-Fi du magasin [$defaultIp]" } else { 'Adresse IP privee du PC sur le Wi-Fi du magasin (ex. 192.168.1.50)' }
$chosenIp = Read-Host $prompt
if (-not $chosenIp) { $chosenIp = $defaultIp }
$chosenIp = $chosenIp.Trim()
$parsedIp = $null
if (-not [System.Net.IPAddress]::TryParse($chosenIp, [ref]$parsedIp) -or $parsedIp.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork -or $chosenIp -like '127.*' -or $chosenIp -eq '0.0.0.0') {
    throw "Adresse IPv4 privee invalide : $chosenIp"
}

$lanPort = '8447'
$portMatch = Select-String -Path '.env' -Pattern '^TSENAKO_LAN_HTTPS_PORT=(\d+)$' -ErrorAction SilentlyContinue
if ($portMatch) { $lanPort = $portMatch.Matches[0].Groups[1].Value.Trim() }

$envLines = Get-Content -LiteralPath '.env' | Where-Object {
    $_ -notmatch '^PHONE_SCAN_HOST=' -and
    $_ -notmatch '^PHONE_SCAN_ORIGIN=' -and
    $_ -notmatch '^TSENAKO_LAN_HTTPS_PORT='
}
$envLines += "TSENAKO_LAN_HTTPS_PORT=$lanPort"
$envLines += "PHONE_SCAN_HOST=$chosenIp"
$envLines += "PHONE_SCAN_ORIGIN=https://${chosenIp}:${lanPort}"
$envLines | Set-Content -Encoding Ascii -LiteralPath '.env'

Write-Host ''
Write-Host "Demarrage du proxy HTTPS prive Caddy sur https://${chosenIp}:${lanPort} ..."
docker compose --profile lan up -d --force-recreate web caddy
if ($LASTEXITCODE -ne 0) {
    throw 'Impossible de demarrer le proxy HTTPS LAN.'
}

$certDir = Join-Path $PSScriptRoot 'certificat-public'
if (-not (Test-Path -LiteralPath $certDir)) {
    New-Item -ItemType Directory -Path $certDir | Out-Null
}
$certOut = Join-Path $certDir 'tsenako-lan-root.crt'
$caddyContainer = (docker compose --profile lan ps -q caddy).Trim()
if (-not $caddyContainer) { throw 'Conteneur caddy introuvable.' }

Write-Host 'Attente de la generation du certificat racine local...'
$copied = $false
for ($i = 0; $i -lt 30; $i++) {
    docker cp "${caddyContainer}:/data/caddy/pki/authorities/local/root.crt" $certOut 2>$null
    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $certOut)) {
        $copied = $true
        break
    }
    Start-Sleep -Seconds 1
}
if (-not $copied) {
    docker compose --profile lan logs --tail 30 caddy
    throw 'Impossible d exporter le certificat racine public de Caddy.'
}

$certObj = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($certOut)
$sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $certOut).Hash
$formattedSha = ($sha256 -split '(.{2})' | Where-Object { $_ }) -join ':'

Write-Host ''
Write-Host 'PROXY HTTPS LAN ACTIF' -ForegroundColor Green
Write-Host "  URL scanner telephone : https://${chosenIp}:${lanPort}/phone-scan"
Write-Host "  URL synchro Android   : https://${chosenIp}:${lanPort}"
Write-Host "  Certificat PUBLIC     : $certOut"
Write-Host "  Valide jusqu au       : $($certObj.NotAfter.ToString('yyyy-MM-dd'))"
Write-Host "  Empreinte SHA-256     : $formattedSha"
Write-Host ''
Write-Host 'Securite & Pare-feu Windows :'
Write-Host '  1. Transferez UNIQUEMENT tsenako-lan-root.crt (jamais de cle privee) sur le telephone.'
Write-Host "  2. Si le telephone ne se connecte pas, ouvrez PowerShell en Administrateur et lancez :"
Write-Host "     New-NetFirewallRule -DisplayName 'Tsenako LAN HTTPS' -Direction Inbound -Action Allow -Protocol TCP -LocalPort $lanPort -Profile Private"
Write-Host '  3. Fixez cette IP dans le routeur Wi-Fi (bail DHCP statique) pour eviter qu elle ne change.'

$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw 'Installez Docker Desktop, puis ouvrez-le avant de relancer Installer.cmd.'
}
docker info --format '{{.ServerVersion}}' | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw 'Ouvrez Docker Desktop (mode conteneurs Linux) et attendez que le moteur soit pret.'
}

function New-Secret {
    $bytes = New-Object byte[] 32
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    return [BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()
}

if (-not (Test-Path -LiteralPath '.env')) {
    if (Test-Path -LiteralPath '.env.tmp') {
        throw 'Un fichier .env.tmp existe. Supprimez-le ou contactez le support.'
    }
    @(
        "DB_PASSWORD=$(New-Secret)"
        "AUTH_SECRET=$(New-Secret)"
        "TSENAKO_PORT=3027"
        "TSENAKO_LAN_HTTPS_PORT=8447"
        "PHONE_SCAN_HOST=127.0.0.1"
        "PHONE_SCAN_ORIGIN=https://127.0.0.1:8447"
    ) | Set-Content -Encoding Ascii -LiteralPath '.env.tmp'
    Move-Item -LiteralPath '.env.tmp' -Destination '.env'
}

Write-Host 'Demarrage de Tsenako (base PostgreSQL + caisse web)...'
docker compose up --build -d
if ($LASTEXITCODE -ne 0) {
    throw 'Installation interrompue. Conservez ce dossier et communiquez le message au support.'
}

$port = '3027'
$portLine = Select-String -Path '.env' -Pattern '^TSENAKO_PORT=(.+)$' -ErrorAction SilentlyContinue
if ($portLine) { $port = $portLine.Matches[0].Groups[1].Value.Trim() }

for ($i = 0; $i -lt 60; $i++) {
    try {
        $response = Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 -Uri "http://127.0.0.1:$port/api/health"
        if ($response.StatusCode -eq 200) {
            Start-Process "http://127.0.0.1:$port/login"
            Write-Host ''
            Write-Host "Tsenako est pret sur http://127.0.0.1:$port/login" -ForegroundColor Green
            Write-Host 'Ouvrez Guide\00_COMMENCER_ICI.html pour le parcours pas a pas.'
            Write-Host 'Pour activer le scanner / les caisses Android en Wi-Fi : lancez Activer_LAN_Telephone.cmd'
            exit 0
        }
    } catch {}
    Start-Sleep -Seconds 2
}

docker compose logs --tail 30 web
throw 'Tsenako ne repond pas. Transmettez les journaux ci-dessus au support.'

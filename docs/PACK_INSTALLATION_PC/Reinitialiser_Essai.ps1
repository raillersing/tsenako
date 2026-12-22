$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot

Write-Host '=== REINITIALISATION DE LA BASE D ESSAI ===' -ForegroundColor Yellow
Write-Host 'Utilisez cet outil UNIQUEMENT pour effacer le magasin ESSAI avant d ouvrir le vrai magasin.'
Write-Host 'Une sauvegarde de secours est automatiquement creee avant toute suppression.'
Write-Host ''

$dbContainer = (docker compose ps -q db 2>$null).Trim()
if (-not $dbContainer) {
    throw 'Le conteneur base de donnees (db) est arrete. Lancez Installer.cmd d abord.'
}

$counts = (docker compose exec -T db psql -U tsenako -d tsenako -tA -F '|' -c 'SELECT (SELECT count(*) FROM "Store"), (SELECT count(*) FROM "Product"), (SELECT count(*) FROM "Sale");' 2>$null).Trim()
if ($LASTEXITCODE -eq 0 -and $counts) {
    Write-Host "Contenu actuel de la base : $counts (Magasins|Produits|Ventes)"
}

Write-Host ''
$confirm = Read-Host 'Pour confirmer la remise a zero complete, tapez exactement : REINITIALISER ESSAI'
if ($confirm -ne 'REINITIALISER ESSAI') {
    Write-Host 'Reinitialisation annulee. Aucune donnee n a ete supprimee.'
    exit 0
}

$backupDir = Join-Path $PSScriptRoot 'Sauvegardes'
if (-not (Test-Path -LiteralPath $backupDir)) {
    New-Item -ItemType Directory -Path $backupDir | Out-Null
}
$stamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')
$preDumpName = "avant-reinitialisation-$stamp.dump"
$preDumpHost = Join-Path $backupDir $preDumpName

Write-Host "[1/4] Sauvegarde de secours prealable : $preDumpName..."
docker compose exec -T db pg_dump -U tsenako -d tsenako -Fc -f "/tmp/$preDumpName"
if ($LASTEXITCODE -ne 0) {
    throw 'Echec de la sauvegarde de secours. Reinitialisation annulee.'
}
docker cp "${dbContainer}:/tmp/$preDumpName" $preDumpHost
$copyExit = $LASTEXITCODE
docker compose exec -T db rm -f "/tmp/$preDumpName" | Out-Null
if ($copyExit -ne 0 -or -not (Test-Path -LiteralPath $preDumpHost)) {
    throw 'Impossible de copier la sauvegarde de secours. Reinitialisation annulee.'
}

Write-Host '[2/4] Arret temporaire de la caisse web...'
docker compose stop web | Out-Null

Write-Host '[3/4] Remise a zero de la base PostgreSQL...'
docker compose exec -T db psql -U tsenako -d postgres -v ON_ERROR_STOP=1 -c 'DROP DATABASE IF EXISTS tsenako WITH (FORCE);' | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Echec DROP DATABASE. Sauvegarde de secours : $preDumpHost" }
docker compose exec -T db psql -U tsenako -d postgres -v ON_ERROR_STOP=1 -c 'CREATE DATABASE tsenako;' | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Echec CREATE DATABASE. Sauvegarde de secours : $preDumpHost" }

Write-Host '[4/4] Redemarrage et application des migrations...'
docker compose up -d web
if ($LASTEXITCODE -ne 0) {
    throw "Echec du redemarrage web. Sauvegarde de secours : $preDumpHost"
}

$port = '3027'
if (Test-Path -LiteralPath '.env') {
    $portLine = Select-String -Path '.env' -Pattern '^TSENAKO_PORT=(.+)$' -ErrorAction SilentlyContinue
    if ($portLine) { $port = $portLine.Matches[0].Groups[1].Value.Trim() }
}

for ($i = 0; $i -lt 40; $i++) {
    try {
        $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 -Uri "http://127.0.0.1:$port/api/health"
        if ($r.StatusCode -eq 200) {
            Start-Process "http://127.0.0.1:$port/onboarding"
            Write-Host ''
            Write-Host 'BASE REINITIALISEE AVEC SUCCES' -ForegroundColor Green
            Write-Host "  Sauvegarde conservee : $preDumpHost"
            Write-Host "  Creez maintenant votre vrai magasin sur http://127.0.0.1:$port/onboarding"
            exit 0
        }
    } catch {}
    Start-Sleep -Seconds 2
}

Write-Host "Avertissement : la base est reinitialisee mais l interface web tarde a repondre. Verifiez avec Statut.cmd." -ForegroundColor Yellow

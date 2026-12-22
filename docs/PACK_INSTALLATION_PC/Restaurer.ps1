$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot

$backupDir = Join-Path $PSScriptRoot 'Sauvegardes'
if (-not (Test-Path -LiteralPath $backupDir)) {
    throw 'Aucun dossier Sauvegardes trouve. Lancez d abord Sauvegarder.cmd.'
}

$dumps = Get-ChildItem -LiteralPath $backupDir -Filter '*.dump' | Sort-Object LastWriteTime -Descending
if ($dumps.Count -eq 0) {
    throw 'Aucun fichier .dump trouve dans Sauvegardes.'
}

Write-Host '=== RESTAURATION DE SAUVEGARDE TSENAKO ===' -ForegroundColor Yellow
Write-Host 'IMPORTANT : Avant de restaurer, verifiez sur /registers que les caisses Android'
Write-Host 'n ont pas de ventes hors ligne en attente. Ne reinitialisez jamais une caisse Android.'
Write-Host ''
for ($i = 0; $i -lt $dumps.Count; $i++) {
    $d = $dumps[$i]
    Write-Host ("  [{0}] {1} ({2:N0} octets, {3})" -f ($i + 1), $d.Name, $d.Length, $d.LastWriteTime)
}
Write-Host ''
$choice = Read-Host "Numero de la sauvegarde a restaurer (1 a $($dumps.Count), Entree pour annuler)"
if (-not $choice) { Write-Host 'Restauration annulee.'; exit 0 }
$parsedChoice = 0
if (-not [int]::TryParse($choice.Trim(), [ref]$parsedChoice)) {
    throw "Choix invalide : saisissez un nombre entre 1 et $($dumps.Count)."
}
$idx = $parsedChoice - 1
if ($idx -lt 0 -or $idx -ge $dumps.Count) { throw 'Choix invalide.' }
$selected = $dumps[$idx]

$shaFile = "$($selected.FullName).sha256"
if (Test-Path -LiteralPath $shaFile) {
    $expected = ((Get-Content -LiteralPath $shaFile -TotalCount 1).Split(' ')[0]).Trim().ToLowerInvariant()
    $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $selected.FullName).Hash.ToLowerInvariant()
    if ($expected -ne $actual) {
        throw "Empreinte SHA-256 invalide pour $($selected.Name). Restauration bloquee."
    }
    Write-Host "Empreinte SHA-256 verifiee : OK ($actual)" -ForegroundColor Green
} else {
    Write-Host "ATTENTION : aucun fichier .sha256 trouve pour $($selected.Name)." -ForegroundColor Yellow
    $skipSha = Read-Host 'Continuer SANS verification d integrite ? (tapez CONTINUER)'
    if ($skipSha -ne 'CONTINUER') { Write-Host 'Restauration annulee.'; exit 0 }
}

Write-Host ''
$confirm = Read-Host "Cette action remplace la base actuelle par $($selected.Name). Tapez OUI pour confirmer"
if ($confirm -ne 'OUI') { Write-Host 'Restauration annulee.'; exit 0 }

$dbContainer = (docker compose ps -q db 2>$null).Trim()
if (-not $dbContainer) { throw 'Le conteneur db est arrete. Lancez Installer.cmd d abord.' }

# Sauvegarde de secours avant ecrasement
$preStamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')
$preDumpName = "pre-restauration-$preStamp.dump"
$preDumpHost = Join-Path $backupDir $preDumpName
Write-Host "[1/4] Sauvegarde de secours prealable : $preDumpName..."
docker compose exec -T db pg_dump -U tsenako -d tsenako -Fc -f "/tmp/$preDumpName"
if ($LASTEXITCODE -ne 0) {
    throw 'Echec de la sauvegarde de secours prealable. Base actuelle conservee intacte.'
}
docker cp "${dbContainer}:/tmp/$preDumpName" $preDumpHost
$preCopyExit = $LASTEXITCODE
docker compose exec -T db rm -f "/tmp/$preDumpName" | Out-Null
if ($preCopyExit -ne 0 -or -not (Test-Path -LiteralPath $preDumpHost)) {
    throw 'Impossible de copier la sauvegarde de secours. Restauration annulee.'
}

Write-Host '[2/4] Arret temporaire de l interface web...'
docker compose stop web | Out-Null

Write-Host "[3/4] Restauration de $($selected.Name)..."
$sw = [System.Diagnostics.Stopwatch]::StartNew()
docker compose exec -T db psql -U tsenako -d postgres -v ON_ERROR_STOP=1 -c "DROP DATABASE IF EXISTS tsenako WITH (FORCE);" | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "Impossible de reinitialiser la base tsenako. Sauvegarde de secours : $preDumpHost"
}
docker compose exec -T db psql -U tsenako -d postgres -v ON_ERROR_STOP=1 -c "CREATE DATABASE tsenako;" | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "Impossible de recreer la base tsenako. Sauvegarde de secours : $preDumpHost"
}
$containerRestore = "/tmp/restore-$preStamp.dump"
docker cp $selected.FullName "${dbContainer}:${containerRestore}"
if ($LASTEXITCODE -ne 0) {
    throw "Impossible de copier la sauvegarde dans le conteneur. Sauvegarde de secours : $preDumpHost"
}
docker compose exec -T db pg_restore -U tsenako -d tsenako --no-owner --no-privileges $containerRestore
$restoreExit = $LASTEXITCODE
docker compose exec -T db rm -f $containerRestore | Out-Null
if ($restoreExit -ne 0) {
    throw "Echec de pg_restore (code $restoreExit). Utilisez la sauvegarde de secours : $preDumpHost"
}
$sw.Stop()

Write-Host '[4/4] Redemarrage de Tsenako...'
docker compose up -d web
if ($LASTEXITCODE -ne 0) {
    throw "Base restauree, mais echec du redemarrage web. Verifiez avec Statut.cmd. Secours : $preDumpHost"
}
Write-Host ''
Write-Host ("RESTAURATION TERMINEE en {0} ms." -f [int]$sw.ElapsedMilliseconds) -ForegroundColor Green
Write-Host "Sauvegarde de secours conservee : $preDumpHost"
Write-Host 'Reconnectez les caisses Android si besoin : leurs ventes ulterieures se synchroniseront sans doublon.'

$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot

$backupDir = Join-Path $PSScriptRoot 'Sauvegardes'
if (-not (Test-Path -LiteralPath $backupDir)) {
    New-Item -ItemType Directory -Path $backupDir | Out-Null
}

$dbContainer = (docker compose ps -q db 2>$null).Trim()
if (-not $dbContainer) {
    throw 'Le conteneur base de donnees (db) est arrete. Lancez Installer.cmd.'
}

$stamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')
$dumpName = "tsenako-$stamp.dump"
$dumpHost = Join-Path $backupDir $dumpName
$containerDump = "/tmp/$dumpName"
$verifyDb = 'tsenako_restore_check'

Write-Host "[1/4] Creation de la sauvegarde PostgreSQL ($dumpName)..."
docker compose exec -T db pg_dump -U tsenako -d tsenako -Fc -f $containerDump
if ($LASTEXITCODE -ne 0) { throw 'Echec de pg_dump.' }

docker cp "${dbContainer}:${containerDump}" $dumpHost
$copyExit = $LASTEXITCODE
docker compose exec -T db rm -f $containerDump | Out-Null
if ($copyExit -ne 0 -or -not (Test-Path -LiteralPath $dumpHost)) {
    throw 'Echec de la copie de la sauvegarde hors du conteneur.'
}

$sizeBytes = (Get-Item -LiteralPath $dumpHost).Length
if ($sizeBytes -lt 64) { throw "Sauvegarde vide ($sizeBytes octets)." }

$sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $dumpHost).Hash.ToLowerInvariant()
"$sha256  $dumpName" | Set-Content -Encoding Ascii -LiteralPath "$dumpHost.sha256"

Write-Host '[2/4] Verification par restauration sur une base distincte (chronometrage RTO)...'
$sw = [System.Diagnostics.Stopwatch]::StartNew()
docker compose exec -T db psql -U tsenako -d postgres -v ON_ERROR_STOP=1 -c "DROP DATABASE IF EXISTS $verifyDb WITH (FORCE);" | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Impossible de preparer la base de verification.' }
docker compose exec -T db psql -U tsenako -d postgres -v ON_ERROR_STOP=1 -c "CREATE DATABASE $verifyDb;" | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Impossible de creer la base de verification.' }

$containerVerify = "/tmp/verify-$dumpName"
docker cp $dumpHost "${dbContainer}:${containerVerify}"
if ($LASTEXITCODE -ne 0) {
    docker compose exec -T db psql -U tsenako -d postgres -v ON_ERROR_STOP=1 -c "DROP DATABASE IF EXISTS $verifyDb WITH (FORCE);" | Out-Null
    throw 'Impossible de copier la sauvegarde dans le conteneur pour verification.'
}
docker compose exec -T db pg_restore -U tsenako -d $verifyDb --no-owner --no-privileges $containerVerify
$restoreExit = $LASTEXITCODE
docker compose exec -T db rm -f $containerVerify | Out-Null
if ($restoreExit -ne 0) {
    docker compose exec -T db psql -U tsenako -d postgres -v ON_ERROR_STOP=1 -c "DROP DATABASE IF EXISTS $verifyDb WITH (FORCE);" | Out-Null
    throw 'Echec de pg_restore sur la base de verification.'
}
$sw.Stop()
$durationMs = [int]$sw.ElapsedMilliseconds

Write-Host '[3/4] Controle des comptages (source vs base restauree)...'
$countSql = 'SELECT (SELECT count(*) FROM "Store"), (SELECT count(*) FROM "Product"), (SELECT count(*) FROM "Sale"), (SELECT count(*) FROM "StockMovement"), (SELECT count(*) FROM "PosRegister");'
$srcCounts = (docker compose exec -T db psql -U tsenako -d tsenako -tA -F '|' -c $countSql).Trim()
if ($LASTEXITCODE -ne 0) { throw 'Echec de lecture des comptages source.' }
$rstCounts = (docker compose exec -T db psql -U tsenako -d $verifyDb -tA -F '|' -c $countSql).Trim()
if ($LASTEXITCODE -ne 0) { throw 'Echec de lecture des comptages restaures.' }

docker compose exec -T db psql -U tsenako -d postgres -v ON_ERROR_STOP=1 -c "DROP DATABASE IF EXISTS $verifyDb WITH (FORCE);" | Out-Null

if ($srcCounts -ne $rstCounts) {
    throw "Echec d'integrite : source=$srcCounts vs restaure=$rstCounts"
}

Write-Host '[4/4] Enregistrement de la preuve dans Tsenako (visible sur Caisses & quotas)...'
$recId = [guid]::NewGuid().ToString()
$safePath = $dumpName.Replace("'", "''")
$updateSql = @"
INSERT INTO "BackupRecord" ("id", "filePath", "sha256", "sizeBytes", "verifiedAtUtc", "restoreDurationMs", "status", "details")
VALUES ('$recId', 'Sauvegardes/$safePath', '$sha256', $sizeBytes, NOW(), $durationMs, 'verified', 'counts=$rstCounts');
UPDATE "Store" SET "lastVerifiedBackupAt" = NOW(), "lastBackupHash" = '$sha256';
"@
docker compose exec -T db psql -U tsenako -d tsenako -v ON_ERROR_STOP=1 -c $updateSql | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host 'Avertissement : la sauvegarde est valide, mais la preuve n a pas pu etre ecrite dans BackupRecord.' -ForegroundColor Yellow
}

Write-Host ''
Write-Host 'SAUVEGARDE VERIFIEE AVEC SUCCES' -ForegroundColor Green
Write-Host "  Fichier             : $dumpHost"
Write-Host "  SHA-256             : $sha256"
Write-Host "  Taille (octets)     : $sizeBytes"
Write-Host "  Duree restauration  : $durationMs ms"
Write-Host "  Comptages verifies  : $rstCounts (Magasins|Produits|Ventes|Mouvements|Caisses)"
if ($rstCounts.StartsWith('0|')) {
    Write-Host '  Note : aucun magasin n est encore cree dans cette base.' -ForegroundColor Yellow
}
Write-Host ''
Write-Host 'Pensez a copier le dossier Sauvegardes sur une cle USB ou un disque externe.'

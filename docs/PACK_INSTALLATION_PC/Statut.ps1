$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot

Write-Host '=== STATUT TSENAKO ===' -ForegroundColor Cyan
docker compose --profile lan ps

$port = '3027'
if (Test-Path -LiteralPath '.env') {
    $m = Select-String -Path '.env' -Pattern '^TSENAKO_PORT=(.+)$' -ErrorAction SilentlyContinue
    if ($m) { $port = $m.Matches[0].Groups[1].Value.Trim() }
    $o = Select-String -Path '.env' -Pattern '^PHONE_SCAN_ORIGIN=(.+)$' -ErrorAction SilentlyContinue
    if ($o) { Write-Host "Origine HTTPS LAN configuree : $($o.Matches[0].Groups[1].Value.Trim())" }
}

$certPath = Join-Path $PSScriptRoot 'certificat-public\tsenako-lan-root.crt'
if (Test-Path -LiteralPath $certPath) {
    $certObj = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($certPath)
    Write-Host "Certificat public LAN : present (valide jusqu au $($certObj.NotAfter.ToString('yyyy-MM-dd')))"
}

try {
    $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 -Uri "http://127.0.0.1:$port/api/health"
    Write-Host "Caisse PC locale (http://127.0.0.1:$port/login) : EN LIGNE (HTTP $($r.StatusCode))" -ForegroundColor Green
} catch {
    Write-Host "Caisse PC locale (http://127.0.0.1:$port/login) : HORS LIGNE" -ForegroundColor Red
}

$backupDir = Join-Path $PSScriptRoot 'Sauvegardes'
if (Test-Path -LiteralPath $backupDir) {
    $dumps = Get-ChildItem -LiteralPath $backupDir -Filter '*.dump' | Sort-Object LastWriteTime -Descending
    Write-Host "Sauvegardes locales : $($dumps.Count) fichier(s)."
    if ($dumps.Count -gt 0) {
        Write-Host "Derniere sauvegarde : $($dumps[0].Name) ($($dumps[0].LastWriteTime))"
    }
} else {
    Write-Host 'Sauvegardes locales : aucune (lancez Sauvegarder.cmd).' -ForegroundColor Yellow
}

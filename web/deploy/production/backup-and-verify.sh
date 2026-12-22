#!/usr/bin/env bash
# Lot 7 — Sauvegarde PostgreSQL automatisée + vérification par restauration sur base distincte.
# Usage :
#   PG_CONTAINER=tsenako-phone-scan-test PG_USER=tester SOURCE_DB=... VERIFY_DB=... BACKUP_DIR=... ./backup-and-verify.sh
set -euo pipefail

PG_CONTAINER="${PG_CONTAINER:-tsenako-phone-scan-test}"
PG_USER="${PG_USER:-tester}"
SOURCE_DB="${SOURCE_DB:?SOURCE_DB requis}"
VERIFY_DB="${VERIFY_DB:-${SOURCE_DB}_restore_check}"
BACKUP_DIR="${BACKUP_DIR:-/tmp/tsenako-backups}"

if [[ "$VERIFY_DB" == "$SOURCE_DB" ]]; then
  echo "ERREUR : VERIFY_DB doit être distinct de SOURCE_DB." >&2
  exit 1
fi

mkdir -p "$BACKUP_DIR"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
DUMP_FILE="${BACKUP_DIR}/${SOURCE_DB}-${STAMP}.dump"

echo "[1/4] Création de la sauvegarde logique compressée : ${DUMP_FILE}"
CONTAINER_DUMP="/tmp/tsenako_backup_${STAMP}.dump"
docker exec "$PG_CONTAINER" pg_dump -U "$PG_USER" -d "$SOURCE_DB" -Fc -f "$CONTAINER_DUMP"
docker cp "${PG_CONTAINER}:${CONTAINER_DUMP}" "$DUMP_FILE"
docker exec "$PG_CONTAINER" rm -f "$CONTAINER_DUMP"
SHA256="$(sha256sum "$DUMP_FILE" | awk '{print $1}')"
SIZE_BYTES="$(stat -c%s "$DUMP_FILE")"
if [[ "$SIZE_BYTES" -lt 64 ]]; then
  echo "ERREUR : sauvegarde vide (${SIZE_BYTES} octets)." >&2
  exit 1
fi
printf '%s  %s\n' "$SHA256" "$(basename "$DUMP_FILE")" > "${DUMP_FILE}.sha256"

echo "[2/4] Restauration de contrôle sur base distincte (${VERIFY_DB}) et chronométrage RTO"
START_MS="$(date +%s%3N)"
docker exec "$PG_CONTAINER" psql -U "$PG_USER" -d postgres -v ON_ERROR_STOP=1 -c "DROP DATABASE IF EXISTS \"${VERIFY_DB}\" WITH (FORCE);" >/dev/null
docker exec "$PG_CONTAINER" psql -U "$PG_USER" -d postgres -v ON_ERROR_STOP=1 -c "CREATE DATABASE \"${VERIFY_DB}\";" >/dev/null
CONTAINER_RESTORE="/tmp/tsenako_restore_${STAMP}.dump"
docker cp "$DUMP_FILE" "${PG_CONTAINER}:${CONTAINER_RESTORE}"
docker exec "$PG_CONTAINER" pg_restore -U "$PG_USER" -d "$VERIFY_DB" --no-owner --no-privileges "$CONTAINER_RESTORE"
docker exec "$PG_CONTAINER" rm -f "$CONTAINER_RESTORE"
END_MS="$(date +%s%3N)"
DURATION_MS=$((END_MS - START_MS))

echo "[3/4] Contrôle d'intégrité des comptages (source vs base restaurée)"
QUERY='SELECT (SELECT count(*) FROM "Store"), (SELECT count(*) FROM "Product"), (SELECT count(*) FROM "Sale"), (SELECT count(*) FROM "StockMovement"), (SELECT count(*) FROM "PosRegister");'
SRC_COUNTS="$(docker exec "$PG_CONTAINER" psql -U "$PG_USER" -d "$SOURCE_DB" -tA -F '|' -c "$QUERY")"
RST_COUNTS="$(docker exec "$PG_CONTAINER" psql -U "$PG_USER" -d "$VERIFY_DB" -tA -F '|' -c "$QUERY")"

if [[ "$SRC_COUNTS" != "$RST_COUNTS" ]]; then
  echo "ÉCHEC intégrité : source=${SRC_COUNTS} vs restauré=${RST_COUNTS}" >&2
  exit 1
fi

echo "[4/4] Enregistrement de la preuve de sauvegarde vérifiée dans la base source"
REC_ID="$(cat /proc/sys/kernel/random/uuid)"
docker exec "$PG_CONTAINER" psql -U "$PG_USER" -d "$SOURCE_DB" -v ON_ERROR_STOP=1 -c "
  INSERT INTO \"BackupRecord\" (\"id\", \"filePath\", \"sha256\", \"sizeBytes\", \"verifiedAtUtc\", \"restoreDurationMs\", \"status\", \"details\")
  VALUES ('${REC_ID}', '${DUMP_FILE}', '${SHA256}', ${SIZE_BYTES}, NOW(), ${DURATION_MS}, 'verified', 'counts=${RST_COUNTS}');
  UPDATE \"Store\" SET \"lastVerifiedBackupAt\" = NOW(), \"lastBackupHash\" = '${SHA256}';
" >/dev/null

echo "OK sauvegarde vérifiée"
echo "  fichier=${DUMP_FILE}"
echo "  sha256=${SHA256}"
echo "  taille_octets=${SIZE_BYTES}"
echo "  duree_restauration_ms=${DURATION_MS}"
echo "  comptages_store_product_sale_movement_register=${RST_COUNTS}"

-- Additive migration for Tsenako hybrid production rollout (Lots 1-7):
-- Store register limits, catalog sync versioning, POS registers, offline quotas,
-- sale returns/cancellations, Excel import presets/runs, and backup verification records.

ALTER TABLE "Store"
  ADD COLUMN IF NOT EXISTS "maxRegisters" INTEGER NOT NULL DEFAULT 3,
  ADD COLUMN IF NOT EXISTS "catalogVersion" INTEGER NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS "lastVerifiedBackupAt" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "lastBackupHash" TEXT;

ALTER TABLE "Product"
  ADD COLUMN IF NOT EXISTS "syncVersion" INTEGER NOT NULL DEFAULT 1;

CREATE INDEX IF NOT EXISTS "Product_storeId_syncVersion_idx" ON "Product"("storeId", "syncVersion");

CREATE TABLE IF NOT EXISTS "PosRegister" (
  "id" TEXT NOT NULL,
  "storeId" TEXT NOT NULL,
  "name" TEXT NOT NULL,
  "tokenHash" TEXT NOT NULL,
  "active" BOOLEAN NOT NULL DEFAULT true,
  "canSellOnline" BOOLEAN NOT NULL DEFAULT true,
  "canSellOffline" BOOLEAN NOT NULL DEFAULT false,
  "offlineAuthExpiresAt" TIMESTAMP(3),
  "pendingRevocationAt" TIMESTAMP(3),
  "revokedAt" TIMESTAMP(3),
  "lastSeenAt" TIMESTAMP(3),
  "lastSyncedAt" TIMESTAMP(3),
  "lastKnownPendingCount" INTEGER NOT NULL DEFAULT 0,
  "lastKnownOldestPendingAt" TIMESTAMP(3),
  "createdAtUtc" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAtUtc" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "PosRegister_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "PosRegister_storeId_fkey" FOREIGN KEY ("storeId") REFERENCES "Store"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE UNIQUE INDEX IF NOT EXISTS "PosRegister_tokenHash_key" ON "PosRegister"("tokenHash");
CREATE INDEX IF NOT EXISTS "PosRegister_storeId_idx" ON "PosRegister"("storeId");

ALTER TABLE "Sale"
  ADD COLUMN IF NOT EXISTS "registerId" TEXT,
  ADD COLUMN IF NOT EXISTS "soldOffline" BOOLEAN NOT NULL DEFAULT false;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'Sale_registerId_fkey') THEN
    ALTER TABLE "Sale"
      ADD CONSTRAINT "Sale_registerId_fkey" FOREIGN KEY ("registerId") REFERENCES "PosRegister"("id") ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS "Sale_storeId_saleDate_idx" ON "Sale"("storeId", "saleDate");
CREATE INDEX IF NOT EXISTS "Sale_registerId_idx" ON "Sale"("registerId");

CREATE TABLE IF NOT EXISTS "OfflineQuota" (
  "id" TEXT NOT NULL,
  "storeId" TEXT NOT NULL,
  "registerId" TEXT NOT NULL,
  "productId" TEXT NOT NULL,
  "allocatedScaled" INTEGER NOT NULL DEFAULT 0,
  "consumedOfflineScaled" INTEGER NOT NULL DEFAULT 0,
  "version" INTEGER NOT NULL DEFAULT 1,
  "updatedAtUtc" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "OfflineQuota_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "OfflineQuota_storeId_fkey" FOREIGN KEY ("storeId") REFERENCES "Store"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "OfflineQuota_registerId_fkey" FOREIGN KEY ("registerId") REFERENCES "PosRegister"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "OfflineQuota_productId_fkey" FOREIGN KEY ("productId") REFERENCES "Product"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE UNIQUE INDEX IF NOT EXISTS "OfflineQuota_registerId_productId_key" ON "OfflineQuota"("registerId", "productId");
CREATE INDEX IF NOT EXISTS "OfflineQuota_storeId_productId_idx" ON "OfflineQuota"("storeId", "productId");

CREATE TABLE IF NOT EXISTS "SaleReturn" (
  "id" TEXT NOT NULL,
  "storeId" TEXT NOT NULL,
  "saleId" TEXT NOT NULL,
  "kind" TEXT NOT NULL,
  "documentNumber" TEXT NOT NULL,
  "operationId" TEXT NOT NULL,
  "reason" TEXT NOT NULL,
  "totalRefundMinor" INTEGER NOT NULL,
  "createdByUserId" TEXT,
  "returnDate" TIMESTAMP(3) NOT NULL,
  "createdAtUtc" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "SaleReturn_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "SaleReturn_storeId_fkey" FOREIGN KEY ("storeId") REFERENCES "Store"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "SaleReturn_saleId_fkey" FOREIGN KEY ("saleId") REFERENCES "Sale"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE UNIQUE INDEX IF NOT EXISTS "SaleReturn_operationId_key" ON "SaleReturn"("operationId");
CREATE INDEX IF NOT EXISTS "SaleReturn_storeId_saleId_idx" ON "SaleReturn"("storeId", "saleId");

CREATE TABLE IF NOT EXISTS "SaleReturnLine" (
  "id" TEXT NOT NULL,
  "saleReturnId" TEXT NOT NULL,
  "saleLineId" TEXT NOT NULL,
  "productId" TEXT NOT NULL,
  "quantityReturnedScaled" INTEGER NOT NULL,
  "refundMinor" INTEGER NOT NULL,
  "createdAtUtc" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "SaleReturnLine_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "SaleReturnLine_saleReturnId_fkey" FOREIGN KEY ("saleReturnId") REFERENCES "SaleReturn"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "SaleReturnLine_saleLineId_fkey" FOREIGN KEY ("saleLineId") REFERENCES "SaleLine"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT "SaleReturnLine_productId_fkey" FOREIGN KEY ("productId") REFERENCES "Product"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS "SaleReturnLine_saleLineId_idx" ON "SaleReturnLine"("saleLineId");

CREATE TABLE IF NOT EXISTS "ImportMappingPreset" (
  "id" TEXT NOT NULL,
  "storeId" TEXT NOT NULL,
  "name" TEXT NOT NULL,
  "importKind" TEXT NOT NULL,
  "matchKey" TEXT NOT NULL DEFAULT 'internalCode',
  "mappingJson" TEXT NOT NULL,
  "updatedAtUtc" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "ImportMappingPreset_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "ImportMappingPreset_storeId_fkey" FOREIGN KEY ("storeId") REFERENCES "Store"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE UNIQUE INDEX IF NOT EXISTS "ImportMappingPreset_storeId_name_importKind_key" ON "ImportMappingPreset"("storeId", "name", "importKind");

CREATE TABLE IF NOT EXISTS "ImportRun" (
  "id" TEXT NOT NULL,
  "storeId" TEXT NOT NULL,
  "operationId" TEXT NOT NULL,
  "importKind" TEXT NOT NULL,
  "fileHash" TEXT NOT NULL,
  "createdCount" INTEGER NOT NULL DEFAULT 0,
  "updatedCount" INTEGER NOT NULL DEFAULT 0,
  "skippedCount" INTEGER NOT NULL DEFAULT 0,
  "rejectedCount" INTEGER NOT NULL DEFAULT 0,
  "reportJson" TEXT NOT NULL,
  "createdAtUtc" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "ImportRun_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "ImportRun_storeId_fkey" FOREIGN KEY ("storeId") REFERENCES "Store"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE UNIQUE INDEX IF NOT EXISTS "ImportRun_operationId_key" ON "ImportRun"("operationId");
CREATE INDEX IF NOT EXISTS "ImportRun_storeId_createdAtUtc_idx" ON "ImportRun"("storeId", "createdAtUtc");

CREATE TABLE IF NOT EXISTS "BackupRecord" (
  "id" TEXT NOT NULL,
  "storeId" TEXT,
  "filePath" TEXT NOT NULL,
  "sha256" TEXT NOT NULL,
  "sizeBytes" INTEGER NOT NULL,
  "verifiedAtUtc" TIMESTAMP(3),
  "restoreDurationMs" INTEGER,
  "status" TEXT NOT NULL DEFAULT 'created',
  "details" TEXT,
  "createdAtUtc" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "BackupRecord_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "BackupRecord_storeId_fkey" FOREIGN KEY ("storeId") REFERENCES "Store"("id") ON DELETE SET NULL ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS "BackupRecord_storeId_createdAtUtc_idx" ON "BackupRecord"("storeId", "createdAtUtc");

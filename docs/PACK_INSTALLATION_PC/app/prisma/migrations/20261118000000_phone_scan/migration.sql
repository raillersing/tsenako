CREATE TABLE "ScanSession" (
  "id" TEXT NOT NULL PRIMARY KEY,
  "storeId" TEXT NOT NULL REFERENCES "Store"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  "ownerId" TEXT NOT NULL REFERENCES "LocalUser"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  "pairingHash" TEXT NOT NULL UNIQUE,
  "pairingExpiresAt" TIMESTAMP(3) NOT NULL,
  "expiresAt" TIMESTAMP(3) NOT NULL,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "revokedAt" TIMESTAMP(3),
  "deviceId" TEXT,
  "deviceName" TEXT,
  "deviceTokenHash" TEXT UNIQUE,
  "verificationCode" TEXT,
  "approvedAt" TIMESTAMP(3)
);
CREATE INDEX "ScanSession_storeId_ownerId_idx" ON "ScanSession"("storeId", "ownerId");
CREATE TABLE "ScanEvent" (
  "id" TEXT NOT NULL PRIMARY KEY,
  "sessionId" TEXT NOT NULL REFERENCES "ScanSession"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  "barcode" TEXT NOT NULL,
  "productId" TEXT,
  "productName" TEXT,
  "receivedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "ScanEvent_sessionId_receivedAt_id_idx" ON "ScanEvent"("sessionId", "receivedAt", "id");

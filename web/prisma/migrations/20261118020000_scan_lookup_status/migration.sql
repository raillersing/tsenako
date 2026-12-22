ALTER TABLE "ScanEvent" ADD COLUMN "lookupStatus" TEXT NOT NULL DEFAULT 'unknown';
UPDATE "ScanEvent" SET "lookupStatus" = 'found' WHERE "productId" IS NOT NULL;

ALTER TABLE "ScanSession" ADD COLUMN "nextSequence" INTEGER NOT NULL DEFAULT 0;
ALTER TABLE "ScanEvent" ADD COLUMN "sequence" INTEGER;
WITH numbered AS (
  SELECT id, ROW_NUMBER() OVER (PARTITION BY "sessionId" ORDER BY "receivedAt", id)::integer AS seq
  FROM "ScanEvent"
)
UPDATE "ScanEvent" e SET "sequence" = numbered.seq FROM numbered WHERE e.id = numbered.id;
UPDATE "ScanSession" s SET "nextSequence" = COALESCE((SELECT MAX(e."sequence") FROM "ScanEvent" e WHERE e."sessionId" = s.id), 0);
ALTER TABLE "ScanEvent" ALTER COLUMN "sequence" SET NOT NULL;
CREATE UNIQUE INDEX "ScanEvent_sessionId_sequence_key" ON "ScanEvent"("sessionId", "sequence");

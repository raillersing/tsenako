CREATE TABLE "BusinessOperation" (
 "id" TEXT NOT NULL PRIMARY KEY,
 "storeId" TEXT NOT NULL REFERENCES "Store"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
 "kind" TEXT NOT NULL,
 "requestHash" TEXT NOT NULL,
 "resultId" TEXT NOT NULL,
 "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "BusinessOperation_storeId_idx" ON "BusinessOperation"("storeId");

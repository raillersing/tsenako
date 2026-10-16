import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';

export async function GET(req: NextRequest) {
  try {
    const { searchParams } = new URL(req.url);
    const storeId = searchParams.get('storeId');
    const since = searchParams.get('since');
    const sinceDate = since ? new Date(since) : new Date(0);
    if (!storeId) return NextResponse.json({ error: 'storeId requis' }, { status: 400 });
    const [products, categories, barcodes, batches, movements, sales] = await Promise.all([
      prisma.product.findMany({ where: { storeId, updatedAtUtc: { gt: sinceDate } }, take: 500 }),
      prisma.category.findMany({ where: { storeId }, take: 500 }),
      prisma.productBarcode.findMany({ where: { product: { storeId } }, take: 500 }),
      prisma.stockBatch.findMany({ where: { product: { storeId } }, take: 500 }),
      prisma.stockMovement.findMany({ where: { storeId, createdAtUtc: { gt: sinceDate } }, take: 1000 }),
      prisma.sale.findMany({ where: { storeId, createdAtUtc: { gt: sinceDate } }, take: 500 }),
    ]);
    return NextResponse.json({ products, categories, barcodes, batches, movements, sales, serverTime: new Date().toISOString() });
  } catch {
    return NextResponse.json({ products: [], categories: [] });
  }
}

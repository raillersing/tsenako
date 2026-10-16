import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';

export async function GET(req: NextRequest) {
  try {
    const { searchParams } = new URL(req.url);
    const limit = Math.min(Number(searchParams.get('limit') ?? 100), 500);
    const q = searchParams.get('q') ?? '';
    const products = await prisma.product.findMany({
      where: q ? { OR: [{ name: { contains: q, mode: 'insensitive' } }, { internalCode: { contains: q } }], archived: false } : { archived: false },
      take: limit,
      orderBy: { updatedAtUtc: 'desc' },
    });
    return NextResponse.json(products);
  } catch {
    return NextResponse.json([], { status: 200 });
  }
}

export async function POST(req: NextRequest) {
  try {
    const b = await req.json();
    const now = new Date();
    const p = await prisma.product.create({
      data: {
        id: b.id ?? crypto.randomUUID(),
        storeId: b.storeId,
        categoryId: b.categoryId ?? null,
        internalCode: b.internalCode,
        name: b.name,
        unit: b.unit ?? 'pcs',
        quantityScale: b.quantityScale ?? 1000,
        salePriceMinor: b.salePriceMinor,
        minStockScaled: b.minStockScaled ?? 0,
        trackExpiry: !!b.trackExpiry,
        createdAtUtc: now,
        updatedAtUtc: now,
      },
    });
    if (b.barcode) {
      await prisma.productBarcode.create({
        data: { id: crypto.randomUUID(), productId: p.id, rawCode: b.barcode, normalizedCode: b.barcode.replace(/\s+/g, ''), createdAtUtc: now },
      });
    }
    return NextResponse.json(p);
  } catch (e: any) {
    return NextResponse.json({ error: String(e?.message ?? e).slice(0, 500) }, { status: 400 });
  }
}

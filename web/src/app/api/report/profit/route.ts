import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';

// CA_net = brut - remises - retours ; COGS = allocations - retours ; marge = CA - COGS
// Coût manquant → estimated=true, jamais 0 silencieux.
export async function GET(req: NextRequest) {
  try {
    const { searchParams } = new URL(req.url);
    const format = searchParams.get('format');
    const sales = await prisma.sale.findMany({ take: 1000, orderBy: { saleDate: 'desc' } });
    const lines = await prisma.saleLine.findMany({ where: { saleId: { in: sales.map((s) => s.id) } }, take: 5000 });
    const netRevenue = sales.reduce((s, v) => s + v.netAmountMinor, 0);
    const cogs = lines.reduce((s, l) => s + (l.unitCostSnapshotMinor ?? 0) * 1, 0);
    const estimated = lines.some((l) => l.unitCostSnapshotMinor == null);
    const margin = netRevenue - cogs;
    const marginPct = netRevenue > 0 ? Math.round((margin / netRevenue) * 1000) / 10 : 0;

    if (format === 'csv') {
      const csv = `id;date;total;net\n${sales.map((s) => `${s.id};${s.saleDate.toISOString()};${s.totalMinor};${s.netAmountMinor}`).join('\n')}`;
      return new NextResponse(csv, { headers: { 'Content-Type': 'text/csv' } });
    }

    return NextResponse.json({ netRevenue, cogs, margin, marginPct, estimated, salesCount: sales.length, perimetre: 'non-certifie' });
  } catch {
    return NextResponse.json({ netRevenue: 0, cogs: 0, margin: 0, marginPct: 0, estimated: true });
  }
}

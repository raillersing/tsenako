import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { businessOwner } from '@/lib/business-auth';
import { escapeCsvCell } from '@/lib/csv';

// CA_net = ventes nettes - retours/annulations ; COGS = allocations - retours ; marge = CA - COGS
// Coût manquant → estimated=true, jamais 0 silencieux.
export async function GET(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return NextResponse.json({ error: 'unauthorized' }, { status: 401, headers: { 'Cache-Control': 'no-store' } });
  try {
    const { searchParams } = new URL(req.url);
    const format = searchParams.get('format');
    if (format && format !== 'csv' && format !== 'json') {
      return NextResponse.json({ error: 'unsupported_format' }, { status: 400, headers: { 'Cache-Control': 'no-store' } });
    }

    const sales = await prisma.sale.findMany({
      where: { storeId: user.storeId },
      include: {
        lines: {
          include: {
            product: { select: { quantityScale: true } },
            returnLines: { select: { quantityReturnedScaled: true, refundMinor: true } },
          },
        },
        returns: { select: { totalRefundMinor: true } },
      },
      orderBy: { saleDate: 'desc' },
    });

    let grossNetSales = 0;
    let totalRefunds = 0;
    let cogs = 0;
    let missingCost = false;

    for (const sale of sales) {
      grossNetSales += sale.netAmountMinor;
      const saleRefund = sale.returns.reduce((s, r) => s + r.totalRefundMinor, 0);
      totalRefunds += saleRefund;

      for (const line of sale.lines) {
        const returnedScaled = line.returnLines.reduce((s, rl) => s + rl.quantityReturnedScaled, 0);
        const keptScaled = Math.max(0, line.quantityScaled - returnedScaled);
        if (keptScaled === 0) continue;
        if (line.unitCostSnapshotMinor == null) {
          missingCost = true;
          continue;
        }
        const scale = line.product.quantityScale > 0 ? line.product.quantityScale : 1000;
        cogs += Number((BigInt(line.unitCostSnapshotMinor) * BigInt(keptScaled) + BigInt(Math.floor(scale / 2))) / BigInt(scale));
      }
    }

    const netRevenue = Math.max(0, grossNetSales - totalRefunds);
    const estimated = missingCost || true; // Product scale is not snapshotted on SaleLine.
    const margin = netRevenue - cogs;
    const marginPct = netRevenue > 0 ? Math.round((margin / netRevenue) * 1000) / 10 : 0;

    if (format === 'csv') {
      const rows = [
        'id;document;date;statut;total;net;retours',
        ...sales.map((s) => {
          const ret = s.returns.reduce((sum, r) => sum + r.totalRefundMinor, 0);
          return [
            escapeCsvCell(s.id, ';'),
            escapeCsvCell(s.documentNumber, ';'),
            escapeCsvCell(s.saleDate.toISOString(), ';'),
            escapeCsvCell(s.status, ';'),
            escapeCsvCell(s.totalMinor, ';'),
            escapeCsvCell(s.netAmountMinor, ';'),
            escapeCsvCell(ret, ';'),
          ].join(';');
        }),
      ];
      return new NextResponse(rows.join('\n'), {
        headers: {
          'Content-Type': 'text/csv; charset=utf-8',
          'Content-Disposition': 'attachment; filename="rapport-marge.csv"',
          'Cache-Control': 'no-store',
        },
      });
    }

    return NextResponse.json(
      { netRevenue, totalRefunds, cogs, margin, marginPct, estimated, salesCount: sales.length, perimetre: 'non-certifie' },
      { headers: { 'Cache-Control': 'no-store' } }
    );
  } catch {
    return NextResponse.json({ error: 'service_unavailable' }, { status: 503, headers: { 'Cache-Control': 'no-store' } });
  }
}

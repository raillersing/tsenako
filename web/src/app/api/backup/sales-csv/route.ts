import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { businessOwner } from '@/lib/business-auth';
import { escapeCsvCell } from '@/lib/csv';
export async function GET(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return NextResponse.json({ error: 'unauthorized' }, { status: 401 });
  try {
    const sales = await prisma.sale.findMany({ where: { storeId: user.storeId }, orderBy: { saleDate: 'desc' }, take: 5000 });
    const csv = `id;document;date;total;net\n${sales.map((s) => [escapeCsvCell(s.id, ';'), escapeCsvCell(s.documentNumber, ';'), escapeCsvCell(s.saleDate.toISOString(), ';'), escapeCsvCell(s.totalMinor, ';'), escapeCsvCell(s.netAmountMinor, ';')].join(';')).join('\n')}`;
    return new NextResponse(csv, { headers: { 'Content-Type': 'text/csv; charset=utf-8', 'Content-Disposition': 'attachment; filename="ventes.csv"', 'Cache-Control': 'no-store' } });
  } catch { return NextResponse.json({ error: 'service_unavailable' }, { status: 503 }); }
}

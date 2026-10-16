import { NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';

export async function GET() {
  try {
    const sales = await prisma.sale.findMany({ take: 5000, orderBy: { saleDate: 'desc' } });
    const csv = `id;document;date;total;net\n${sales.map((s) => `${s.id};${s.documentNumber};${s.saleDate.toISOString()};${s.totalMinor};${s.netAmountMinor}`).join('\n')}`;
    return new NextResponse(csv, { headers: { 'Content-Type': 'text/csv', 'Content-Disposition': 'attachment; filename="ventes.csv"' } });
  } catch {
    return new NextResponse('id;document;date;total;net\n', { headers: { 'Content-Type': 'text/csv' } });
  }
}

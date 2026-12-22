import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { businessOwner } from '@/lib/business-auth';
export async function GET(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return NextResponse.json({ error: 'unauthorized' }, { status: 401 });
  try { return NextResponse.json(await prisma.cashAccount.findMany({ where: { storeId: user.storeId, active: true }, select: { id: true, name: true, accountType: true }, orderBy: { name: 'asc' } }), { headers: { 'Cache-Control': 'no-store' } }); }
  catch { return NextResponse.json({ error: 'service_unavailable' }, { status: 503 }); }
}

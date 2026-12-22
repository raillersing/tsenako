import { cookies } from 'next/headers';
import { actorFromToken } from '@/lib/permissions';
import { SellClient } from './SellClient';

export const dynamic = 'force-dynamic';

export default async function SellPage() {
  const user = await actorFromToken((await cookies()).get('tsenako_session')?.value);
  return <SellClient storeId={user?.storeId ?? null} />;
}

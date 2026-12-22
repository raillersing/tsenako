import { NextResponse } from 'next/server';

// The legacy dispatcher acknowledged receipt operations without committing them
// and created incomplete sales. Preserve the client outbox until a transactional
// sync protocol is implemented and qualified.
export async function POST() {
  return NextResponse.json(
    { error: 'business_sync_unavailable', accepted: [] },
    { status: 503, headers: { 'Cache-Control': 'no-store' } },
  );
}

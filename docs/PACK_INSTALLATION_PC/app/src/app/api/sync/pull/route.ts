import { NextResponse } from 'next/server';

// The previous client-clock cursor and fixed-size unpaginated queries could
// silently lose records. Preserve client cursors until a durable feed exists.
export async function GET() {
  return NextResponse.json(
    { error: 'business_sync_unavailable' },
    { status: 503, headers: { 'Cache-Control': 'no-store' } },
  );
}

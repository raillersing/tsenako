import { NextResponse } from 'next/server';
// The former response was a count manifest, not a restorable backup.
export async function GET() { return NextResponse.json({ error: 'backup_unavailable' }, { status: 503 }); }

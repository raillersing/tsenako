import bcrypt from 'bcryptjs';
import { createHash, timingSafeEqual } from 'node:crypto';
import { SignJWT, jwtVerify } from 'jose';

function getSecret(): Uint8Array {
  const raw = process.env.AUTH_SECRET;
  if (!raw || raw.length < 32) {
    throw new Error('AUTH_SECRET must be configured with at least 32 characters');
  }
  return new TextEncoder().encode(raw);
}

export async function hashPassword(pinOrPassword: string): Promise<string> {
  const salt = await bcrypt.genSalt(10);
  return bcrypt.hash(pinOrPassword, salt);
}

export async function verifyPassword(plain: string, hash: string): Promise<boolean> {
  // Support ancien format mobile SHA256:salt:hash pour migration
  if (hash.includes(':') && !hash.startsWith('$2')) {
    const parts = hash.split(':');
    if (parts.length !== 2 || !parts[0] || !/^[0-9a-f]{64}$/i.test(parts[1])) {
      return false;
    }
    const salt = Buffer.from(parts[0], 'base64');
    const actual = createHash('sha256').update(Buffer.concat([salt, Buffer.from(plain, 'utf8')])).digest();
    const expected = Buffer.from(parts[1], 'hex');
    if (actual.length !== expected.length) return false;
    return timingSafeEqual(actual, expected);
  }
  return bcrypt.compare(plain, hash);
}

export async function signSession(payload: { userId: string; storeId: string; role: string; sessionId: string }) {
  return new SignJWT(payload)
    .setProtectedHeader({ alg: 'HS256' })
    .setIssuedAt()
    .setExpirationTime('12h')
    .sign(getSecret());
}

export async function verifySession(token: string) {
  const { payload } = await jwtVerify(token, getSecret());
  return payload as { userId: string; storeId: string; role: string; sessionId: string };
}

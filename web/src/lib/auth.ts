import bcrypt from 'bcryptjs';
import { SignJWT, jwtVerify } from 'jose';

const secret = new TextEncoder().encode(process.env.AUTH_SECRET ?? 'dev-secret-change-me-32-chars-min');

export async function hashPassword(pinOrPassword: string): Promise<string> {
  const salt = await bcrypt.genSalt(10);
  return bcrypt.hash(pinOrPassword, salt);
}

export async function verifyPassword(plain: string, hash: string): Promise<boolean> {
  // Support ancien format mobile SHA256:salt:hash pour migration
  if (hash.includes(':') && !hash.startsWith('$2')) {
    const { createHash } = await import('crypto');
    const [saltB64, digest] = hash.split(':');
    const salt = Buffer.from(saltB64, 'base64');
    const h = createHash('sha256').update(Buffer.concat([salt, Buffer.from(plain, 'utf8')])).digest('hex');
    return h === digest;
  }
  return bcrypt.compare(plain, hash);
}

export async function signSession(payload: { userId: string; storeId: string; role: string }) {
  return new SignJWT(payload)
    .setProtectedHeader({ alg: 'HS256' })
    .setIssuedAt()
    .setExpirationTime('12h')
    .sign(secret);
}

export async function verifySession(token: string) {
  const { payload } = await jwtVerify(token, secret);
  return payload as { userId: string; storeId: string; role: string };
}

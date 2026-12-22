import { createHash, randomBytes } from 'node:crypto';
import type { NextRequest } from 'next/server';
import type { PosRegister } from '@prisma/client';
import { prisma } from './prisma';

export function hashRegisterToken(token: string): string {
  return createHash('sha256').update(token).digest('hex');
}

export function generateRegisterToken(): string {
  return randomBytes(32).toString('base64url');
}

export async function authenticateRegister(req: NextRequest): Promise<PosRegister | null> {
  const auth = req.headers.get('authorization');
  if (!auth || !auth.startsWith('Bearer ')) return null;
  const token = auth.slice(7).trim();
  if (!token || token.length < 16 || token.length > 200) return null;
  try {
    return await prisma.posRegister.findUnique({
      where: { tokenHash: hashRegisterToken(token) },
    });
  } catch {
    return null;
  }
}

export function isOfflineAuthExpired(register: Pick<PosRegister, 'offlineAuthExpiresAt'>, now = new Date()): boolean {
  return register.offlineAuthExpiresAt != null && register.offlineAuthExpiresAt <= now;
}

export function canAcceptNewOfflineSale(
  register: Pick<PosRegister, 'active' | 'canSellOffline' | 'offlineAuthExpiresAt' | 'pendingRevocationAt' | 'revokedAt'>,
  now = new Date()
): boolean {
  return (
    register.active &&
    register.canSellOffline &&
    register.revokedAt == null &&
    register.pendingRevocationAt == null &&
    !isOfflineAuthExpired(register, now)
  );
}

/**
 * A register that was placed in pending revocation (or whose offline authorization
 * has expired) is still allowed to reconcile sales that were already recorded locally
 * before revocation completed. Once fully revoked (`revokedAt != null`), no further
 * writes are accepted.
 */
export function canReconcileRecordedOfflineSale(
  register: Pick<PosRegister, 'canSellOffline' | 'pendingRevocationAt' | 'revokedAt'>
): boolean {
  return register.revokedAt == null && (register.canSellOffline || register.pendingRevocationAt != null);
}

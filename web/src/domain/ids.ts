import { v4 as uuidv4 } from 'uuid';

export function newId(): string {
  return uuidv4();
}

export function newOperationId(): string {
  return uuidv4();
}

export type Result<T, E> = { ok: true; value: T } | { ok: false; error: E };

export function ok<T>(value: T): Result<T, never> {
  return { ok: true, value };
}

export function err<E>(error: E): Result<never, E> {
  return { ok: false, error };
}

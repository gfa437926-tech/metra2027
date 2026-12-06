import { Injectable, PLATFORM_ID, inject } from '@angular/core';
import { isPlatformBrowser } from '@angular/common';

export interface ObservationDraftScope {
  accountId: string;
  stationId: string;
  kind: string;
}

interface StoredDraft<T> {
  version: 1;
  accountId: string;
  stationId: string;
  kind: string;
  savedAt: string;
  data: T;
}

/**
 * Tab-session draft storage. Drafts are isolated by authenticated account,
 * station and form kind; no auth token or server permission is stored here.
 * The API intentionally exposes no cross-scope listing operation.
 */
@Injectable({ providedIn: 'root' })
export class ScopedObservationDraftStore {
  private readonly platformId = inject(PLATFORM_ID);
  private readonly prefix = 'metra:observation-draft:v1:';
  private readonly maxBytes = 64 * 1024;
  private readonly maxAgeMs = 7 * 24 * 60 * 60 * 1000;

  save<T>(scope: ObservationDraftScope, data: T): boolean {
    const storage = this.storage();
    if (!storage || !this.validScope(scope) || !data || typeof data !== 'object' || Array.isArray(data) || !this.isSafeDraftValue(data)) return false;

    try {
      if (this.containsCredentialField(data)) {
        try { storage.removeItem(this.key(scope)); } catch { /* fail closed */ }
        return false;
      }
      const envelope: StoredDraft<T> = {
        version: 1,
        accountId: scope.accountId,
        stationId: scope.stationId,
        kind: scope.kind,
        savedAt: new Date().toISOString(),
        data
      };
      const serialized = JSON.stringify(envelope);
      if (new TextEncoder().encode(serialized).byteLength > this.maxBytes) {
        // Do not leave an older snapshot that could be mistaken for the latest
        // form after a newer save was rejected for exceeding the storage limit.
        try { storage.removeItem(this.key(scope)); } catch { /* fail closed */ }
        return false;
      }
      storage.setItem(this.key(scope), serialized);
      return true;
    } catch {
      // Never leave an older snapshot looking current after a failed newer save.
      try { storage.removeItem(this.key(scope)); } catch { /* storage remains unavailable */ }
      return false;
    }
  }

  load<T>(scope: ObservationDraftScope): T | null {
    const storage = this.storage();
    if (!storage || !this.validScope(scope)) return null;

    try {
      const key = this.key(scope);
      const raw = storage.getItem(key);
      if (!raw) return null;
      if (new TextEncoder().encode(raw).byteLength > this.maxBytes) {
        try { storage.removeItem(key); } catch { /* storage remains unavailable */ }
        return null;
      }
      const value = JSON.parse(raw) as Partial<StoredDraft<T>>;
      if (value.version !== 1 ||
          value.accountId !== scope.accountId ||
          value.stationId !== scope.stationId ||
          value.kind !== scope.kind ||
          typeof value.savedAt !== 'string' ||
          !Number.isFinite(Date.parse(value.savedAt)) ||
          Date.parse(value.savedAt) > Date.now() ||
          Date.now() - Date.parse(value.savedAt) > this.maxAgeMs ||
          !value.data || typeof value.data !== 'object' || Array.isArray(value.data) ||
          !this.isSafeDraftValue(value.data) || this.containsCredentialField(value.data)) {
        storage.removeItem(key);
        return null;
      }
      return value.data as T;
    } catch {
      // Corrupt or unreadable entries must not be retried on every restore.
      try { storage.removeItem(this.key(scope)); } catch { /* storage remains unavailable */ }
      return null;
    }
  }

  remove(scope: ObservationDraftScope): void {
    const storage = this.storage();
    if (!storage || !this.validScope(scope)) return;
    try { storage.removeItem(this.key(scope)); } catch { /* fail closed */ }
  }

  /**
   * Accept only plain JSON data records. Accessors, custom prototypes and
   * toJSON hooks can otherwise change the serialized snapshot after inspection.
   */
  private isSafeDraftValue(value: unknown): boolean {
    const active = new WeakSet<object>();
    const visit = (current: unknown): boolean => {
      if (current === null || typeof current === 'string' || typeof current === 'boolean') return true;
      if (typeof current === 'number') return Number.isFinite(current);
      if (typeof current !== 'object') return false;
      if (active.has(current)) return false;
      const prototype = Object.getPrototypeOf(current);
      const isArray = Array.isArray(current);
      if (isArray ? prototype !== Array.prototype : prototype !== Object.prototype && prototype !== null) return false;
      active.add(current);
      try {
        for (const key of Reflect.ownKeys(current)) {
          if (typeof key !== 'string') return false;
          if (isArray && key === 'length') continue;
          if (key === 'toJSON' || key === '__proto__' || key === 'prototype' || key === 'constructor') return false;
          if (isArray && !/^(0|[1-9]\\d*)$/.test(key)) return false;
          const descriptor = Object.getOwnPropertyDescriptor(current, key);
          if (!descriptor || !descriptor.enumerable || !Object.prototype.hasOwnProperty.call(descriptor, 'value')) return false;
          if (!visit(descriptor.value)) return false;
        }
        return true;
      } finally {
        active.delete(current);
      }
    };
    try { return visit(value); } catch { return false; }
  }

  /** Prevent credentials accidentally embedded in a form object from entering browser storage. */
  private containsCredentialField(value: unknown): boolean {
    const pending: unknown[] = [value];
    const visited = new WeakSet<object>();
    // Match credential-bearing names, including decorated variants such as
    // passwordConfirmation, accessTokenExpiresAt, and refresh_token_value.
    // Draft form fields should never need these values; reject them fail-closed.
    const isCredentialField = (key: string): boolean =>
      /(?:access|refresh|id|bearer|session)token/.test(key) ||
      /password/.test(key) ||
      /authorization/.test(key) ||
      /(?:api|client)key/.test(key) ||
      /(?:client|app)secret/.test(key) ||
      /(?:private|signing)key/.test(key) ||
      /cookie/.test(key) ||
      /credential/.test(key) ||
      key === 'secret';

    while (pending.length > 0) {
      const current = pending.pop();
      if (!current || typeof current !== 'object') continue;
      if (visited.has(current)) continue;
      visited.add(current);

      for (const [key, child] of Object.entries(current)) {
        // Normalize separators and camelCase so equivalent credential names
        // cannot bypass the guard (for example access_token vs accessToken).
        const normalizedKey = key.replace(/[^a-z0-9]/gi, '').toLowerCase();
        if (isCredentialField(normalizedKey)) return true;
        if (child && typeof child === 'object') pending.push(child);
      }
    }
    return false;
  }

  private validScope(scope: ObservationDraftScope): boolean {
    return !!scope &&
      typeof scope.accountId === 'string' && scope.accountId.trim().length > 0 &&
      typeof scope.stationId === 'string' && scope.stationId.trim().length > 0 &&
      typeof scope.kind === 'string' && /^[a-z0-9_-]{1,32}$/i.test(scope.kind);
  }

  private key(scope: ObservationDraftScope): string {
    return this.prefix + encodeURIComponent(scope.accountId) + ':' +
      encodeURIComponent(scope.stationId) + ':' + encodeURIComponent(scope.kind);
  }

  private storage(): Storage | null {
    if (!isPlatformBrowser(this.platformId)) return null;
    try { return window.sessionStorage; } catch { return null; }
  }
}

import { Injectable } from '@angular/core';

/**
 * Keeps retry identities independent across forms and routes for this browser
 * session. The fingerprint is kept in memory only; it is never persisted as
 * it contains the observation payload.
 */
@Injectable({ providedIn: 'root' })
export class ObservationSubmissionIdentityService {
  private readonly identities = new Map<string, string>();
  // Bound retained payload fingerprints for long-lived tabs with many reports.
  private readonly maxEntries = 256;

  getOrCreate(fingerprint: string): string {
    if (!fingerprint || !fingerprint.trim()) {
      throw new Error('لا يمكن إنشاء هوية إعادة المحاولة دون بصمة طلب صالحة.');
    }

    const existing = this.identities.get(fingerprint);
    if (existing) {
      // Refresh insertion order so frequently retried submissions stay cached.
      this.identities.delete(fingerprint);
      this.identities.set(fingerprint, existing);
      return existing;
    }

    const identity = crypto.randomUUID();
    this.identities.set(fingerprint, identity);
    if (this.identities.size > this.maxEntries) {
      const oldestFingerprint = this.identities.keys().next().value;
      if (oldestFingerprint !== undefined) this.identities.delete(oldestFingerprint);
    }
    return identity;
  }

  retire(fingerprint: string): void {
    this.identities.delete(fingerprint);
  }
}

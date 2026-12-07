import { Injectable, inject, signal, computed } from '@angular/core';
import { Router } from '@angular/router';
import { AuthChangeEvent, Session } from '@supabase/supabase-js';
import { SupabaseAuthService } from '../supabase/supabase-auth.service';
import { ObservationApiService, StationDirectoryItem } from '../api/observation-api.service';

/**
 * Central session context for METRA Web.
 *
 * Rules enforced:
 * - Server-returned permissions only; missing permission data remains empty (Fail Closed).
 * - Switching station or account clears previous station-scoped state.
 * - No client-side elevation of privileges.
 * - Concurrent requests are invalidated when the authenticated identity changes.
 */
export interface MetraUserProfile {
  userId: string;
  email: string;
  displayName?: string;
  roles: string[];
  permissions: string[];
}

export interface ActiveStationState {
  station: StationDirectoryItem | null;
  loadedAt: number | null;
}

@Injectable({ providedIn: 'root' })
export class MetraSessionService {
  private readonly auth = inject(SupabaseAuthService);
  private readonly observationApi = inject(ObservationApiService);
  private readonly router = inject(Router);

  private readonly _user = signal<MetraUserProfile | null>(null);
  private readonly _activeStation = signal<ActiveStationState>({ station: null, loadedAt: null });
  private readonly _stations = signal<StationDirectoryItem[]>([]);
  private readonly _loading = signal(false);
  private readonly _error = signal<string | null>(null);
  private readonly _requestGeneration = signal(0);
  // Token epoch is separate from account/station generation so refresh does not invalidate submissions.
  private readonly _authTokenGeneration = signal(0);
  private initializationGeneration = 0;
  private stationDirectoryGeneration = 0;
  private stopAuthListener: (() => void) | null = null;

  readonly user = this._user.asReadonly();
  readonly activeStation = this._activeStation.asReadonly();
  readonly stations = this._stations.asReadonly();
  readonly loading = this._loading.asReadonly();
  readonly error = this._error.asReadonly();
  readonly requestGeneration = this._requestGeneration.asReadonly();

  readonly isAuthenticated = computed(() => !!this._user()?.userId);
  readonly hasActiveStation = computed(() => !!this._activeStation().station?.id);
  readonly activeStationId = computed(() => this._activeStation().station?.id ?? null);
  readonly activeStationName = computed(() => {
    const station = this._activeStation().station;
    return station ? (station.name_ar || station.name_en || station.local_station_code || station.id) : null;
  });

  /** Subscribe once to identity changes; the provider callback is kept synchronous. */
  watchAuthStateChanges(): void {
    if (this.stopAuthListener) return;
    this.stopAuthListener = this.auth.onAuthStateChange((event: AuthChangeEvent, session: Session | null) => {
      if (event === 'TOKEN_REFRESHED') {
        this._authTokenGeneration.update(generation => generation + 1);
      }

      if (!session?.user?.id) {
        const hadAuthenticatedUser = this.isAuthenticated();
        this.clearSession();
        if (hadAuthenticatedUser) {
          queueMicrotask(() => void this.router.navigateByUrl('/login'));
        }
        return;
      }

      const currentUserId = this._user()?.userId;
      if (event === 'INITIAL_SESSION' && !currentUserId) {
        // App bootstrap explicitly initializes after registering this listener.
        return;
      }

      if (currentUserId !== session.user.id) {
        // Includes cross-tab sign-in after this tab was previously signed out.
        // Remove the previous account before resolving the new identity.
        this.clearSession();
        // Supabase advises deferring follow-up auth calls out of its auth callback.
        queueMicrotask(() => void this.initialize());
        return;
      }

      if (event === 'USER_UPDATED') {
        queueMicrotask(() => void this.initialize());
      }
    });
  }

  /** Returns true only if the exact permission was supplied by a trusted server response. */
  hasPermission(permission: string): boolean {
    return this._user()?.permissions.includes(permission) ?? false;
  }

  hasAnyPermission(...permissions: string[]): boolean {
    return permissions.some(permission => this.hasPermission(permission));
  }

  /** Initialize once at application start and again only after an auth identity change. */
  async initialize(): Promise<void> {
    const generation = ++this.initializationGeneration;
    this._loading.set(true);
    this._error.set(null);

    try {
      const identity = await this.auth.getCurrentUser();
      if (generation !== this.initializationGeneration) return;

      if (!identity) {
        this.clearSession();
        return;
      }

      if (this._user()?.userId !== identity.id) {
        this.invalidateStationContext();
      }

      // No authority/permission endpoint is currently verified for this client.
      // Keep roles and permissions empty until an approved server contract is wired.
      this._user.set({
        userId: identity.id,
        email: identity.email,
        displayName: identity.email.split('@')[0],
        roles: [],
        permissions: []
      });

      if (this.observationApi.isConfigured) {
        await this.refreshStations();
      } else {
        this._stations.set([]);
        this.setActiveStation(null);
      }
    } catch (error: unknown) {
      if (generation !== this.initializationGeneration) return;
      this.clearSession();
      this._error.set(error instanceof Error ? error.message : 'تعذر تهيئة الجلسة');
    } finally {
      if (generation === this.initializationGeneration) this._loading.set(false);
    }
  }

  async refreshStations(): Promise<void> {
    // Only the newest directory request for this account may publish its result.
    const directoryGeneration = ++this.stationDirectoryGeneration;
    if (!this.observationApi.isConfigured || !this._user()?.userId) {
      this._stations.set([]);
      // Without a verified directory, no previously selected station remains trusted.
      this.setActiveStation(null);
      return;
    }

    const requestGeneration = this._requestGeneration();
    const userId = this._user()!.userId;
    try {
      const stations = await this.observationApi.getAllStations(userId);
      if (directoryGeneration !== this.stationDirectoryGeneration ||
          requestGeneration !== this._requestGeneration() || userId !== this._user()?.userId) return;
      const allowedStations = stations.filter(station => station.is_demo === false);
      this._stations.set(allowedStations);

      // A refreshed server directory is authoritative: revoke a station that
      // is no longer assigned/approved and invalidate its pending requests.
      const activeStation = this._activeStation();
      if (activeStation.station) {
        const refreshedStation = allowedStations.find(station => station.id === activeStation.station?.id);
        if (!refreshedStation) {
          this.setActiveStation(null);
        } else {
          this._activeStation.set({ station: refreshedStation, loadedAt: activeStation.loadedAt });
        }
      }
    } catch (error: unknown) {
      if (directoryGeneration === this.stationDirectoryGeneration &&
          requestGeneration === this._requestGeneration() && userId === this._user()?.userId) {
        this._error.set(error instanceof Error ? error.message : 'تعذر تحميل دليل المحطات');
        this._stations.set([]);
        // A failed refresh cannot prove the previous station assignment is
        // still valid. Revoke the active station and invalidate its pending work.
        this.setActiveStation(null);
      }
    }
  }

  /** Only a station present in the server-provided, non-demo directory can become active. */
  setActiveStation(station: StationDirectoryItem | null): void {
    const allowedStation = station
      ? this._stations().find(item => item.id === station.id && !item.is_demo) ?? null
      : null;

    this._requestGeneration.update(generation => generation + 1);
    this._activeStation.set({
      station: allowedStation,
      loadedAt: allowedStation ? Date.now() : null
    });
  }

  private invalidateStationContext(): void {
    this.stationDirectoryGeneration += 1;
    this._requestGeneration.update(generation => generation + 1);
    this._activeStation.set({ station: null, loadedAt: null });
    this._stations.set([]);
  }

  /** Clear all client session state on logout, expiry, or missing identity. */
  clearSession(): void {
    this.initializationGeneration += 1;
    this.stationDirectoryGeneration += 1;
    this._requestGeneration.update(generation => generation + 1);
    this._authTokenGeneration.update(generation => generation + 1);
    this._user.set(null);
    this._activeStation.set({ station: null, loadedAt: null });
    this._stations.set([]);
    this._loading.set(false);
    this._error.set(null);
  }

  async signOut(): Promise<void> {
    // Fail closed immediately; do not leave the previous account visible while sign-out is pending.
    this.clearSession();
    try {
      await this.auth.signOut();
    } finally {
      await this.router.navigateByUrl('/login');
    }
  }

  async handleSessionExpired(): Promise<void> {
    if (!this.isAuthenticated()) return;
    this.clearSession();
    await this.router.navigateByUrl('/login');
  }

  getGeneration(): number {
    return this._requestGeneration();
  }

  getAuthTokenGeneration(): number {
    return this._authTokenGeneration();
  }

  isAuthTokenGenerationCurrent(generation: number): boolean {
    return generation === this._authTokenGeneration();
  }

  isGenerationCurrent(generation: number): boolean {
    return generation === this._requestGeneration();
  }
}

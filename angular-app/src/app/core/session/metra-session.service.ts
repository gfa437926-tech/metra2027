import { Injectable, inject, signal, computed } from '@angular/core';
import { Router } from '@angular/router';
import { SupabaseAuthService } from '../supabase/supabase-auth.service';
import { ObservationApiService, StationDirectoryItem } from '../api/observation-api.service';

/**
 * Central session context for METRA Web.
 *
 * Rules enforced:
 * - Source of truth for permissions is the .NET API only (Fail Closed).
 * - Switching station or account clears previous station-scoped data.
 * - No client-side elevation of privileges.
 * - Concurrent requests are guarded against account/station switch.
 */
export interface MetraUserProfile {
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

  // Signals for reactive UI
  private readonly _user = signal<MetraUserProfile | null>(null);
  private readonly _activeStation = signal<ActiveStationState>({ station: null, loadedAt: null });
  private readonly _stations = signal<StationDirectoryItem[]>([]);
  private readonly _loading = signal(false);
  private readonly _error = signal<string | null>(null);
  private readonly _requestGeneration = signal(0); // increments on every switch to invalidate in-flight work
  private stationRefreshSequence = 0;

  readonly user = this._user.asReadonly();
  readonly activeStation = this._activeStation.asReadonly();
  readonly stations = this._stations.asReadonly();
  readonly loading = this._loading.asReadonly();
  readonly error = this._error.asReadonly();
  readonly requestGeneration = this._requestGeneration.asReadonly();

  readonly isAuthenticated = computed(() => !!this._user()?.email);
  readonly hasActiveStation = computed(() => !!this._activeStation().station?.id);
  readonly activeStationId = computed(() => this._activeStation().station?.id ?? null);
  readonly activeStationName = computed(() => {
    const s = this._activeStation().station;
    return s ? (s.name_ar || s.name_en || s.local_station_code || s.id) : null;
  });

  /** Returns true only if the user has the exact permission string returned by the server. */
  hasPermission(permission: string): boolean {
    const perms = this._user()?.permissions ?? [];
    return perms.includes(permission);
  }

  hasAnyPermission(...permissions: string[]): boolean {
    return permissions.some(p => this.hasPermission(p));
  }

  /** Call after successful login or on app bootstrap. */
  async initialize(): Promise<void> {
    // A newer bootstrap supersedes older work. Logout/account or station
    // changes also advance this generation and make this result stale.
    this._requestGeneration.update(g => g + 1);
    const generation = this._requestGeneration();
    // Clear the previous identity's station-scoped context immediately. A
    // different account must never see the previous account's station list
    // while the new identity lookup is pending.
    this._user.set(null);
    this._activeStation.set({ station: null, loadedAt: null });
    this._stations.set([]);
    this._loading.set(true);
    this._error.set(null);
    try {
      const email = await this.auth.getCurrentUserEmail();
      if (!this.isGenerationCurrent(generation)) return;

      if (!email) {
        this.clearSession();
        return;
      }

      // Permissions remain empty until the server access-context contract is
      // loaded; the UI must fail closed rather than infer permissions.
      this._user.set({
        email,
        displayName: email.split('@')[0],
        roles: [],
        permissions: []
      });

      // Load stations only if API is configured. Never invent data.
      if (this.observationApi.isConfigured) {
        await this.refreshStations();
      }
    } catch (err) {
      if (this.isGenerationCurrent(generation)) {
        const message = err instanceof Error ? err.message : 'تعذر تهيئة الجلسة';
        this.clearSession();
        // clearSession resets all identity state; restore the diagnostic only
        // after sensitive session data has been removed.
        this._error.set(message);
      }
    } finally {
      // A stale request must not change the loading state of a newer session.
      if (this.isGenerationCurrent(generation)) this._loading.set(false);
    }
  }

  async refreshStations(): Promise<void> {
    const gen = this._requestGeneration();
    const refreshSequence = ++this.stationRefreshSequence;
    if (!this.observationApi.isConfigured) {
      this._stations.set([]);
      this._loading.set(false);
      return;
    }

    this._loading.set(true);
    try {
      const list = await this.observationApi.getAllStations();
      // A newer refresh, account switch, or station switch supersedes this response.
      if (gen !== this._requestGeneration() || refreshSequence !== this.stationRefreshSequence) return;
      this._stations.set(list.filter(s => !s.is_demo)); // never treat demo as real operational data
      this._error.set(null);
    } catch (err) {
      if (gen === this._requestGeneration() && refreshSequence === this.stationRefreshSequence) {
        this._error.set(err instanceof Error ? err.message : 'تعذر تحميل دليل المحطات');
        this._stations.set([]);
      }
    } finally {
      if (gen === this._requestGeneration() && refreshSequence === this.stationRefreshSequence) {
        this._loading.set(false);
      }
    }
  }

  /**
   * Set the active station. Clears any previous station-scoped state.
   * Does NOT grant extra permissions – only stores the station the server already allows.
   */
  setActiveStation(station: StationDirectoryItem | null): void {
    // Invalidate any in-flight station-scoped requests
    this._requestGeneration.update(g => g + 1);
    this._loading.set(false);

    this._activeStation.set({
      station,
      loadedAt: station ? Date.now() : null
    });
  }

  /** Clear everything on logout or session expiry. */
  clearSession(): void {
    this._requestGeneration.update(g => g + 1);
    this._user.set(null);
    this._activeStation.set({ station: null, loadedAt: null });
    this._stations.set([]);
    this._error.set(null);
    this._loading.set(false);
  }

  async signOut(): Promise<void> {
    try {
      await this.auth.signOut();
    } finally {
      this.clearSession();
      await this.router.navigateByUrl('/login');
    }
  }

  /** Called when the backend reports that the token is no longer valid. */
  async handleSessionExpired(): Promise<void> {
    this.clearSession();
    await this.router.navigateByUrl('/login');
  }

  /**
   * Guard helper: returns the current generation so callers can abort
   * if a switch occurred while they were working.
   */
  getGeneration(): number {
    return this._requestGeneration();
  }

  isGenerationCurrent(generation: number): boolean {
    return generation === this._requestGeneration();
  }
}

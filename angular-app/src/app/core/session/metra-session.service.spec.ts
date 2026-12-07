import { TestBed } from '@angular/core/testing';
import { MetraSessionService } from './metra-session.service';
import { SupabaseAuthService } from '../supabase/supabase-auth.service';
import { ObservationApiService, StationDirectoryItem } from '../api/observation-api.service';
import { Router } from '@angular/router';
import { Session } from '@supabase/supabase-js';

describe('MetraSessionService', () => {
  let service: MetraSessionService;
  let authMock: jasmine.SpyObj<SupabaseAuthService>;
  let apiMock: jasmine.SpyObj<ObservationApiService>;
  let routerMock: jasmine.SpyObj<Router>;
  let apiConfigured: boolean;

  const station = (id: string, isDemo = false): StationDirectoryItem => ({
    id,
    local_station_code: 'TST',
    wmo_station_id: null,
    name_ar: 'محطة اختبار',
    name_en: 'Test station',
    station_type: 'classic',
    operational_status: 'active',
    approval_status: 'approved',
    is_demo: isDemo,
    elevation_m: null,
    station_coordinates: []
  });

  beforeEach(() => {
    apiConfigured = false;
    authMock = jasmine.createSpyObj('SupabaseAuthService', [
      'getCurrentUser', 'getCurrentUserEmail', 'signOut', 'onAuthStateChange'
    ]);
    apiMock = jasmine.createSpyObj('ObservationApiService', ['getAllStations']);
    routerMock = jasmine.createSpyObj('Router', ['navigateByUrl']);

    authMock.onAuthStateChange.and.returnValue(() => undefined);
    Object.defineProperty(authMock, 'isConfigured', { configurable: true, get: () => true });
    Object.defineProperty(apiMock, 'isConfigured', { configurable: true, get: () => apiConfigured });

    TestBed.configureTestingModule({
      providers: [
        MetraSessionService,
        { provide: SupabaseAuthService, useValue: authMock },
        { provide: ObservationApiService, useValue: apiMock },
        { provide: Router, useValue: routerMock }
      ]
    });

    service = TestBed.inject(MetraSessionService);
  });

  it('starts unauthenticated and denies every permission (Fail Closed)', () => {
    expect(service.user()).toBeNull();
    expect(service.activeStation().station).toBeNull();
    expect(service.isAuthenticated()).toBeFalse();
    expect(service.hasPermission('any')).toBeFalse();
  });

  it('uses the verified auth identity but grants no unverified role or permission', async () => {
    authMock.getCurrentUser.and.resolveTo({ id: 'auth-user-1', email: 'observer@example.test' });

    await service.initialize();

    expect(service.isAuthenticated()).toBeTrue();
    expect(service.user()?.userId).toBe('auth-user-1');
    expect(service.user()?.email).toBe('observer@example.test');
    expect(service.user()?.roles).toEqual([]);
    expect(service.user()?.permissions).toEqual([]);
    expect(service.hasPermission('observation.submit')).toBeFalse();
  });

  it('loads only non-demo stations and accepts only a station from that server list', async () => {
    apiConfigured = true;
    const operational = station('00000000-0000-4000-8000-000000000001');
    const demo = station('00000000-0000-4000-8000-000000000002', true);
    authMock.getCurrentUser.and.resolveTo({ id: 'auth-user-1', email: 'observer@example.test' });
    apiMock.getAllStations.and.resolveTo([operational, demo]);

    await service.initialize();

    expect(service.stations().map(item => item.id)).toEqual([operational.id]);
    service.setActiveStation(demo);
    expect(service.activeStation().station).toBeNull();
    service.setActiveStation(operational);
    expect(service.activeStation().station?.id).toBe(operational.id);
  });

  it('increments generation when the active station is cleared or changed', () => {
    const genBefore = service.getGeneration();
    service.setActiveStation(null);
    expect(service.getGeneration()).toBe(genBefore + 1);
  });

  it('does not repopulate stations when an in-flight refresh completes after logout', async () => {
    apiConfigured = true;
    authMock.getCurrentUser.and.resolveTo({ id: 'auth-user-1', email: 'observer@example.test' });
    apiMock.getAllStations.and.resolveTo([]);
    await service.initialize();

    let resolvePending!: (value: StationDirectoryItem[]) => void;
    const pendingResponse = new Promise<StationDirectoryItem[]>(resolve => { resolvePending = resolve; });
    apiMock.getAllStations.and.returnValue(pendingResponse);
    const refresh = service.refreshStations();

    service.clearSession();
    resolvePending([station('00000000-0000-4000-8000-000000000001')]);
    await refresh;

    expect(service.user()).toBeNull();
    expect(service.stations()).toEqual([]);
    expect(service.activeStation().station).toBeNull();
  });

  it('ignores an older station-directory response when a newer refresh completes first', async () => {
    apiConfigured = true;
    authMock.getCurrentUser.and.resolveTo({ id: 'auth-user-1', email: 'observer@example.test' });
    apiMock.getAllStations.and.resolveTo([]);
    await service.initialize();

    const olderStation = station('00000000-0000-4000-8000-000000000001');
    const newerStation = station('00000000-0000-4000-8000-000000000002');
    let resolveOlder!: (value: StationDirectoryItem[]) => void;
    let resolveNewer!: (value: StationDirectoryItem[]) => void;
    const olderResponse = new Promise<StationDirectoryItem[]>(resolve => { resolveOlder = resolve; });
    const newerResponse = new Promise<StationDirectoryItem[]>(resolve => { resolveNewer = resolve; });
    apiMock.getAllStations.and.returnValues(olderResponse, newerResponse);

    const olderRefresh = service.refreshStations();
    const newerRefresh = service.refreshStations();
    resolveNewer([newerStation]);
    await newerRefresh;
    resolveOlder([olderStation]);
    await olderRefresh;

    expect(service.stations().map(item => item.id)).toEqual([newerStation.id]);
  });

  it('revokes the active station when the API directory becomes unavailable', async () => {
    apiConfigured = true;
    const assigned = station('00000000-0000-4000-8000-000000000001');
    authMock.getCurrentUser.and.resolveTo({ id: 'auth-user-1', email: 'observer@example.test' });
    apiMock.getAllStations.and.resolveTo([assigned]);

    await service.initialize();
    service.setActiveStation(assigned);
    const generationBeforeRefresh = service.getGeneration();

    apiConfigured = false;
    await service.refreshStations();

    expect(service.stations()).toEqual([]);
    expect(service.activeStation().station).toBeNull();
    expect(service.getGeneration()).toBeGreaterThan(generationBeforeRefresh);
  });

  it('invalidates all account-scoped state when the session is cleared', async () => {
    authMock.getCurrentUser.and.resolveTo({ id: 'auth-user-1', email: 'observer@example.test' });
    await service.initialize();
    service.clearSession();

    expect(service.user()).toBeNull();
    expect(service.activeStation().station).toBeNull();
    expect(service.stations()).toEqual([]);
    expect(service.isAuthenticated()).toBeFalse();
  });

  it('preserves the initialization error while failing closed', async () => {
    authMock.getCurrentUser.and.rejectWith(new Error('identity unavailable'));

    await service.initialize();

    expect(service.user()).toBeNull();
    expect(service.error()).toBe('identity unavailable');
    expect(service.isAuthenticated()).toBeFalse();
  });

  it('clears the previous account immediately when the auth identity changes', async () => {
    apiConfigured = true;
    const firstStation = station('00000000-0000-4000-8000-000000000001');
    authMock.getCurrentUser.and.resolveTo({ id: 'auth-user-1', email: 'first@example.test' });
    apiMock.getAllStations.and.resolveTo([firstStation]);

    let listener: Parameters<SupabaseAuthService['onAuthStateChange']>[0] | undefined;
    authMock.onAuthStateChange.and.callFake(callback => {
      listener = callback;
      return () => undefined;
    });

    await service.initialize();
    service.setActiveStation(firstStation);
    service.watchAuthStateChanges();

    authMock.getCurrentUser.and.resolveTo({ id: 'auth-user-2', email: 'second@example.test' });
    listener?.('SIGNED_IN', { user: { id: 'auth-user-2' } } as Session);

    expect(service.user()).toBeNull();
    expect(service.activeStation().station).toBeNull();
    expect(service.stations()).toEqual([]);

    await Promise.resolve();
    await Promise.resolve();
    expect(service.user()?.userId).toBe('auth-user-2');
  });

  it('restores a session after a cross-tab sign-in while this tab is logged out', async () => {
    authMock.getCurrentUser.and.resolveTo({ id: 'auth-user-2', email: 'second@example.test' });

    let listener: Parameters<SupabaseAuthService['onAuthStateChange']>[0] | undefined;
    authMock.onAuthStateChange.and.callFake(callback => {
      listener = callback;
      return () => undefined;
    });

    service.watchAuthStateChanges();
    listener?.('SIGNED_IN', { user: { id: 'auth-user-2' } } as Session);

    await Promise.resolve();
    await Promise.resolve();

    expect(service.user()?.userId).toBe('auth-user-2');
    expect(service.user()?.email).toBe('second@example.test');
    expect(service.isAuthenticated()).toBeTrue();
  });


  it('clears a station immediately when the refreshed server directory no longer grants it', async () => {
    apiConfigured = true;
    const assigned = station('00000000-0000-4000-8000-000000000001');
    authMock.getCurrentUser.and.resolveTo({ id: 'auth-user-1', email: 'observer@example.test' });
    apiMock.getAllStations.and.resolveTo([assigned]);

    await service.initialize();
    service.setActiveStation(assigned);
    const generationBeforeRefresh = service.getGeneration();

    apiMock.getAllStations.and.resolveTo([]);
    await service.refreshStations();

    expect(service.activeStation().station).toBeNull();
    expect(service.stations()).toEqual([]);
    expect(service.getGeneration()).toBeGreaterThan(generationBeforeRefresh);
  });

  it('revokes the active station and invalidates pending work when a refresh fails', async () => {
    apiConfigured = true;
    const assigned = station('00000000-0000-4000-8000-000000000001');
    authMock.getCurrentUser.and.resolveTo({ id: 'auth-user-1', email: 'observer@example.test' });
    apiMock.getAllStations.and.resolveTo([assigned]);

    await service.initialize();
    service.setActiveStation(assigned);
    const generationBeforeRefresh = service.getGeneration();

    apiMock.getAllStations.and.rejectWith(new Error('station directory unavailable'));
    await service.refreshStations();

    expect(service.stations()).toEqual([]);
    expect(service.activeStation().station).toBeNull();
    expect(service.getGeneration()).toBeGreaterThan(generationBeforeRefresh);
    expect(service.error()).toBe('station directory unavailable');
  });

  it('registers the auth state listener only once', () => {
    service.watchAuthStateChanges();
    service.watchAuthStateChanges();

    expect(authMock.onAuthStateChange).toHaveBeenCalledTimes(1);
  });
});

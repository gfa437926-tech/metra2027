import { TestBed } from '@angular/core/testing';
import { MetraSessionService } from './metra-session.service';
import { SupabaseAuthService } from '../supabase/supabase-auth.service';
import { ObservationApiService, StationDirectoryItem } from '../api/observation-api.service';
import { Router } from '@angular/router';

describe('MetraSessionService', () => {
  let service: MetraSessionService;
  let authMock: jasmine.SpyObj<SupabaseAuthService>;
  let apiMock: jasmine.SpyObj<ObservationApiService>;
  let routerMock: jasmine.SpyObj<Router>;

  beforeEach(() => {
    authMock = jasmine.createSpyObj('SupabaseAuthService', ['getCurrentUserEmail', 'signOut', 'isConfigured']);
    apiMock = jasmine.createSpyObj('ObservationApiService', ['isConfigured', 'getAllStations']);
    routerMock = jasmine.createSpyObj('Router', ['navigateByUrl']);

    Object.defineProperty(authMock, 'isConfigured', { get: () => true });
    Object.defineProperty(apiMock, 'isConfigured', { get: () => true });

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

  it('should start with no user and no active station (Fail Closed)', () => {
    expect(service.user()).toBeNull();
    expect(service.activeStation().station).toBeNull();
    expect(service.isAuthenticated()).toBeFalse();
    expect(service.hasPermission('any')).toBeFalse();
  });

  it('should increment generation when setting active station (data isolation)', () => {
    const genBefore = service.getGeneration();
    service.setActiveStation(null);
    expect(service.getGeneration()).toBe(genBefore + 1);
  });

  it('should clear all state on clearSession', () => {
    service.setActiveStation({
      id: '00000000-0000-4000-8000-000000000001',
      local_station_code: 'TST',
      wmo_station_id: null,
      name_ar: 'محطة تجريبية',
      name_en: 'Test',
      station_type: 'classic',
      operational_status: 'active',
      approval_status: 'approved',
      is_demo: false,
      elevation_m: null,
      station_coordinates: []
    });
    service.clearSession();
    expect(service.user()).toBeNull();
    expect(service.activeStation().station).toBeNull();
    expect(service.stations().length).toBe(0);
  });

  it('keeps the newest account when an older bootstrap resolves last', async () => {
    let resolveOld!: (email: string | null) => void;
    let resolveNew!: (email: string | null) => void;
    authMock.getCurrentUserEmail.and.returnValues(
      new Promise<string | null>((resolve) => { resolveOld = resolve; }),
      new Promise<string | null>((resolve) => { resolveNew = resolve; })
    );
    apiMock.getAllStations.and.returnValue(Promise.resolve([]));

    const oldInitialization = service.initialize();
    const newInitialization = service.initialize();
    resolveNew('new-user@example.test');
    await newInitialization;
    resolveOld('old-user@example.test');
    await oldInitialization;

    expect(service.user()?.email).toBe('new-user@example.test');
    expect(service.isAuthenticated()).toBeTrue();
  });

  it('does not restore a stale session when bootstrap finishes after logout', async () => {
    let resolveEmail!: (email: string | null) => void;
    authMock.getCurrentUserEmail.and.returnValue(
      new Promise<string | null>((resolve) => { resolveEmail = resolve; })
    );

    const pendingInitialization = service.initialize();
    service.clearSession();
    resolveEmail('stale-user@example.test');
    await pendingInitialization;

    expect(service.user()).toBeNull();
    expect(service.isAuthenticated()).toBeFalse();
    expect(service.activeStation().station).toBeNull();
    expect(service.loading()).toBeFalse();
  });

  it('discards a station directory response after the active station changes', async () => {
    let resolveStations!: (stations: StationDirectoryItem[]) => void;
    apiMock.getAllStations.and.returnValue(
      new Promise<StationDirectoryItem[]>((resolve) => { resolveStations = resolve; })
    );

    const pendingRefresh = service.refreshStations();
    service.setActiveStation({
      id: '00000000-0000-4000-8000-000000000002',
      local_station_code: 'NEW',
      wmo_station_id: null,
      name_ar: 'محطة جديدة',
      name_en: 'New station',
      station_type: 'classic',
      operational_status: 'active',
      approval_status: 'approved',
      is_demo: false,
      elevation_m: null,
      station_coordinates: []
    });
    resolveStations([]);
    await pendingRefresh;

    expect(service.activeStationId()).toBe('00000000-0000-4000-8000-000000000002');
    expect(service.stations()).toEqual([]);
    expect(service.loading()).toBeFalse();
  });

  it('keeps the newest station refresh when overlapping requests resolve out of order', async () => {
    let resolveFirst!: (stations: StationDirectoryItem[]) => void;
    let resolveSecond!: (stations: StationDirectoryItem[]) => void;
    apiMock.getAllStations.and.returnValues(
      new Promise<StationDirectoryItem[]>((resolve) => { resolveFirst = resolve; }),
      new Promise<StationDirectoryItem[]>((resolve) => { resolveSecond = resolve; })
    );

    const firstRefresh = service.refreshStations();
    const secondRefresh = service.refreshStations();
    const newestStation: StationDirectoryItem = {
      id: '00000000-0000-4000-8000-000000000005',
      local_station_code: 'LATEST',
      wmo_station_id: null,
      name_ar: 'المحطة الأحدث',
      name_en: 'Latest station',
      station_type: 'classic',
      operational_status: 'active',
      approval_status: 'approved',
      is_demo: false,
      elevation_m: null,
      station_coordinates: []
    };
    const staleStation: StationDirectoryItem = {
      ...newestStation,
      id: '00000000-0000-4000-8000-000000000006',
      local_station_code: 'STALE',
      name_ar: 'محطة قديمة',
      name_en: 'Stale station'
    };

    resolveSecond([newestStation]);
    await secondRefresh;
    resolveFirst([staleStation]);
    await firstRefresh;

    expect(service.stations().map(station => station.id)).toEqual([newestStation.id]);
    expect(service.loading()).toBeFalse();
  });

  it('does not publish an old account station response after a newer account initializes', async () => {
    let resolveOldStations!: (stations: StationDirectoryItem[]) => void;
    let resolveNewStations!: (stations: StationDirectoryItem[]) => void;
    authMock.getCurrentUserEmail.and.returnValues(
      Promise.resolve('old-user@example.test'),
      Promise.resolve('new-user@example.test')
    );
    apiMock.getAllStations.and.returnValues(
      new Promise<StationDirectoryItem[]>((resolve) => { resolveOldStations = resolve; }),
      new Promise<StationDirectoryItem[]>((resolve) => { resolveNewStations = resolve; })
    );

    const oldInitialization = service.initialize();
    await Promise.resolve();
    await Promise.resolve();
    const newInitialization = service.initialize();
    await Promise.resolve();
    await Promise.resolve();

    const newStation: StationDirectoryItem = {
      id: '00000000-0000-4000-8000-000000000003',
      local_station_code: 'NEW',
      wmo_station_id: null,
      name_ar: 'محطة الحساب الجديد',
      name_en: 'New account station',
      station_type: 'classic',
      operational_status: 'active',
      approval_status: 'approved',
      is_demo: false,
      elevation_m: null,
      station_coordinates: []
    };
    resolveNewStations([newStation]);
    await newInitialization;

    const oldStation: StationDirectoryItem = {
      ...newStation,
      id: '00000000-0000-4000-8000-000000000004',
      local_station_code: 'OLD',
      name_ar: 'محطة الحساب السابق',
      name_en: 'Old account station'
    };
    resolveOldStations([oldStation]);
    await oldInitialization;

    expect(service.user()?.email).toBe('new-user@example.test');
    expect(service.stations().map(station => station.id)).toEqual([newStation.id]);
  });

  it('fails closed when the station directory request fails', async () => {
    apiMock.getAllStations.and.returnValue(Promise.reject(new Error('forbidden')));
    await service.refreshStations();

    expect(service.stations()).toEqual([]);
    expect(service.error()).toBe('forbidden');
  });

  it('clears identity but preserves the bootstrap failure for the user', async () => {
    authMock.getCurrentUserEmail.and.returnValue(Promise.reject(new Error('identity provider unavailable')));

    await service.initialize();

    expect(service.user()).toBeNull();
    expect(service.activeStation().station).toBeNull();
    expect(service.stations()).toEqual([]);
    expect(service.loading()).toBeFalse();
    expect(service.error()).toBe('identity provider unavailable');
  });

  it('should never grant permission that was not returned by the server', () => {
    expect(service.hasPermission('observations.submit')).toBeFalse();
    expect(service.hasAnyPermission('admin', 'review')).toBeFalse();
  });
});

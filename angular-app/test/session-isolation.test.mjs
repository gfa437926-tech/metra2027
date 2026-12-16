import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (path) => readFileSync(new URL(path, import.meta.url), 'utf8');
const api = read('../src/app/core/api/observation-api.service.ts');
const auth = read('../src/app/core/supabase/supabase-auth.service.ts');
const interceptor = read('../src/app/core/session/auth-expiry.interceptor.ts');
const workflow = read('../src/app/features/observations/observation-workflow.component.ts');
const registration = read('../src/app/features/users/registration-review.component.ts');
const phenomenaInput = read('../src/app/features/phenomena/phenomena-input.component.ts');
const hourly = read('../src/app/features/reports/hourly-reports.component.ts');
const daily = read('../src/app/features/reports/daily-reports.component.ts');
const agriculture = read('../src/app/features/agriculture/agriculture.component.ts');
const soil = read('../src/app/features/soil/soil-temperature.component.ts');
const climate = read('../src/app/features/reports/climate-reports.component.ts');
const rainfall = read('../src/app/features/reports/rainfall-reports.component.ts');
const session = read('../src/app/core/session/metra-session.service.ts');
const submissionIdentity = read('../src/app/core/session/observation-submission-identity.service.ts');
const draftStore = read('../src/app/core/session/scoped-observation-draft-store.service.ts');
const authorityApi = read('../src/app/core/api/authority-access-api.service.ts');
const registrationApi = read('../src/app/core/api/registration-submission-api.service.ts');
const stationAssignmentApi = read('../src/app/core/api/station-assignment-api.service.ts');
const stationDirectoryApi = read('../src/app/core/api/station-user-directory-api.service.ts');
const stationAuditApi = read('../src/app/core/api/station-audit-api.service.ts');
const registrationReviewApi = read('../src/app/core/api/registration-review-api.service.ts');
const registrationEntry = read('../src/app/features/auth/registration.component.ts');
const routes = read('../src/app/app.routes.ts');

test('every authenticated API request carries its captured account context', () => {
  const calls = api.match(/this\.http\.(?:get|post)(?:<[^>]+>)?\(/g) ?? [];
  const contexts = api.match(/context: requestAuth\.context/g) ?? [];
  assert.ok(calls.length > 0, 'expected authenticated API calls');
  assert.equal(contexts.length, calls.length, 'each HTTP call must carry the identity context');
  assert.match(api, /new HttpContext\(\)\.set\(METRA_EXPECTED_USER_ID, userId\)/);
  assert.match(api, /getAccessTokenForUser\(userId\)/);
});

test('the access token is verified for the exact captured Supabase user', () => {
  assert.match(auth, /getUser\(token\)/);
  assert.match(auth, /userData\.user\?\.id !== expectedUserId/);
});

test('a late 401 from an older account cannot expire the newer account session', () => {
  assert.match(interceptor, /request\.context\.get\(METRA_EXPECTED_USER_ID\)/);
  assert.match(interceptor, /session\.user\(\)\?\.userId === expectedUserId/);
  assert.match(interceptor, /session\.isGenerationCurrent\(requestGeneration\)/);
  assert.doesNotMatch(interceptor, /!expectedUserId \|\|/);
});

test('a delayed 401 from a previous login of the same account cannot expire the replacement session', () => {
  assert.match(interceptor, /const requestGeneration = session\.getGeneration\(\)/);
  assert.match(interceptor, /const authTokenGeneration = session\.getAuthTokenGeneration\(\)/);
  assert.match(interceptor, /session\.isGenerationCurrent\(requestGeneration\)/);
  assert.match(interceptor, /session\.isAuthTokenGenerationCurrent\(authTokenGeneration\)/);
  assert.match(interceptor, /expectedUserId && session\.isGenerationCurrent\(requestGeneration\) &&[\s\S]*?session\.isAuthTokenGenerationCurrent\(authTokenGeneration\) &&[\s\S]*?session\.user\(\)\?\.userId === expectedUserId/);
});


test('a token refresh invalidates late 401 responses without changing the account/station request generation', () => {
  assert.match(session, /private readonly _authTokenGeneration = signal\(0\)/);
  assert.match(session, /event === 'TOKEN_REFRESHED'[\s\S]*?this\._authTokenGeneration\.update\(generation => generation \+ 1\)/);
  assert.match(session, /getAuthTokenGeneration\(\): number/);
  assert.match(session, /isAuthTokenGenerationCurrent\(generation: number\): boolean/);
  assert.match(interceptor, /session\.isAuthTokenGenerationCurrent\(authTokenGeneration\)/);
});

test('logout invalidates token epochs and a refresh does not invalidate account/station requests', () => {
  assert.match(session, /event === 'TOKEN_REFRESHED'[\s\S]*?this\._authTokenGeneration\.update\(generation => generation \+ 1\)/);
  assert.match(session, /clearSession\(\): void \{[\s\S]*?this\._requestGeneration\.update\(generation => generation \+ 1\);[\s\S]*?this\._authTokenGeneration\.update\(generation => generation \+ 1\);/);
  assert.match(interceptor, /const authTokenGeneration = session\.getAuthTokenGeneration\(\);[\s\S]*?return next\(request\)/);
});

test('review queue reads and decisions are pinned to the captured account', () => {
  assert.match(api, /async getReviewQueueForUser\(stationId: string, expectedUserId: string/);
  assert.match(api, /async decideForUser\(stationId: string, observationId: string, decision: ObservationDecision, expectedUserId: string/);
  assert.match(workflow, /getReviewQueueForUser\(stationId, expectedUserId, 100\)/);
  assert.match(workflow, /decideForUser\(stationId, row\.id, decision, expectedUserId, note\)/);
});

test('hourly observation submission is pinned to the account captured before awaiting', () => {
  assert.match(hourly, /const accountId = this\.session\.user\(\)\?\.userId/);
  assert.match(hourly, /submitObservationForUser\(stationId,[\s\S]*?\}, accountId\)/);
  assert.match(hourly, /this\.session\.user\(\)\?\.userId !== accountId/);
});


test('daily observation submission is pinned to the account captured before awaiting', () => {
  assert.ok(daily.includes('const accountId = this.session.user()?.userId'));
  assert.ok(daily.includes('submitObservationForUser(stationId, {'));
  assert.ok(daily.includes('}, accountId);'));
  assert.ok(daily.includes('this.session.user()?.userId !== accountId'));
  assert.ok(daily.indexOf('const accountId =') < daily.indexOf('await this.api.submitObservationForUser'));
});

test('hourly and daily forms release pending UI state on context switch without letting stale finally blocks unlock a newer request', () => {
  for (const source of [hourly, daily]) {
    assert.ok(source.includes('lastGeneration = generation;'));
    assert.ok(source.includes('this.saving = false;'));
    assert.ok(source.includes('if (this.session.isGenerationCurrent(sessionGeneration)) this.saving = false;'));
  }
});

test('account-pinned queue and decision entry points reject malformed runtime inputs before issuing HTTP', () => {
  assert.ok(api.includes('!Number.isInteger(limit) || limit < 1 || limit > 100'));
  assert.equal((api.match(/decision !== 'approve' && decision !== 'return_for_correction'/g) ?? []).length, 1);
});

test('session and station switches invalidate older asynchronous work', () => {
  assert.match(session, /this\._requestGeneration\.update\(generation => generation \+ 1\)/);
  assert.match(session, /isGenerationCurrent\(generation: number\)/);
  assert.match(workflow, /this\.session\.isGenerationCurrent\(sessionGeneration\)/);
});


test('authority access data and pending actions are isolated by verified account identity', () => {
  const authority = read('../src/app/features/users/authority-access.component.ts');
  assert.match(authority, /const userId = this\.session\.user\(\)\?\.userId \?\? null/);
  for (const property of [
    'authorities', 'roles', 'permissions', 'queue', 'audit',
    'selectedAuthorityId', 'targetUserId', 'membershipReason',
    'permissionCode', 'grantReason'
  ]) {
    assert.match(authority, new RegExp('this\\.' + property + ' = (?:\\[\\]|\\x27\\x27)'));
  }
  assert.match(authority, /this\.session\.user\(\)\?\.userId !== userId/);
  assert.match(authority, /this\.session\.user\(\)\?\.userId === userId/);
});

test('registration review clears station-scoped records and invalidates late responses', () => {
  assert.match(session, /requestGeneration = this\._requestGeneration\.asReadonly\(\)/);
  assert.match(registration, /this\.session\.requestGeneration\(\)/);
  assert.match(registration, /this\.requests = \[\]/);
  assert.match(registration, /this\.stationUsers = \[\]/);
  assert.match(registration, /this\.assignableRoles = \[\]/);
  assert.match(registration, /this\.session\.isGenerationCurrent\(sessionGeneration\)/);
});

test('hourly and daily reports derive station scope only from the central session', () => {
  for (const source of [hourly, daily]) {
    assert.match(source, /this\.session\.activeStationId\(\)/);
    assert.match(source, /this\.session\.requestGeneration\(\)/);
    assert.match(source, /this\.session\.isGenerationCurrent\(sessionGeneration\)/);
    assert.doesNotMatch(source, /localStorage|URLSearchParams|queryParamMap/);
  }
});

test('dashboard identity is sourced only from the verified central session', () => {
  const dashboard = read('../src/app/features/dashboard/dashboard.component.ts');
  assert.match(dashboard, /this\.session\.user\(\)\?\.displayName/);
  assert.match(dashboard, /this\.session\.activeStationName\(\)/);
  assert.doesNotMatch(dashboard, /localStorage|currentUser|userRole\s*=\s*['\x22]/);
});


test('station selection accepts only a non-demo entry from the verified API directory', () => {
  assert.match(session, /stations\.filter\(station => !station\.is_demo\)/);
  assert.match(session, /this\._stations\(\)\.find\(item => item\.id === station\.id && !item\.is_demo\)/);
  assert.match(session, /if \(this\.stopAuthListener\) return/);
});

test('only a current-account 401 expires the session; 403 remains an authorization denial', () => {
  assert.match(interceptor, /error\.status === 401/);
  assert.match(interceptor, /session\.isGenerationCurrent\(requestGeneration\)/);
  assert.doesNotMatch(interceptor, /error\.status === 403/);
});


test('hourly and daily retries share in-memory identity across route changes', () => {
  assert.match(submissionIdentity, /providedIn: 'root'/);
  assert.match(submissionIdentity, /new Map<string, string>\(\)/);
  assert.match(submissionIdentity, /getOrCreate\(fingerprint: string\)/);
  assert.match(submissionIdentity, /crypto\.randomUUID\(\)/);
  assert.match(submissionIdentity, /retire\(fingerprint: string\)/);
  assert.doesNotMatch(submissionIdentity, /localStorage|sessionStorage/);
  for (const source of [hourly, daily]) {
    assert.match(source, /submissionIdentities\.getOrCreate\(fingerprint\)/);
    assert.match(source, /submissionIdentities\.retire\(fingerprint\)/);
    assert.match(source, /JSON\.stringify\(\{ accountId, stationId, observationType:/);
  }
});

test('daily server confirmation survives successful form reset', () => {
  const reset = daily.indexOf('this.resetState(form);', daily.indexOf('async submitToServer'));
  const formReset = daily.indexOf('form.reset();', reset);
  const confirmation = daily.indexOf("this.message = 'تم حفظ النشرة وإرسالها للمراجعة. رقم النشرة: ' + id;", formReset);
  assert.ok(reset >= 0 && formReset > reset && confirmation > formReset,
    'server confirmation must be assigned after resetState clears transient messages');
});

test('daily submission preview uses the report type captured before the request awaits', () => {
  assert.match(daily, /const submittedReportType = this\.reportType/);
  assert.match(daily, /const payload = \{[\s\S]*?\.\.\.values,[\s\S]*?reportType: submittedReportType/);
  assert.match(daily, /reportType: submittedReportType, station: stationName/);
  assert.doesNotMatch(daily, /reportType: this\.reportType, station: stationName/);
});

test('daily report uses the canonical active-station display name fallback', () => {
  assert.match(daily, /station\.name_ar \|\| station\.name_en \|\| station\.local_station_code \|\| station\.id/);
  assert.match(session, /station\.name_ar \|\| station\.name_en \|\| station\.local_station_code \|\| station\.id/);
});

test('hourly submission uses the canonical active-station name fallback', () => {
  assert.match(hourly, /station\.name_ar \|\| station\.name_en \|\| station\.local_station_code \|\| station\.id/);
  assert.match(hourly, /const payload = \{[\s\S]*?\.\.\.payloadValues,[\s\S]*?stationName,[\s\S]*?utcHour: hour/);
});

test('hourly server-confirmed preview retains the submitted station label', () => {
  assert.match(hourly, /station: stationName,/);
  assert.doesNotMatch(hourly, /station: station\.name_ar,/);
});

test('review queue responses and decisions cannot update a newly selected account or station', () => {
  assert.match(workflow, /const requestId = \+\+this\.loadRequestGeneration/);
  assert.match(workflow, /requestId !== this\.loadRequestGeneration \|\|[\s\S]*?activeStationId\(\) !== stationId/);
  assert.match(workflow, /this\.session\.user\(\)\?\.userId !== expectedUserId/);
  assert.match(workflow, /this\.session\.activeStationId\(\) !== stationId \|\|[\s\S]*?this\.session\.user\(\)\?\.userId !== expectedUserId/);
  assert.match(workflow, /this\.session\.activeStationId\(\) === stationId &&[\s\S]*?this\.session\.user\(\)\?\.userId === expectedUserId/);
  assert.match(workflow, /if \(this\.session\.isGenerationCurrent\(sessionGeneration\)\) this\.busyId = null/);
});

test('switching station clears pending review actions and stale list state', () => {
  assert.match(workflow, /if \(nextContextKey === this\.contextKey\) return/);
  assert.match(workflow, /this\.rows = \[\]/);
  assert.match(workflow, /this\.busyId = null/);
  assert.match(workflow, /this\.returnTarget = null/);
  assert.match(workflow, /this\.returnNote = ''/);
});

test('review queue is cleared and reloaded when the account changes but station id stays the same', () => {
  assert.match(workflow, /const nextUserId = this\.session\.user\(\)\?\.userId \?\? ''/);
  assert.match(workflow, /const nextContextKey = nextUserId \+ ':' \+ nextStationId/);
  assert.match(workflow, /this\.loadRequestGeneration \+= 1/);
  assert.match(workflow, /this\.rows = \[\]/);
  assert.match(workflow, /if \(nextUserId && nextStationId && this\.api\.isConfigured\) void this\.load\(\)/);
});

test('registration review queue reads are pinned to the captured account as well as station generation', () => {
  assert.match(registration, /const expectedUserId = this\.session\.user\(\)\?\.userId/);
  assert.match(registration, /if \(!stationId \|\| !expectedUserId \|\| !this\.api\.isConfigured\)/);
  assert.match(registration, /this\.session\.user\(\)\?\.userId === expectedUserId/);
});


test('registration decisions and assignment mutations are bound to the initiating account', () => {
  for (const method of ['decide', 'requestAssignment', 'revokeAssignment', 'decideAssignment']) {
    const start = registration.indexOf('async ' + method + '(');
    assert.ok(start >= 0, 'missing method ' + method);
    const next = registration.indexOf('\n  async ', start + 1);
    const body = registration.slice(start, next < 0 ? registration.length : next);
    assert.match(body, /const expectedUserId = this\.session\.user\(\)\?\.userId/);
    assert.match(body, /this\.session\.user\(\)\?\.userId !== expectedUserId|this\.session\.user\(\)\?\.userId === expectedUserId/);
  }
});


test('completed weather phenomena submit through the existing API with the server validation contract', () => {
  assert.match(phenomenaInput, /submitObservationForUser\(stationId/);
  assert.match(phenomenaInput, /observationType: 'phenomenon'/);
  assert.match(phenomenaInput, /phenomenonType: item\.phenomenon_type/);
  assert.match(phenomenaInput, /phenomenonDate: item\.phenomenon_date/);
  assert.match(phenomenaInput, /startTime: item\.start_time/);
  assert.match(phenomenaInput, /endTime: item\.end_time/);
  assert.match(phenomenaInput, /responsibilityAgreement: true/);
  assert.match(phenomenaInput, /submissionIdentities\.getOrCreate\(fingerprint\)/);
  assert.match(phenomenaInput, /submissionIdentities\.retire\(fingerprint\)/);
  assert.match(phenomenaInput, /item\.submissionState === 'submitting'/);
  assert.match(phenomenaInput, /item\.submissionState === 'unknown'/);
  assert.match(phenomenaInput, /const submissionGeneration = this\.session\.getGeneration\(\)/);
  assert.match(phenomenaInput, /this\.session\.isGenerationCurrent\(submissionGeneration\)/);
  assert.doesNotMatch(phenomenaInput, /capturedGeneration/);
  assert.match(phenomenaInput, /this\.session\.user\(\)\?\.userId !== accountId/);
  assert.match(phenomenaInput, /this\.session\.activeStationId\(\) !== stationId/);
  assert.match(phenomenaInput, /item\.end_time < item\.start_time/);
});

test('weather phenomenon timers and retry identities survive reload within their original account and station', () => {
  assert.match(phenomenaInput, /ScopedObservationDraftStore/);
  assert.match(phenomenaInput, /kind: 'phenomena'/);
  assert.match(phenomenaInput, /private persistScope\(/);
  assert.match(phenomenaInput, /private restoreCurrentScope\(/);
  assert.match(phenomenaInput, /private pauseAndPersistLoadedScope\(/);
  assert.match(phenomenaInput, /this\.session\.requestGeneration\(\)/);
  assert.match(phenomenaInput, /this\.persistLoadedScope\(\)/);
  assert.match(phenomenaInput, /idempotencyKey\?: string/);
  assert.match(phenomenaInput, /item\.idempotencyKey \?\? this\.submissionIdentities\.getOrCreate\(fingerprint\)/);
  assert.match(phenomenaInput, /item\.submissionState = 'unknown'/);
  assert.match(phenomenaInput, /إعادة محاولة آمنة/);
  assert.match(phenomenaInput, /if \(!this\.timer\) this\.timer = setInterval/);
});

test('phenomenon local records and reset actions are isolated by captured account and station', () => {
  assert.match(phenomenaInput, /get scopedPhenomena\(\)/);
  assert.match(phenomenaInput, /p\.capturedAccountId === accountId && p\.capturedStationId === stationId/);
  assert.match(phenomenaInput, /this\.phenomena = this\.phenomena\.filter\(item => !scoped\.includes\(item\)\)/);
  assert.match(phenomenaInput, /item\.submissionState === 'unknown'/);
  assert.match(phenomenaInput, /activePhenomenon && !activePhenomenonInContext/);
  assert.match(phenomenaInput, /\[disabled\]="!!activePhenomenon \|\| !phenomenonType\.trim\(\)"/);
});


test('scoped draft storage rejects incomplete scopes and encodes each identity segment in its key', () => {
  assert.match(draftStore, /scope\.accountId\.trim\(\)\.length > 0/);
  assert.match(draftStore, /scope\.stationId\.trim\(\)\.length > 0/);
  assert.match(draftStore, /\^\[a-z0-9_-\]\{1,32\}\$\/i\.test\(scope\.kind\)/);
  assert.match(draftStore, /encodeURIComponent\(scope\.accountId\)/);
  assert.match(draftStore, /encodeURIComponent\(scope\.stationId\)/);
  assert.match(draftStore, /encodeURIComponent\(scope\.kind\)/);
  assert.match(draftStore, /containsCredentialField\(data\)/);
});

test('daily report drafts survive page reload within the browser tab and remain scoped to account and station', () => {
  assert.match(draftStore, /window\.sessionStorage/);
  assert.match(draftStore, /accountId: scope\.accountId/);
  assert.match(draftStore, /stationId: scope\.stationId/);
  assert.match(draftStore, /value\.accountId !== scope\.accountId/);
  assert.match(draftStore, /value\.stationId !== scope\.stationId/);
  assert.match(draftStore, /maxBytes = 64 \* 1024/);
  assert.match(draftStore, /maxAgeMs = 7 \* 24 \* 60 \* 60 \* 1000/);
  assert.match(draftStore, /Date\.parse\(value\.savedAt\) > Date\.now\(\)/);
  assert.match(draftStore, /Date\.now\(\) - Date\.parse\(value\.savedAt\) > this\.maxAgeMs/);
  assert.match(draftStore, /Corrupt or unreadable entries must not be retried/);
  assert.match(draftStore, /storage\.removeItem\(this\.key\(scope\)\)/);
  assert.match(draftStore, /isPlatformBrowser\(this\.platformId\)/);
  assert.match(daily, /ngAfterViewInit\(\): void \{ queueMicrotask\(\(\) => this\.restoreDraft\(\)\); \}/);
  assert.match(daily, /queueMicrotask\(\(\) => this\.restoreDraft\(\)\)/);
  assert.match(daily, /this\.draftStore\.save<DailyDraftData>\(scope/);
  assert.match(daily, /this\.draftStore\.remove\(draftScope\)/);
});

test('saving a daily draft does not require final submission validation or pre-accept the responsibility agreement', () => {
  const start = daily.indexOf('  saveDraft(event: Event');
  const end = daily.indexOf('\n  discardDraft()', start);
  const body = daily.slice(start, end);
  assert.ok(start >= 0 && end > start);
  assert.doesNotMatch(body, /reportValidity\(\)|validateValues\(|submitToServer\(/);
  assert.match(body, /delete values\['responsibilityAgreement'\]/);
  assert.match(daily, /agreement\.checked = false/);
});

test('switching account or station restores only the matching daily draft and never reuses another context', () => {
  assert.match(daily, /private draftScope\(\)/);
  assert.match(daily, /const accountId = this\.session\.user\(\)\?\.userId/);
  assert.match(daily, /const stationId = this\.session\.activeStationId\(\)/);
  assert.match(daily, /this\.dailyForm\?\.nativeElement\.reset\(\);[\s\S]*?queueMicrotask/);
  assert.match(daily, /delete values\['stationId'\]/);
  assert.match(daily, /delete values\['station'\]/);
  assert.match(daily, /\[hidden\]="reportType !== '24h'"/);
  assert.match(daily, /\[required\]="reportType === '24h'"/);
  assert.doesNotMatch(daily, /\*ngIf="reportType === '24h'"/);
});


test('hourly drafts are saved and restored within the same account and station browser session', () => {
  assert.match(hourly, /ScopedObservationDraftStore/);
  assert.match(hourly, /kind: 'hourly'/);
  assert.match(hourly, /ngAfterViewInit\(\): void \{ queueMicrotask\(\(\) => this\.restoreDraft\(\)\); \}/);
  assert.match(hourly, /queueMicrotask\(\(\) => this\.restoreDraft\(\)\)/);
  assert.match(hourly, /this\.draftStore\.save<HourlyDraftData>\(scope/);
  assert.match(hourly, /this\.draftStore\.load<HourlyDraftData>\(scope\)/);
  assert.match(hourly, /this\.draftStore\.remove\(draftScope\)/);
  assert.match(hourly, /delete|key !== 'responsibilityAgreement'/);
  assert.match(hourly, /this\.previews = this\.previews\.filter\(item => item\.status !== 'draft'\)/);
});


test('agriculture drafts no longer use a shared unscoped localStorage key', () => {
  assert.match(agriculture, /ScopedObservationDraftStore/);
  assert.match(agriculture, /kind: 'agriculture'/);
  assert.match(agriculture, /this\.draftStore\.save\(scope/);
  assert.match(agriculture, /this\.draftStore\.load</);
  assert.match(agriculture, /this\.draftStore\.remove\(scope\)/);
  assert.doesNotMatch(agriculture, /localStorage/);
  assert.match(agriculture, /control\.name === 'responsibilityAgreement'/);
  assert.match(agriculture, /agreement\.checked = false/);
  assert.match(agriculture, /queueMicrotask\(\(\) => this\.restoreDraft\(\)\)/);
});


test('soil observation drafts are persisted only for the active account and station browser session', () => {
  assert.match(soil, /ScopedObservationDraftStore/);
  assert.match(soil, /kind: 'soil-temperature'/);
  assert.match(soil, /this\.draftStore\.save\(scope/);
  assert.match(soil, /this\.draftStore\.load</);
  assert.match(soil, /this\.draftStore\.remove\(scope\)/);
  assert.match(soil, /queueMicrotask\(\(\) => this\.restoreDraft\(\)\)/);
  assert.match(soil, /agreement\.checked = false/);
  assert.match(soil, /name !== 'responsibilityConfirmed'|key !== 'responsibilityConfirmed'/);
});


test('oversized scoped drafts are removed instead of being retried on every restore', () => {
  assert.match(draftStore, /if \(!raw\) return null;[\s\S]*?byteLength > this\.maxBytes\) \{[\s\S]*?storage\.removeItem\(key\)/);
});

test('a station removed from the refreshed server directory is revoked and invalidates pending work', () => {
  assert.match(session, /const allowedStations = stations\.filter\(station => !station\.is_demo\)/);
  assert.match(session, /const refreshedStation = allowedStations\.find\(station => station\.id === activeStation\.station\?\.id\)/);
  assert.match(session, /if \(!refreshedStation\) \{\s*this\.setActiveStation\(null\)/);
  assert.match(session, /this\.setActiveStation\(null\)/);
});

test('rejecting an oversized new draft also removes the older snapshot for that exact scope', () => {
  assert.match(draftStore, /byteLength > this\.maxBytes\) \{[\s\S]*?storage\.removeItem\(this\.key\(scope\)\)[\s\S]*?return false/);
});

test('a failed station-directory refresh revokes the active station and invalidates pending work', () => {
  const refreshFailure = session.slice(session.indexOf('async refreshStations()'), session.indexOf('  /** Only a station'));
  assert.match(refreshFailure, /this\._stations\.set\(\[\]\)/);
  assert.match(refreshFailure, /this\.setActiveStation\(null\)/);
  assert.match(refreshFailure, /requestGeneration === this\._requestGeneration\(\) && userId === this\._user\(\)\?\.userId/);
});

test('a failed draft storage write removes the prior snapshot for that exact scope', () => {
  const save = draftStore.slice(draftStore.indexOf('save<T>'), draftStore.indexOf('load<T>'));
  assert.match(save, /catch \{[\s\S]*?storage\.removeItem\(this\.key\(scope\)\)[\s\S]*?return false/);
});

test('station scope is revoked whenever the API directory is unavailable', () => {
  const refresh = session.slice(session.indexOf('async refreshStations()'), session.indexOf('  /** Only a station'));
  assert.match(refresh, /!this\.observationApi\.isConfigured \|\| !this\._user\(\)\?\.userId/);
  assert.match(refresh, /this\._stations\.set\(\[\]\);[\s\S]*?this\.setActiveStation\(null\)/);
  assert.match(session, /if \(this\.observationApi\.isConfigured\) \{[\s\S]*?await this\.refreshStations\(\);[\s\S]*?\} else \{[\s\S]*?this\._stations\.set\(\[\]\);[\s\S]*?this\.setActiveStation\(null\);/);
});

test('out-of-order station directory refreshes cannot overwrite the newest server response', () => {
  assert.match(session, /private stationDirectoryGeneration = 0/);
  assert.match(session, /const directoryGeneration = \+\+this\.stationDirectoryGeneration/);
  assert.match(session, /directoryGeneration !== this\.stationDirectoryGeneration/);
  assert.match(session, /directoryGeneration === this\.stationDirectoryGeneration/);
  assert.match(session, /this\.stationDirectoryGeneration \+= 1/);
});

test('observation drafts reject nested credential fields before browser storage', () => {
  assert.match(draftStore, /this\.containsCredentialField\(data\)/);
  for (const sourcePattern of [
    '/(?:access|refresh|id|bearer|session)token/',
    '/password/',
    '/authorization/',
    '/(?:api|client)key/',
    '/(?:client|app)secret/',
    '/(?:private|signing)key/',
    '/cookie/',
    '/credential/'
  ]) {
    assert.ok(draftStore.includes(sourcePattern), 'missing credential field pattern: ' + sourcePattern);
  }
  assert.match(draftStore, /key\.replace\(\/\[\^a-z0-9\]\/gi, ''\)\.toLowerCase\(\)/);
  assert.match(draftStore, /Object\.entries\(current\)/);
  assert.match(draftStore, /visited\.has\(current\)/);
  assert.match(draftStore, /visited\.add\(current\)/);
});

test('restoring a browser-edited draft rejects nested credential fields and deletes the stored entry', () => {
  const load = draftStore.slice(draftStore.indexOf('load<T>'), draftStore.indexOf('remove(scope'));
  assert.match(load, /this\.containsCredentialField\(value\.data\)/);
  assert.match(load, /this\.containsCredentialField\(value\.data\)\) \{[\s\S]*?storage\.removeItem\(key\)[\s\S]*?return null/);
});

test('rejecting a credential-bearing draft removes the prior snapshot for that scope', () => {
  const save = draftStore.slice(draftStore.indexOf('save<T>'), draftStore.indexOf('load<T>'));
  assert.match(save, /if \(this\.containsCredentialField\(data\)\) \{[\s\S]*?storage\.removeItem\(this\.key\(scope\)\)[\s\S]*?return false/);
});

test('authority API requests verify and pin the exact initiating account', () => {
  assert.match(authorityApi, /getAccessTokenForUser\(expectedUserId\)/);
  assert.match(authorityApi, /new HttpContext\(\)\.set\(METRA_EXPECTED_USER_ID, expectedUserId\)/);
  assert.doesNotMatch(authorityApi, /getAccessToken\(\)/);
  const methods = authorityApi.match(/async (?:getAuthorities|getMembershipRoles|getPermissionOptions|requestMembership|requestPermissionGrant|getQueue|decideMembership|decidePermissionGrant|revokeMembership|revokePermissionGrant|getAudit)\(expectedUserId: string/g) ?? [];
  assert.equal(methods.length, 11, 'every authority read and mutation must require captured user identity');
  assert.equal((authorityApi.match(/this\.authContext\(expectedUserId\)/g) ?? []).length, 11);
});

test('a stale authority action completion cannot erase feedback from a newer action', () => {
  const authority = read('../src/app/features/users/authority-access.component.ts');
  const start = authority.indexOf('private async run(');
  const end = authority.indexOf('\n  private message(', start);
  const body = authority.slice(start, end);
  assert.match(body, /if \(!isCurrent\(\)\) return;\s*await this\.loadCurrentView\(\)/);
  assert.doesNotMatch(body, /if \(!isCurrent\(\)\) \{[\s\S]*?this\.notice = ''[\s\S]*?this\.error = ''/);
});

test('authority scope changes clear role and permission selections before loading', () => {
  const authority = read('../src/app/features/users/authority-access.component.ts');
  const start = authority.indexOf('async loadAuthorityData(): Promise<void>');
  const end = authority.indexOf('\n  async setView(', start);
  const body = authority.slice(start, end);
  assert.match(body, /this\.roles = \[\];[\s\S]*?this\.permissions = \[\];[\s\S]*?this\.roleCode = '';[\s\S]*?this\.permissionCode = '';/);
});
test('clearing the selected authority invalidates pending authority reads and clears prior data', () => {
  const authority = read('../src/app/features/users/authority-access.component.ts');
  const start = authority.indexOf('async loadAuthorityData(): Promise<void>');
  const end = authority.indexOf('\n  async setView(', start);
  const body = authority.slice(start, end);
  assert.match(body, /const requestId = \+\+this\.dataGeneration/);
  assert.match(body, /this\.viewGeneration \+= 1/);
  assert.match(body, /this\.roles = \[\];[\s\S]*?this\.permissions = \[\];[\s\S]*?this\.queue = \[\];[\s\S]*?this\.audit = \[\]/);
  assert.match(body, /if \(!authorityId \|\| !userId\) \{\s*this\.loading = false;\s*return;/);
});

test('authority actions do not mutate a newly selected account or authority after awaiting', () => {
  const authority = read('../src/app/features/users/authority-access.component.ts');
  assert.match(authority, /private async run\(action: \(userId: string, authorityId: string, isCurrent: \(\) => boolean\)/);
  assert.match(authority, /await action\(userId, authorityId, isCurrent\)/);
  for (const method of ['submitMembership', 'submitGrant', 'decide', 'revoke']) {
    const start = authority.indexOf('async ' + method + '(');
    assert.ok(start >= 0, 'missing authority action ' + method);
    const next = authority.indexOf('\n  async ', start + 1);
    const body = authority.slice(start, next < 0 ? authority.length : next);
    assert.match(body, /await this\.api\.(?:requestMembership|requestPermissionGrant|decideMembership|decidePermissionGrant|revokeMembership|revokePermissionGrant)\(/);
    assert.match(body, /if \(!isCurrent\(\)\) return/);
  }
  assert.match(authority, /this\.actionGeneration \+= 1;\s*this\.busy = false;\s*this\.notice = ''/);
});

test('observation API exposes no account-unpinned submit, review-read or decision methods', () => {
  assert.match(api, /async submitObservationForUser\(stationId: string, submission: ObservationSubmission, expectedUserId: string/);
  assert.match(api, /async getReviewQueueForUser\(stationId: string, expectedUserId: string/);
  assert.match(api, /async decideForUser\(stationId: string, observationId: string, decision: ObservationDecision, expectedUserId: string/);
  assert.doesNotMatch(api, /async (?:submitObservation|getReviewQueue|decide)\(/);
  assert.equal((api.match(/this\.authContext\(expectedUserId\)/g) ?? []).length, 4,
    'every account-scoped observation operation must verify the initiating user');
});

test('observation draft save rejects arrays because restore accepts only object records', () => {
  assert.match(draftStore, /typeof data !== 'object' \|\| Array\.isArray\(data\)/);
  assert.match(draftStore, /!value\.data \|\| typeof value\.data !== 'object' \|\| Array\.isArray\(value\.data\)/);
});

test('station pagination rejects oversized, malformed, duplicate, and unsafe pages', () => {
  assert.match(api, /if \(page\.length > pageSize\)/);
  assert.match(api, /const seenStationIds = new Set<string>\(\)/);
  assert.match(api, /seenStationIds\.has\(station\.id\)/);
  assert.match(api, /!Number\.isSafeInteger\(nextOffset\) \|\| nextOffset <= offset/);
});
test('station directory pagination is pinned to the account captured by session refresh', () => {
  assert.match(api, /async getStations\(expectedUserId: string, limit = 250, offset = 0\)/);
  assert.match(api, /const requestAuth = await this\.authContext\(expectedUserId\)/);
  assert.match(api, /async getAllStations\(expectedUserId: string, pageSize = 500\)/);
  assert.match(api, /this\.getStations\(expectedUserId, pageSize, offset\)/);
  assert.match(api, /private async authContext\(expectedUserId: string\)/);
  assert.doesNotMatch(api, /authContext\(\)/);
  assert.match(session, /const userId = this\._user\(\)!\.userId;[\s\S]*?getAllStations\(userId\)/);
});

test('registration profile and submit requests stay pinned to the initiating account', () => {
  assert.match(registrationEntry, /const identity = await this\.auth\.getCurrentUser\(\)/);
  assert.match(registrationEntry, /getAllStations\(identity\.id\)/);
  assert.match(registrationEntry, /getRequestableRoles\(identity\.id\)/);
  assert.match(registrationEntry, /getMyStatus\(identity\.id\)/);
  assert.match(registrationEntry, /this\.api\.submit\([\s\S]*?\}, identity\.id\)/);
  assert.match(registrationEntry, /currentIdentity\?\.id !== identity\.id/);
  assert.match(registrationApi, /getAccessTokenForUser\(expectedUserId\)/);
  assert.match(registrationApi, /new HttpContext\(\)\.set\(METRA_EXPECTED_USER_ID, expectedUserId\)/);
  assert.equal((registrationApi.match(/context: requestAuth\.context/g) ?? []).length, 3);
});

test('station administration and registration review API operations are pinned to the captured account', () => {
  for (const source of [stationAssignmentApi, stationDirectoryApi, stationAuditApi, registrationReviewApi]) {
    assert.match(source, /getAccessTokenForUser\(expectedUserId\)/);
    assert.match(source, /new HttpContext\(\)\.set\(METRA_EXPECTED_USER_ID, expectedUserId\)/);
    assert.doesNotMatch(source, /getAccessToken\(\)/);
  }
  assert.match(registrationReviewApi, /getQueue\(stationId: string, stage: RegistrationReviewStage, expectedUserId: string/);
  assert.match(registrationReviewApi, /getAudit\(stationId: string, stage: RegistrationReviewStage, expectedUserId: string/);
  assert.match(registrationReviewApi, /expectedUserId: string\n  \): Promise<unknown>/);
  assert.match(registration, /getQueue\(stationId, this\.stage, expectedUserId\)/);
  assert.match(registration, /getAudit\(stationId, this\.stage, expectedUserId\)/);
  assert.match(registration, /getUsers\(stationId, expectedUserId\)/);
  assert.match(registration, /getAssignableRoles\(stationId, expectedUserId\)/);
  assert.match(registration, /this\.api\.decide\(stationId, item\.id, requestStage, decision, note, expectedUserId\)/);
  assert.match(registration, /this\.assignmentApi\.request\(stationId,[\s\S]*?\}, expectedUserId\)/);
  assert.match(registration, /this\.assignmentApi\.revoke\(stationId, user\.assignment_id, reason\.trim\(\), expectedUserId\)/);
  assert.match(registration, /this\.assignmentApi\.decide\(stationId, user\.assignment_id, decision, note, expectedUserId\)/);
});


test('submission retry fingerprints are bounded in memory and refreshed on reuse', () => {
  assert.match(submissionIdentity, /private readonly maxEntries = 256/);
  assert.match(submissionIdentity, /this\.identities\.delete\(fingerprint\);\s*this\.identities\.set\(fingerprint, existing\)/);
  assert.match(submissionIdentity, /this\.identities\.size > this\.maxEntries/);
  assert.match(submissionIdentity, /this\.identities\.keys\(\)\.next\(\)\.value/);
  assert.match(submissionIdentity, /this\.identities\.delete\(oldestFingerprint\)/);
});


test('dashboard landing route requires authentication like the other operational screens', () => {
  assert.match(routes, /path: '',\s*canActivate: \[requireAuthenticatedUser\]/);
  assert.match(routes, /path: 'login',[\s\S]*?loadComponent:/);
  assert.match(routes, /path: 'register',[\s\S]*?loadComponent:/);
});


test('every operational route is guarded and only login and registration remain public', () => {
  const routeEntries = [...routes.matchAll(/\{\s*path:\s*'([^']*)'([\s\S]*?)\n\s*\}/g)];
  assert.ok(routeEntries.length >= 14, 'expected the complete operational route table');
  for (const [, path, body] of routeEntries) {
    if (path === 'login' || path === 'register' || path === '**') continue;
    assert.match(body, /canActivate:\s*\[requireAuthenticatedUser\]/, 'route must be protected: ' + path);
  }
  assert.match(routes, /\{\s*path:\s*'\*\*',\s*redirectTo:\s*''\s*\}/);
});


test('the rainfall dashboard card navigates to its implemented protected report screen', () => {
  const dashboard = read('../src/app/features/dashboard/dashboard.component.ts');
  assert.match(dashboard, /title: 'النشرات المطرية'[\s\S]*?path: '\/reports\/rainfall'/);
  assert.match(routes, /path: 'reports\/rainfall',\s*canActivate: \[requireAuthenticatedUser\]/);
});

test('every dashboard card destination resolves to a declared Angular route', () => {
  const dashboard = read('../src/app/features/dashboard/dashboard.component.ts');
  const routePaths = new Set(
    [...routes.matchAll(/path:\s*'([^']*)'/g)].map(([, routePath]) => routePath)
  );
  const cardPaths = [...dashboard.matchAll(/path:\s*'([^']+)'/g)].map(([, cardPath]) => cardPath);
  assert.ok(cardPaths.length >= 6, 'expected linked dashboard cards');
  for (const cardPath of cardPaths) {
    const normalized = cardPath.replace(/^\//, '');
    assert.ok(routePaths.has(normalized), 'dashboard card points to an undeclared route: ' + cardPath);
  }
});

test('dashboard features without an implemented route are explicitly marked as pending instead of opening fake destinations', () => {
  const dashboard = read('../src/app/features/dashboard/dashboard.component.ts');
  assert.ok(dashboard.includes('@if (card.path)'));
  assert.ok(dashboard.includes('[routerLink]="card.path"'));
  assert.ok(dashboard.includes('(click)="showPending(card.title)"'));
  assert.ok(dashboard.includes('قيد النقل إلى النسخة الجديدة'));
});

const monthly = read('../src/app/features/reports/monthly-reports.component.ts');
const annual = read('../src/app/features/reports/annual-reports.component.ts');

test('editing any monthly report filter invalidates the previously applied criteria label', () => {
  for (const handler of ['onStationChange', 'onYearChange', 'onMonthChange', 'onDateChange']) {
    assert.ok(monthly.includes(handler + '(value:string)'), 'missing handler ' + handler);
    assert.ok(monthly.includes('(change)="' + handler + '($any($event.target).value)"'), 'missing template binding ' + handler);
  }
  assert.ok(monthly.includes("invalidateSearch(){this.periodLabel='لم يتم تنفيذ البحث';"));
});

test('monthly report filters reject station IDs, years, months, and dates outside trusted options', () => {
  for (const fragment of [
    "this.station=this.stations.some(item=>item.id===value)?value:''",
    "this.year=this.years.includes(value)?value:''",
    "this.month=this.months.some(item=>item.v===value)?value:''",
    "this.date=/^\\d{4}-\\d{2}-\\d{2}$/.test(value)",
    "if(this.station&&!this.stations.some(item=>item.id===this.station))",
    "if(this.year&&!this.years.includes(this.year))",
    "if(this.month&&!this.months.some(item=>item.v===this.month))",
    "معايير غير صالحة"
  ]) assert.ok(monthly.includes(fragment), 'missing validation: ' + fragment);
});

test('monthly report refuses contradictory day, month, and year filters', () => {
  assert.match(monthly, /if\s*\(\s*this\.date\s*\)[\s\S]*?const\s+\[dateYear,dateMonth\]\s*=\s*this\.date\.split\('-'\)/);
  assert.match(monthly, /this\.year&&this\.year!==dateYear/);
  assert.match(monthly, /this\.month&&this\.month!==dateMonth/);
  assert.match(monthly, /تاريخ اليوم المحدد لا يطابق السنة المختارة/);
  assert.match(monthly, /تاريخ اليوم المحدد لا يطابق الشهر المختار/);
  assert.equal((monthly.match(/this\.periodLabel='معايير غير متطابقة'/g) ?? []).length, 2,
    'a rejected filter must not leave the previous period label visible');
  assert.match(monthly, /لا توجد نتائج قابلة للعرض: لم يتم توصيل مصدر البيانات بعد/);
});

test('leaving annual comparison mode clears the hidden comparison year and rejects unknown report types', () => {
  assert.match(annual, /onTypeChange\(\$any\(\$event\.target\)\.value\)/);
  assert.match(annual, /onTypeChange\(value:string\)/);
  assert.match(annual, /allowed=\['summary','comparison','extremes','completeness'\]/);
  assert.match(annual, /if\(this\.type!=='comparison'\)this\.compareYear=''/);
});

test('annual comparison requires two distinct explicitly selected years and never fabricates results', () => {
  assert.match(annual, /if\(this\.type==='comparison'\)/);
  assert.match(annual, /!this\.compareYear\|\|!this\.years\.includes\(this\.compareYear\)\|\|this\.compareYear===this\.year/);
  assert.match(annual, /لا يمكن حساب النتائج قبل توصيل مصدر البيانات/);
  assert.match(annual, /get stations\(\)\{return this\.session\.stations\(\);\}/);
});

test('annual report filter changes invalidate stale criteria and station summaries use directory names', () => {
  assert.match(annual, /onStationChange\(\$any\(\$event\.target\)\.value\)/);
  assert.match(annual, /onYearChange\(\$any\(\$event\.target\)\.value\)/);
  assert.match(annual, /onCompareYearChange\(\$any\(\$event\.target\)\.value\)/);
  assert.match(annual, /onStationChange\(value:string\)\{this\.station=this\.stations\.some\(item=>item\.id===value\)\?value:'';this\.invalidateReport\(\);\}/);
  assert.match(annual, /onYearChange\(value:string\)\{this\.year=this\.years\.includes\(value\)\?value:'';this\.invalidateReport\(\);\}/);
  assert.match(annual, /onCompareYearChange\(value:string\)\{this\.compareYear=this\.years\.includes\(value\)\?value:'';this\.invalidateReport\(\);\}/);
  assert.match(annual, /this\.message='تم تعديل معايير التقرير؛ أعد إعداد التقرير لتحديث الحالة\.'/);
  assert.match(annual, /\{\{selectedStationLabel\}\}/);
  assert.match(annual, /get selectedStationLabel\(\)\{return this\.stations\.find\(item=>item\.id===this\.station\)\?\.name_ar/);
});

test('monthly and annual report filters reset when the authenticated account or station scope changes', () => {
  for (const source of [monthly, annual]) {
    assert.match(source, /private lastSessionGeneration=this\.session\.getGeneration\(\)/);
    assert.match(source, /constructor\(\)\{effect\(\(\)=>\{const generation=this\.session\.requestGeneration\(\);if\(generation===this\.lastSessionGeneration\)return;this\.lastSessionGeneration=generation;this\.reset\(\);\}\);\}/);
  }
});

test('monthly and annual station filters use only the authenticated server directory', () => {
  for (const source of [monthly, annual]) {
    assert.match(source, /inject\(MetraSessionService\)/);
    assert.match(source, /get stations\(\)\{return this\.session\.stations\(\);\}/);
    assert.match(source, /@for\(s of stations;track s\.id\)/);
    assert.match(source, /\[value\]=\"s\.id\"/);
    assert.match(source, /s\.name_ar \|\| s\.name_en \|\| s\.local_station_code \|\| s\.id/);
  }
  assert.match(session, /readonly stations = this\._stations\.asReadonly\(\)/);
  assert.match(session, /const allowedStations = stations\.filter\(station => !station\.is_demo\)/);
});

test('annual report generation revalidates station, year, report type, and comparison year at the action boundary', () => {
  assert.match(annual, /if\(this\.station&&!this\.stations\.some\(item=>item\.id===this\.station\)\)/);
  assert.match(annual, /if\(this\.year&&!this\.years\.includes\(this\.year\)\)/);
  assert.match(annual, /const allowedTypes=\['summary','comparison','extremes','completeness'\]/);
  assert.match(annual, /if\(!allowedTypes\.includes\(this\.type\)\)/);
  assert.match(annual, /!this\.years\.includes\(this\.compareYear\)/);
  assert.match(annual, /تم تجاهل سنة المقارنة لأنها لا تنطبق على نوع التقرير المحدد/);
  assert.match(annual, /لا يمكن حساب النتائج قبل توصيل مصدر البيانات/);
});

test('climate preview cannot represent a local simulation as a server submission', () => {
  assert.match(climate, /status:'draft'\|'simulated'/);
  assert.match(climate, /تمت محاكاة الإرسال محلياً/);
  assert.match(climate, /محاكاة الإرسال — محلي فقط/);
  assert.match(climate, /لم تُرسل أي بيانات إلى الخادم/);
  assert.doesNotMatch(climate, /status:'draft'\|'submitted'/);
  assert.doesNotMatch(climate, /بانتظار المراجعة/);
});

test('rainfall preview validates the submitted time and date controls rather than stale component state', () => {
  assert.match(rainfall, /const timeValue = time\?\.value \?\? ''/);
  assert.match(rainfall, /const timeMatch = \/\^\(\?:\[01\]\\\\d\|2\[0-3\]\):\[0-5\]\\\\d\$\//);
  assert.match(rainfall, /totalMinutes >= 510 && totalMinutes <= 570/);
  assert.match(rainfall, /const dateValid = \/\^\\\\d\{4\}-\\\\d\{2\}-\\\\d\{2\}\$\//);
  assert.match(rainfall, /T00:00:00\.000Z/);
  assert.match(rainfall, /this\.utcTime = `\$\{String\(\(hours \+ 21\) % 24\)/);
  assert.match(rainfall, /\$\{timeValue\}/);
  assert.match(rainfall, /إرسال النشرة — غير متاح في المعاينة/);
  assert.doesNotMatch(rainfall, /this\.localTime\.split\(': '\)/);
});


test('a late review-decision error cannot update feedback after the initiating account changes', () => {
  const start = workflow.indexOf('async decide(');
  const end = workflow.indexOf('\n  async confirmReturn(', start);
  const body = workflow.slice(start, end);
  assert.match(body, /catch \(error: unknown\) \{[\s\S]*?this\.session\.isGenerationCurrent\(sessionGeneration\)[\s\S]*?this\.session\.activeStationId\(\) === stationId[\s\S]*?this\.session\.user\(\)\?\.userId === expectedUserId[\s\S]*?this\.error = this\.errorMessage\(error\)/);
});


test('daily and hourly submissions flatten validator fields and send a JSON boolean acknowledgement', () => {
  assert.match(daily, /const payload = \{[\s\S]*?\.\.\.values,[\s\S]*?responsibilityAgreement: values\['responsibilityAgreement'\] === 'on'/);
  assert.match(hourly, /const payload = \{[\s\S]*?\.\.\.payloadValues,[\s\S]*?responsibilityAgreement: payloadValues\['responsibilityAgreement'\] === 'on'/);
  assert.doesNotMatch(daily, /const payload = \{[^;]*\bvalues\s*\}/);
  assert.doesNotMatch(hourly, /const payload = \{[^;]*\bvalues:\s*payloadValues/);
});


test('hourly conditional required fields are derived from the submitted UTC hour snapshot', () => {
  const start = hourly.indexOf('async submit(');
  const end = hourly.indexOf('\n  private label(', start);
  const body = hourly.slice(start, end);
  assert.match(body, /const submittedHour = values\['utcTime'\] \?\? ''/);
  assert.match(body, /\['00','03','06','09','12','15','18','21'\]\.includes\(submittedHour\)/);
  assert.match(body, /\['00','06','12','18'\]\.includes\(submittedHour\)/);
  assert.doesNotMatch(body, /this\.isSynoptic|this\.isPrecipitationHour/);
});


test('daily and hourly successful submit responses cannot clear a draft or mutate UI after account or station scope changes', () => {
  for (const [source, method] of [[daily, 'async submitToServer('], [hourly, 'async submit(']]) {
    const start = source.indexOf(method);
    const end = source.indexOf('\n  private ', start);
    const body = source.slice(start, end < 0 ? source.length : end);
    const response = body.indexOf('await this.api.submitObservationForUser');
    const scopeGuard = body.indexOf('!this.session.isGenerationCurrent(sessionGeneration)');
    const draftRemoval = body.indexOf('this.draftStore.remove(draftScope)');
    const previewMutation = body.indexOf('this.previews.');
    const formReset = body.indexOf('form.reset()');
    assert.ok(response >= 0 && scopeGuard > response, 'scope must be checked after the server response');
    assert.ok(draftRemoval > scopeGuard, 'draft removal must happen only after the scope guard');
    assert.ok(previewMutation > scopeGuard, 'submitted preview must be added only after the scope guard');
    assert.ok(formReset > scopeGuard, 'form must be reset only after the scope guard');
    assert.match(body, /this\.session\.activeStationId\(\) !== stationId/);
    assert.match(body, /this\.session\.user\(\)\?\.userId !== accountId/);
  }
});

test('late daily and hourly submission failures cannot overwrite the next account or station feedback', () => {
  for (const source of [daily, hourly]) {
    const start = source.indexOf('async submit');
    const end = source.indexOf('\n  private ', start);
    const body = source.slice(start, end < 0 ? source.length : end);
    assert.match(body, /catch \(error\)[\s\S]*?this\.session\.isGenerationCurrent\(sessionGeneration\)/);
    assert.match(body, /this\.session\.activeStationId\(\) === stationId/);
    assert.match(body, /this\.session\.user\(\)\?\.userId === accountId/);
    assert.match(body, /finally \{[\s\S]*?if \(this\.session\.isGenerationCurrent\(sessionGeneration\)\) this\.saving = false;/);
  }
});

test('daily and hourly retry identities include the captured account, station, observation time and immutable payload snapshot', () => {
  assert.match(daily, /JSON\.stringify\(\{ accountId, stationId, observationType: 'daily', observedAt, payload \}\)/);
  assert.match(hourly, /JSON\.stringify\(\{ accountId, stationId, observationType: 'hourly', observedAt, payload \}\)/);
  assert.match(daily, /const idempotencyKey = this\.submissionIdentities\.getOrCreate\(fingerprint\)/);
  assert.match(hourly, /const idempotencyKey = this\.submissionIdentities\.getOrCreate\(fingerprint\)/);
});

test('daily 06 UTC and 18 UTC variants fail closed until the server validator supports their reduced field set', () => {
  const start = daily.indexOf('async submitToServer(');
  const end = daily.indexOf('\n  submit(event:', start);
  const body = daily.slice(start, end);
  assert.match(body, /if \(this\.reportType !== '24h'\)/);
  assert.match(body, /عقد \.NET الحالي يشترط حقول نشرة 24 ساعة/);
  assert.ok(body.indexOf("this.reportType !== '24h'") < body.indexOf('await this.api.submitObservationForUser'));
});

test('scoped drafts reject decorated credential field names, not only exact token keys', () => {
  assert.match(draftStore, /password\/\.test\(key\)/);
  assert.match(draftStore, /\(\?:access\|refresh\|id\|bearer\|session\)token/);
  assert.match(draftStore, /authorization\/\.test\(key\)/);
  assert.match(draftStore, /\(\?:api\|client\)key/);
  assert.match(draftStore, /\(\?:private\|signing\)key/);
  assert.match(draftStore, /credential\/\.test\(key\)/);
  assert.match(draftStore, /isCredentialField\(normalizedKey\)/);
});

test('scoped drafts reject non-plain objects, accessors, serialization hooks, cycles and prototype-sensitive keys', () => {
  assert.match(draftStore, /private isSafeDraftValue\(value: unknown\)/);
  assert.match(draftStore, /Object\.getPrototypeOf\(current\)/);
  assert.match(draftStore, /Reflect\.ownKeys\(current\)/);
  assert.match(draftStore, /descriptor\.enumerable/);
  assert.match(draftStore, /hasOwnProperty\.call\(descriptor, 'value'\)/);
  assert.match(draftStore, /key === 'toJSON'/);
  assert.match(draftStore, /key === '__proto__'/);
  assert.match(draftStore, /key === 'constructor'/);
  assert.match(draftStore, /active\.has\(current\)/);
  assert.match(draftStore, /!this\.isSafeDraftValue\(data\)/);
  assert.match(draftStore, /!this\.isSafeDraftValue\(value\.data\)/);
});

test('late registration decisions do not publish success or errors into a different review stage or view', () => {
  assert.match(registration, /const requestStage = this\.stage/);
  assert.match(registration, /this\.api\.decide\(stationId, item\.id, requestStage, decision, note, expectedUserId\)/);
  assert.match(registration, /const isSameView = \(\): boolean => isSameScope\(\) && this\.stage === requestStage && this\.viewMode === 'queue'/);
  assert.match(registration, /if \(isSameView\(\)\) \{/);
  assert.match(registration, /if \(isSameView\(\)\) this\.error = this\.errorMessage\(error\)/);
  assert.match(registration, /if \(!isSameScope\(\)\) return;[\s\S]*?await this\.loadQueue\(\)/);
});

test('monthly report date filters accept valid ISO calendar dates and reject invalid dates', () => {
  const patterns = [...monthly.matchAll(/\/(\^.*?\$)\/\.test/g)].map(([, pattern]) => new RegExp(pattern));
  assert.equal(patterns.length, 2, 'both date-entry and search validation must use the ISO date shape');
  for (const pattern of patterns) {
    assert.equal(pattern.test('2026-12-07'), true);
    assert.equal(pattern.test('07-12-2026'), false);
    assert.equal(pattern.test('2026/12/07'), false);
  }
  assert.match(monthly, /Number\.isFinite\(Date\.parse\(value\)\)[\s\S]*?toISOString\(\)\.slice\(0,10\)===value/);
  assert.match(monthly, /Number\.isFinite\(Date\.parse\(this\.date\)\)[\s\S]*?toISOString\(\)\.slice\(0,10\)!==this\.date/);
});

test('an older dashboard toast timer cannot clear a newer notification', () => {
  const dashboard = read('../src/app/features/dashboard/dashboard.component.ts');
  assert.match(dashboard, /private toastGeneration = 0/);
  assert.match(dashboard, /const generation = \+\+this\.toastGeneration/);
  assert.match(dashboard, /if \(generation === this\.toastGeneration\) this\.toastMessage = ''/);
});

test('station directory rejects missing demo flags and only admits explicit non-demo rows', () => {
  assert.match(api, /typeof station\.is_demo !== 'boolean'/);
  assert.match(session, /stations\.filter\(station => station\.is_demo === false\)/);
  assert.doesNotMatch(session, /stations\.filter\(station => !station\.is_demo\)/);
});

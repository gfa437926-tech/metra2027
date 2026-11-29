# Contract alignment — Flutter ↔ .NET (evidence from code)

**Branch:** `fix/flutter-quality-gates-2026-11-23`  
**Audit date:** 2026-11-29  

Legend: **Aligned** | **Drift (documented)** | **Blocked**

## Operation matrix

| Operation | Flutter | .NET | Permission | Status |
|-----------|---------|------|------------|--------|
| Load access context | `GET` via `getAccessContext()` | `GET /api/v1/me/access-context` | authenticated | **Aligned** (shape) |
| Account operational gate | `accountState == active` only | Always returns `accountState: "unknown"` | n/a | **Blocked** — no trusted account-state read path; fail-closed |
| Enter observation workspace | `create` OR `submit` OR `edit_own_draft` | n/a (UI gate) | station codes | **Aligned** (UI) |
| Submit daily/hourly/phenomenon | API `POST .../observations`; gate `canSubmitObservations` → `create` | `RequireStationPermission("observation.create")` | `observation.create` | **Aligned** to live HTTP |
| Domain Submit vs Create | Client documents separation | `ObservationAuthorizationPolicy`: Create ≠ Submit | `observation.submit` | **Drift** — domain requires Submit; HTTP does not yet |
| Validate daily/hourly/phenomenon | `validateObservation` | `POST /api/v1/observations/{daily\|hourly\|phenomena}/validate` | JWT (fallback policy) | **Aligned** (paths) |
| Review queue list | `getReviewQueue` | `GET .../stations/{id}/observations` | review OR approve OR return | **Aligned** |
| Approve | `decideObservation(approve)` | decision endpoint + `observation.approve` | approve | **Aligned** (codes) |
| Return for correction | `decideObservation(return_for_correction)` | `observation.return_for_correction` | return | **Aligned** (codes) |
| Authority access | Authority screen + codes | Authority endpoints | authority.access.* | **Partial** |

## accountState

- **Source today:** hardcoded `"unknown"` in `SupabaseAccessContextService.BuildAsync` with comment that no dedicated read path exists.
- **Flutter:** `hasKnownActiveAccount` requires exact `'active'`.
- **Decision:** keep fail-closed. Do **not** default to active. Do **not** invent RPC/table/endpoint.
- **Unblocks only when:** approved trusted field/RPC exists and is wired in AccessContext service.

## observation.create vs observation.submit

- HTTP submit route: **create only**.
- Domain policy unit tests: create alone does **not** authorize Submit permission enum.
- Mobile after this cycle: `canSubmitObservations` matches HTTP (`create`); `canEnterObservations` remains broader for drafts/workspace.

## Field names (access context JSON)

| JSON field | Flutter parser |
|------------|----------------|
| `userId` | required string |
| `accountState` / `account_state` | optional string |
| `stations[].stationId` + `permissions[]` | maps |
| `authorities[].authorityId` + `permissions[]` | maps |

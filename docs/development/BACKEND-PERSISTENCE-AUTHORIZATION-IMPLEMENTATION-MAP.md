# Backend persistence and authorization implementation map

**Reviewed branch:** `feature/local-postgresql-development`  
**Review type:** source-level architecture and security-boundary inspection. No database, schema, migration, or runtime configuration was changed.

## 1. Composition root and provider coupling

`backend/Metra.Api/Program.cs` directly registers concrete `Supabase*` implementations for the complete API surface:

- station authorization;
- observation submission, decision, and review queue;
- station directory and catalogue review;
- station assignment and authority access;
- station user directory and audit;
- registration submission and review;
- access context.

Each service uses a named `HttpClient` and Supabase URL/service-role configuration. JWT bearer validation separately uses an issuer/authority derived from `Authentication:Authority` or `Supabase:Url`. Consequently, changing a connection string cannot switch the application to PostgreSQL.

The existing interfaces are useful application seams, but most implementations and their contracts are still shaped around PostgREST/RPC response semantics. A PostgreSQL implementation must preserve the interface's authorization and transactional guarantees, not merely replace HTTP calls with SQL.

## 1.1 Concrete persistence adapter inventory

The feature endpoints expose interfaces, but their current production adapters remain Supabase/PostgREST implementations. The source-level inventory is:

| API capability | Application interface | Current adapter |
|---|---|---|
| Station authorization | `IStationAuthorizationService` | `SupabaseStationAuthorizationService` |
| Observation submission | `IObservationSubmissionService` | `SupabaseObservationSubmissionService` |
| Observation queue | `IObservationQueueService` | `SupabaseObservationQueueService` |
| Review decision | `IObservationDecisionService` | `SupabaseObservationDecisionService` |
| Station directory | `IStationDirectoryService` | `SupabaseStationDirectoryService` |
| Station catalogue review | `IStationCatalogueReviewService` | `SupabaseStationCatalogueReviewService` |
| Authority access | `IAuthorityAccessService` | `SupabaseAuthorityAccessService` |
| Registration review | `IRegistrationReviewService` | `SupabaseRegistrationReviewService` |
| Registration submission | `IRegistrationSubmissionService` | `SupabaseRegistrationSubmissionService` |
| Station assignments | `IStationAssignmentService` | `SupabaseStationAssignmentService` |
| Station audit | `IStationAuditService` | `SupabaseStationAuditService` |
| Station user directory | `IStationUserDirectoryService` | `SupabaseStationUserDirectoryService` |
| Access context | `IAccessContextService` | `SupabaseAccessContextService` |

The interfaces are not evidence of provider neutrality: adapter methods still exchange JSON projections, PostgREST filters, or RPC-shaped results in several areas. The PostgreSQL work must first define stable application/domain result types and transaction semantics where necessary, then implement adapters without changing externally visible API contracts.

This inventory is an implementation map, not a declaration that every interface has been fully decoupled or that a PostgreSQL adapter exists. Recheck it against `Program.cs` whenever registrations change.

## 2. Observation persistence path

The current observation flow is:

1. JWT bearer middleware validates the token and exposes `sub`.
2. The submission route parses `sub` as a GUID and validates the request shape.
3. `ObservationSubmissionDomainValidator` validates the actual payload on the server.
4. The endpoint permission filter calls `IStationAuthorizationService`.
5. `IObservationSubmissionService` calls the server-only atomic/idempotent `metra_submit_observation` RPC.
6. The response is accepted only when its JSON body contains a valid observation GUID, an allowed lifecycle status, and a boolean replay marker.

The review queue uses a server-side read service after station-level review permission checks. Review decisions separately check decision-specific permission and call the atomic `metra_decide_observation` RPC.

These are transaction and security contracts that a PostgreSQL implementation must preserve: atomic idempotency, conflict detection for reused keys with changed payloads, row-locked review transitions, permission checks, and append-only audit behavior.

## 3. Existing create and final-submit permission gates

The HTTP route applies the station permission filter `observation.create` for both draft saves and final submissions because both use the same endpoint and request model (`Submit` flag).

The database RPC adds a second, conditional authorization check: it always requires `observation.create`, and when `p_submit=true` it also requires `observation.submit`. Therefore, final submission is not authorized by `observation.create` alone at the persistence boundary. The route-level filter and RPC-level check are distinct layers and both must be preserved in a provider migration.

The source-level issue was an inaccurate endpoint comment, not evidence that the database omitted the submit permission. The comment has been corrected without changing permission codes, endpoint routes, or behavior.

A future API redesign could separate draft-save and final-submit routes, or make route-level permission checks mirror the RPC checks, but that would change the API/authorization surface and requires an explicit policy decision. The current two-layer enforcement must not be weakened during PostgreSQL migration.

## 4. Required PostgreSQL implementation seams

A safe provider migration should proceed in this order:

1. Freeze the existing API request/response contracts and current authorization semantics with contract tests.
2. Define provider-neutral interfaces for identity resolution, authorization, observation persistence, queue reads, review decisions, station catalogue, assignments, memberships, registrations, and audit.
3. Select one explicit provider at startup. Missing or conflicting provider configuration must fail startup/readiness; never fall back silently.
4. Implement PostgreSQL repositories using parameterized commands and explicit transactions.
5. Move authorization checks into the same transaction boundary as sensitive writes where revocation races matter; the client-supplied station/account context is never authority.
6. Implement a complete, reviewed PostgreSQL schema/bootstrap path only after the authoritative baseline and identity mapping are agreed.
7. Run parity tests against a disposable PostgreSQL instance, including account/station isolation, idempotency races, review races, permission revocation races, audit immutability, and rollback.
8. Only then switch staging, verify restore and rollback, and prepare NITC deployment.

## 5. Identity boundary

Current authentication validates Supabase Auth JWTs. A PostgreSQL database by itself does not replace the identity issuer, signing keys, token lifecycle, refresh/logout semantics, or subject-to-METRA-user mapping.

A PostgreSQL operational data provider can potentially coexist with the existing Supabase Auth issuer as an interim architecture, but that is a deliberate hybrid design with explicit identity mapping and availability/security requirements. Replacing Supabase Auth is a separate identity migration and must not be implied by adding a PostgreSQL connection string.

## 6. Safe work completed by this inspection

- Confirmed the exact composition-root registration points.
- Mapped the current observation submission, review queue, and decision paths.
- Verified that final submit requires both the route-level `observation.create` gate and the RPC-level conditional `observation.submit` gate; corrected a misleading source comment.
- Recorded the transaction guarantees that a PostgreSQL implementation must retain.
- Avoided introducing an unapproved schema, permission code, API endpoint, or identity model.

## 7. Verification not claimed

This source review is not proof of PostgreSQL runtime behavior. No PostgreSQL repository implementation, migration execution, database concurrency test, NITC deployment, or production credential validation is claimed here.

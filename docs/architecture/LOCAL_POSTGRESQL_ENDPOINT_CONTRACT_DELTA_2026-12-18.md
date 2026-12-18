# Endpoint and payload contract delta — 2026-12-18

Target branch: `feature/local-postgresql-integration-port-2026-12-18`
Canonical: `integration/flutter-local-postgresql-2026-12-16`
Legacy reference: `migration/remove-supabase-postgresql`

This review compares exact Git blob SHAs and source around the endpoint boundaries.
It is static source review only; no builds or tests were run in this step.

## Exact endpoint file parity

| File | Canonical blob | Legacy blob | Result |
|---|---|---|---|
| Stations/StationDirectoryEndpoints.cs | `6e892595e8093feb1dd8d4a7f3b9e1fea99dffdf` | same | Identical |
| Users/RegistrationSubmissionEndpoints.cs | `1a6733734ee8b56b35de925b618dcadc65af3665` | same | Identical |
| Users/AuthorityAccessEndpoints.cs | `cd66f9d1acd82d295a66a12781c89abf884771c2` | same | Identical |
| Users/StationAuditEndpoints.cs | `4e3fcffe9746d1b152188c9ea1bb133b0fd6d27d` | same | Identical |
| Users/StationAssignmentEndpoints.cs | `0b9f8745171b4770a17991fb8f8865ad24195868` | same | Identical |
| Users/StationUserDirectoryEndpoints.cs | `085a37970632ee9e23a26d88f10b61670e6c9ab4` | same | Identical |
| Observations/ObservationSubmissionEndpoints.cs | `d5e8986beabe1a5e8261e0ab5480db60c95dbb50` | `2bc629f1bbe1de7625dc3c741962b306d6b2b73d` | Different |

This confirms that several route/DTO boundaries are reusable as source contracts,
but it does not mean their registered services are PostgreSQL implementations.
The legacy branch still wires Supabase implementations for these identical
endpoint contracts.

## Confirmed submission validation regression in legacy

Canonical `ObservationSubmissionEndpoints.cs` validates the payload against
`ObservationFieldContract.ValidateSubmission(...)` before invoking the
submission service. The legacy version skips this write-path validation.

The canonical contract source is
`backend/Metra.Api/Features/Observations/ObservationFieldContract.cs`
(blob `56560545bcd1f272d2bfaee570dd6b95fd4a3f70`), which is absent from the
legacy Observations directory inventory.

The canonical field contract enforces, among other things:
- Payload must contain an object named `values`.
- Field values must be strings or null.
- Hourly values pass the hourly validator.
- Daily report type is restricted to `24h`, `06utc`, or `18utc`.
- Daily submissions require an explicit true `responsibilityAgreement`.
- Daily required fields vary by report type.

Risk: copying the legacy submission endpoint or relying only on its request
shape could permit payloads that bypass canonical server-side field validation.
The validation endpoint alone is not sufficient because clients can call the
write endpoint directly.

## Safe implementation decision

Do not copy the legacy submission endpoint. Any PostgreSQL adapter must keep
the canonical endpoint and field contract intact, then replace only the
service implementation behind `IObservationSubmissionService` after its
database contract and authorization checks are verified.

Do not add a superficial adapter that returns success without durable database
persistence, atomic idempotency, audit history and station-scope enforcement.

## Next source-review sequence

1. Compare canonical and legacy service implementations and SQL contracts for
   observation submission, decision, queue, station authorization and account
   context.
2. Identify which PostgreSQL SQL objects actually exist in the approved local
   baseline and which are merely referenced by code.
3. Build an explicit dependency map from each endpoint to its interface,
   concrete service, SQL object and permission.
4. Port only a complete vertical slice with tests; preserve all other canonical
   routes and fail-closed readiness.

## Non-actions

No runtime source files, SQL, database roles, grants, schema or data were changed.
No branch was merged, rebased or cherry-picked. No tests, APK or end-to-end pass
are claimed.

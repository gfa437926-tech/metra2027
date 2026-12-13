# Operational API gaps and CLIMATOL worker — verified baseline

Baseline inspected: commit a21cd5059a36bd73bd4b952fd44b6a2ecc07a61c.

## 1. Existing backend coverage

The current ASP.NET API maps authentication, observation validation/submission/review/queue, station directory/catalogue review, registration, station users/audit/assignment, and authority access. It has no feature modules or mapped endpoints for incident tickets, equipment faults, maintenance orders, telecom/FTN transfers, or repair lifecycle.

The current local PostgreSQL readiness contract verifies account, authority, station, registration, assignment, and observation tables/RPCs. It does not verify incident, maintenance, equipment, telecom, or CLIMATOL job storage.

## 2. Why these APIs are not fabricated

No approved domain contract was found in the current source baseline for:
- Incident/fault categories, severity, lifecycle states, ownership, assignment and closure authority.
- Equipment inventory identity, station/device relations, maintenance plans, work orders, parts, calibration, and repair evidence.
- FTN link identities, transfer directions, file/message identities, acknowledgements, retry/duplicate semantics, and escalation.
- Multi-station access scope for director/department workspaces.

Adding routes or tables without these contracts would create an invented persistence and authorization model. The UI therefore remains explicitly unavailable and fail-closed. No database migrations, RLS, RPCs, grants, seeded identities, or permissions were changed.

## 3. CLIMATOL engine

The baseline Flutter CLIMATOL screen only builds a local JSON draft and QC checklist. It has no API submission, no R worker, and no output/result lifecycle.

This branch adds services/climatol-worker: a CLI worker pinned to CRAN climatol 4.5.0, with strict manifest validation, native .dat/.est staging into a fresh output directory, execution through climatol::homogen(test="snht"), and SHA-256 output inventory. It never edits source files or publishes corrections.

It is a worker foundation, not a production integration. METRA export mapping, station metadata mapping, API job lifecycle, worker hosting, queue, cancellation/resource controls, review workflow, and scientific validation remain outstanding.

## 4. Required next implementation gates

1. Approve canonical domain fields and state transitions for incidents, equipment faults, maintenance/repair, and FTN transfers.
2. Approve role/permission matrix and station/authority scope for every read and state transition.
3. Approve data ownership and retention/audit requirements; then separately approve schema/RLS/RPC/migration changes.
4. Approve export mapping from METRA observations and station metadata to CLIMATOL .dat/.est, including daily/monthly rules, missing-value encoding, units, and reference-station selection.
5. Approve worker deployment model, job queue, cancellation, resource quotas, retention, and artifact access policy.
6. Qualify output against trusted meteorological test datasets and expert-reviewed reference results before enabling result adoption.

## 5. Current status

- Operational fault/maintenance/telecom API: not implemented — blocked on approved contracts and database authorization model.
- CLIMATOL CLI worker foundation: added in this branch — automated CI and scientific qualification pending.
- Flutter-to-worker integration: not implemented — blocked on approved job API and data export mapping.

# Recorder image intake security contract

**Status:** restored provider-neutral validation and lifecycle policies. The API still has no registered upload endpoint, durable image-storage adapter, malware scanner or digitization worker. This is not an operational upload service.

## Accepted image formats

- JPEG: `image/jpeg`, `.jpg` / `.jpeg`
- PNG: `image/png`, `.png`
- Classic TIFF: `image/tiff`, `.tif` / `.tiff` (little- and big-endian signatures)

## Enforced validation boundary

- Safe leaf filename only; path separators and traversal-like names are rejected.
- Non-empty content with a hard 20 MiB maximum.
- File type is detected from byte signatures, not trusted from browser-supplied MIME type.
- Declared MIME type and filename extension must agree with the detected format.
- A SHA-256 digest is mandatory and compared in constant time.
- Bounded stream reading stops after observing the first byte beyond the configured limit.
- Quarantine adapter metadata must match asset/upload-attempt identifiers, byte length, digest and media type.

## Image lifecycle and acceptance gate

The allowed lifecycle is:

`awaitingUpload -> uploadedQuarantined -> scanning -> accepted | rejected`

Expiry/cancellation are permitted before scanning. Terminal states cannot be reopened. An asset is not available as evidence while awaiting upload, quarantined or scanning.

Acceptance requires all of the following:
- A clean scanner verdict with a safe scanner name/version.
- Verified SHA-256 and content signature.
- Dimensions within approved policy.
- Actual file length within the byte limit.

Missing or indeterminate inspection evidence keeps the image quarantined. A clean verdict by itself is insufficient.

## Recorder metadata and digitization job

Capture metadata requires:
- Station and instrument UUIDs.
- One of Thermograph, Hygrograph, Barograph or Pluviograph.
- Capture interval with end later than start.
- Paper timezone and chart type.
- Optional chart-scale JSON object; the scientific scale schema remains a domain review item.

Authenticated actor identity, station/instrument relationship, authority scope and permission must be derived by the server, never accepted from client-provided actor claims.

Digitization job state transitions are `queued -> validating -> running -> succeeded | failed | cancelled`. Terminal attempts are immutable; retries must be represented as a new attempt. The restored outbox interface defines idempotency/fingerprint behavior but has no registered implementation.

## Explicitly not implemented

- No HTTP upload route registration or Flutter image-upload action.
- No local filesystem/private object-storage provider, database metadata persistence, malware scanner, image decode/re-encode pipeline or retention worker.
- No OCR, curve extraction, digitization engine, AI inference/training, or image-derived observation.
- No database schema/migration/RLS/RPC or role-permission mapping is created by this contract.
- No image-derived result can replace or modify a raw observation. Any future result must be derived/versioned and subject to human review.

Before enabling persistence, separately approve the record-image schema, storage and quarantine policy, scanner provider, retention, actor/station authorization, audit persistence, queue/worker isolation, permissions and end-to-end tests. A successful signature/hash validation is not proof that the image is safe to render; downstream processing must decode/re-encode in an isolated process and serve only through an authorized path.

## Verification

Focused .NET unit tests cover accepted signatures, MIME/extension mismatch, traversal names, empty/oversized payloads, missing/invalid/tampered hashes, forged signatures, bounded stream reads, quarantine metadata, lifecycle transitions, acceptance evidence, capture metadata, idempotency and job state transitions.

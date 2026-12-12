# Recorder Chart Images and AI — Foundation Only

**Status:** architecture preparation only; not implemented functionality.  
**Scope:** METRA Flutter client at `mobile/metra_mobile/`.  
**Current release rule:** this document does not authorize database, API, RPC, RLS, storage, or permission changes.

## 1. Supported recorder chart families

The initial catalogue must distinguish, rather than combine, these chart families:

- Thermograph — temperature versus time.
- Hygrograph — relative humidity versus time.
- Pluviograph — precipitation accumulation/intensity versus time.
- Barograph — atmospheric pressure versus time.

Each family needs a separately versioned chart profile describing axis direction, units, expected scale markings, chart rotation/orientation, trace conventions, and supported recorder variants. Do not infer an instrument model or scale from an image when it cannot be established.

## 2. Evidence identity and lifecycle

At the conceptual level, every image evidence item is associated with:

- the observation identifier;
- station identifier;
- recorder/chart family;
- observation period and capture timestamp (kept distinct);
- original filename and media type;
- image dimensions and file size;
- uploader identity and upload timestamp;
- integrity digest and evidence status.

These are requirements for a future approved contract, not a proposed database migration. The original image must remain immutable. Any corrected, cropped, deskewed, or enhanced image is a derived artifact linked to the original, never a replacement.

## 3. Reviewer experience requirements

The Observation Review screen is the intended destination. When the feature is implemented, a reviewer must be able to:

1. See whether chart evidence is present, missing, rejected, or unavailable.
2. View every attached chart with its station, instrument family, and observation period.
3. Zoom and pan the original image without losing the surrounding review context.
4. Compare the original with any derived rectified image and digitized trace.
5. Inspect extracted readings, timestamps, units, warnings, and confidence per segment.
6. distinguish machine suggestions from manually entered observations.
7. Approve or return the observation using the existing authorized review workflow; AI must never approve or alter a submitted observation automatically.

No placeholder chart or fabricated reading may be shown as real evidence.

## 4. Analysis pipeline (future implementation)

The processing pipeline is staged so that each result can be checked independently:

1. Validate file type, byte size, dimensions, and image integrity.
2. Preserve and hash the original evidence.
3. Detect chart boundaries and estimate perspective/rotation.
4. Produce a reversible rectified derivative.
5. Identify axes, grid, scale labels, time marks, and chart profile.
6. Segment the recorded trace and distinguish it from grid lines, handwriting, stains, and folds.
7. Map trace coordinates to time and physical units using the identified chart profile.
8. Detect gaps, discontinuities, clipping, implausible jumps, and low-quality regions.
9. Attach confidence and provenance to each extracted interval and reading.
10. Present results for human verification; preserve edits and reviewer decisions as separate provenance.

If chart family, scale, time alignment, or trace identity is uncertain, the system must abstain from producing a numeric result rather than guess.

## 5. Built-in runtime constraint

- All executable code, model weights, and required resources must be packaged during the approved build process.
- No runtime download of executable libraries, plugins, scripts, model weights, or remote code.
- Network use for authorized METRA API operations remains separate from executable-code loading.
- A model is not considered bundled until its exact version, license, checksum, target platforms, package size, and offline inference test are recorded.
- The first implementation should prefer deterministic image preprocessing and transparent quality checks. A trained model is a later component and must be evaluated against representative, labelled chart images before being enabled.
- Do not claim offline AI analysis until inference is demonstrated with network access disabled on each supported target platform.

## 6. Security and audit requirements

Future implementation must enforce server-authoritative authorization for upload, read, and review. Client-side visibility checks are not authorization. Evidence access must be station- and observation-scoped, deny by default, and avoid public image URLs. Validate content by inspecting bytes rather than trusting filename extensions or client MIME headers. Apply bounded file sizes and image dimensions, safe decoding, integrity checks, and retention rules approved by the data owner.

Audit events should record evidence creation, access where required by policy, replacement attempts, deletion/retention actions, processing version, analysis outcome, reviewer corrections, and final review decision. The original evidence must not be silently overwritten or removed by an AI process.

## 7. Acceptance gates before implementation is called complete

- Approved API and storage contracts, permissions, retention policy, and any required database changes.
- Representative real scans/photos for all four recorder families, including poor lighting, skew, folds, faded traces, handwritten annotations, and different scale variants.
- A labelled evaluation set with ground-truth time/value readings and documented chart profiles.
- Measured accuracy, failure/abstention rates, and per-family results; no single aggregate score may hide a weak chart family.
- Automated tests for file validation, authorization boundaries, evidence-to-observation association, image transformations, trace extraction, confidence handling, and audit provenance.
- Flutter reviewer tests plus Android, iOS, and Web build validation where the feature is supported.
- Human reviewer sign-off. AI output remains advisory.

## 8. Explicitly out of scope for this foundation

This document does not add image upload, camera/gallery selection, storage, API endpoints, database tables, RLS policies, RPCs, permissions, AI model files, third-party packages, or a visible AI feature. Those require a separate implementation stage and the required approvals.
# Operational security checklist — METRA 2027

Evidence-based. **Implemented** only when code or config in repo proves it.

| Control | Status | Evidence / gap |
|---------|--------|----------------|
| HTTPS for API URLs | Partial | Client validates URL scheme in places; host must enforce TLS |
| Cryptography / encryption at rest | Partial / production blocker | Drafts, notifications, and local catalogue payloads now use the existing platform secure-storage backend; Android uses documented RSA-OAEP + AES-GCM defaults and iOS uses Keychain. WebCrypto is experimental, exports remain plaintext, device/key-loss tests and provider KMS/backup evidence remain outstanding. See CRYPTOGRAPHIC-BASELINE.md |
| Secrets outside Git | Required policy | Service role key via configuration, not client binary |
| No service-role key on mobile | Implemented intent | Flutter uses user JWT + publishable Supabase key only |
| DB not public | Host responsibility | API uses server-side PostgREST with service role; DB must stay private |
| Least privilege | Partial | Permission codes probed per station/authority; not role-name inference |
| JWT validation | Partial | JwtBearer in Program.cs (issuer/audience/lifetime) |
| Station-scoped authorization | Partial | `RequireStationPermission`, queue checks, policy class |
| Fail-closed on unknown account | Implemented (client) | `hasKnownActiveAccount`; server still returns unknown |
| Audit logging | Partial | Station audit endpoints exist; coverage not claimed complete |
| Backup / restore | Host / NITC | See hosting requirements doc |
| Error monitoring | Host | Not fully specified in app repo |
| Rate limiting | Implemented baseline | ASP.NET Core global fixed window: 120 requests/minute per authenticated subject (anonymous fallback by remote IP), no queue; production gateway/WAF limits and per-route abuse controls still required |
| Dependency integrity | Implemented in CI baseline | Flutter `--enforce-lockfile`; Angular `npm ci`; CodeQL scheduled scanning; dependency updates still require review and vulnerability triage |
| Env separation | Documented | Dev/Test/Staging/Prod required for NITC |

Never treat UI button hiding as authorization.

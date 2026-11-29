# Security master plan (facts)

## Implemented (evidence-backed)
- Flutter: HTTPS-only API base URL validation; secure storage via platform plugins
- .NET: JWT auth required on operational routes; station-scoped authorization; rate limit test (429 after 120/min on health)
- Tests: access-context 401, malformed bearer, observation/station/authority unauthenticated rejection
- CodeQL: passing on branch tip family
- Policy: no homemade encryption (`docs/security/CRYPTO-AND-DEPENDENCY-POLICY.md`)

## Not claimed
- KMS/HSM key custody (hosting)
- Absolute strongest crypto
- Zero third-party libraries
- Completed external penetration test

## Next safe actions
- Expand unauthenticated/malformed-token matrix for every existing route
- Dependency review on lockfiles in CI
- Production CORS/TLS edge checklist at deploy time only

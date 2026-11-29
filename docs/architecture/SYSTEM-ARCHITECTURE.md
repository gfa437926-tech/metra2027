# System architecture (current)

```
[Flutter metra_mobile]
  ├─ Auth session (Supabase client + secure storage)
  ├─ MetraApiClient (HTTPS) ──► [.NET Metra.Api]
  │                                 ├─ Features/Observations
  │                                 ├─ Features/Stations
  │                                 └─ Features/Users (+ authorities)
  │                                        │
  │                                        ▼
  │                               [Hosted data plane / Supabase]
  ├─ Local catalogue (7 forms) → device store only
  ├─ ObservationDraftStore (session/local)
  └─ CLIMATOL UI (job draft) ──X── no live worker API yet

[services/climate-analytics-r]  offline package / future worker
```

Principles: fail-closed access; server authority for permissions; local forms never pretend to be online.

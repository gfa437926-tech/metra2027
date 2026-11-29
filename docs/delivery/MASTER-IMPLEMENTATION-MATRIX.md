# Implementation matrix (code-backed)

Status legend: Not Started | In Progress | UI Complete | Backend Complete | Integrated | Tested | Production Ready | Blocked

| Unit | UI | Business | API | DB | Authz | Tests | Overall |
|------|----|----------|-----|----|-------|-------|--------|
| Login / session | Complete | Complete | Supabase+API | Hosted | Yes | Yes | Integrated / Tested |
| Access context | Complete | Fail-closed | `/me/access-context` | Hosted | Yes | Yes | Integrated / Tested — ops **Blocked** if `accountState!=active` |
| Stations directory + map | Complete | Complete | Stations API | Hosted | Yes | Yes | Integrated / Tested |
| Hourly / daily / phenomenon | Complete | Complete | Observations API | Hosted | Yes | Yes | Integrated / Tested |
| Review / decision | Complete | Complete | Decision API | Hosted | Yes | Yes | Integrated / Tested |
| Admin / registration / audit | Complete | Complete | Users API | Hosted | Yes | Yes | Integrated / Tested |
| Authorities | Complete | Complete | Authorities API | Hosted | Yes | Yes | Integrated / Tested |
| 7 local catalogue forms | Complete | Local validation | **None** | Device only | N/A | Partial | UI Complete — **not** server Integrated |
| Reports / ops / records-AI shells | UI shell | Disabled actions | None | — | — | Widget | UI Complete honest offline |
| CLIMATOL job builder | Complete | Draft/QC only | Proposed only | — | — | Partial | UI Complete — run **Blocked** |
| Climate R package | N/A | QC helpers | None wired | — | — | R tests exist | In Progress offline |
| Heatmaps / national GIS | Not Started | — | None | — | — | — | Blocked |
| Push notifications | Local prefs | — | None | — | — | Partial | In Progress |
| Angular client | Build only | Deferred | — | — | — | CI build | Deferred |

**No unit is marked Production Ready** (hosting, accountState, pen-test, live climate jobs outstanding).

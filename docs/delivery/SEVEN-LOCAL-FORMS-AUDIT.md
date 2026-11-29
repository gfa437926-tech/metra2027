# Seven local forms audit

| Form | Code | Local validate | Local persist | Server API |
|------|------|----------------|---------------|------------|
| Agricultural | agricultural | required/numeric/date | yes | **none** |
| Hourly climate | hourlyclimate | required/numeric/date | yes | **none** |
| Rainfall | rainfall | RainfallSoilLocalRules | yes | **none** |
| Soil | soil | RainfallSoilLocalRules | yes | **none** |
| Fault equipment | faultequipment | required/choices | yes | **none** |
| Fault telecom | faulttelecom | required heavy | yes | **none** |
| Fault IT | faultit | required/choices | yes | **none** |

Gaps: no approved write API; export encrypted package deferred; field-level host errors via `fieldErrors` (in progress commit).

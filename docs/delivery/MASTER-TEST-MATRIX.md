# Test matrix — evidence on `0af2b36`

| Suite | Result | Evidence |
|-------|--------|----------|
| Flutter analyze | success | Client CI job Flutter analyze and test |
| Flutter test | success | same |
| Flutter web release build | success | same |
| Flutter APK release | success | artifact upload step success |
| Flutter iOS unsigned | success | iOS job success |
| .NET build + tests | success | .NET API job |
| Angular build | success | Angular job |
| CodeQL | success | workflow CodeQL on tip commits |
| Full pen-test / load | not run | — |
| Live R/CLIMATOL on real series | not run | no approved job API |

Client CI run: https://github.com/gfa437926-tech/metra2027/actions/runs/46318065474

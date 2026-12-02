# AGENTS.md

Notes for an AI coding agent working in this repo.

## What this repo is

A standalone advisory git hook (`scripts/mutation-test.sh`) that runs Go
mutation testing (gremlins) on only the packages a push touches, plus a
self-contained demo package (`example/orderreport/`) proving the kind of
bug it catches that line coverage does not. It is not itself a Go module
consumed by other code - the demo under `example/` has its own `go.mod` so
it can be run independently of wherever the hook gets wired in.

## Ground rules

- The hook script must always exit 0. Its entire value is being safe to add
  to any repo's pre-push without risking a blocked push over a flaky or
  slow mutation run. Never add a path that can make it exit nonzero.
- It must be a no-op (exit 0, no output) when `gremlins` is not on `PATH`,
  and when the changed-files list is empty or missing. Don't add a hard
  dependency on gremlins being installed.
- Keep it POSIX `sh`, not bash-specific - it has `#!/bin/sh` and may run
  under a minimal shell on another machine. Don't add bashisms (`[[`,
  arrays, `local`, process substitution).
- Scope stays diff-based. Don't change this to scan a whole module by
  default - that was tried in the proof-of-concept this hook came from and
  took 6-8 minutes per module, most of it noise. If you need a full-repo
  scan mode, make it an explicit opt-in flag, not the default behavior.
- `MUTATION_HOOK_MAX_PACKAGES` and the exclude-regex argument exist so a
  consuming repo can tune cost/noise without editing the script. Prefer
  extending those over hardcoding another repo's package names here.

## The example package

`example/orderreport/orderreport.go` has one deliberate, real bug: the
thousands-separator loop in `FormatCents` groups digits from the left
(`i%3==0`) instead of from the right (`(len(s)-i)%3==0`). For amounts under
$10,000 the two are indistinguishable, which is exactly why the existing
test suite (`orderreport_test.go`) never catches it - every test uses a
small amount or only checks for a substring/prefix, never an exact
comma-grouped value at 5+ digits.

Don't fix this bug. It's the point of the demo - `go test -cover` shows
~96% coverage and all-green tests, `GOWORK=off gremlins unleash
./orderreport/...` (run from `example/`) shows the LIVED mutants at the
buggy condition. If you need to re-verify the demo still works after
touching it:

```sh
cd example/orderreport && go test -cover ./...     # expect >90%, all pass
cd example && GOWORK=off gremlins unleash ./orderreport/...   # expect LIVED at the grouping line, efficacy well under 80%
```

If you do add a *new* demo scenario, follow the same shape: a real bug, a
"reasonable-looking" weak test suite that achieves high coverage without
asserting the value where the bug lives, and a one-line manual repro
proving the bug is real (not an equivalent mutant - verify by hand that
mutating the line actually changes program behavior for some input, the
way `FormatCents(123456789)` does here).

## Testing changes to the script itself

There's no test harness for `mutation-test.sh` - it's a small shell script
consumed by `source`/invocation, not imported. Verify changes by hand:

```sh
printf '%s\n' "example/orderreport/orderreport.go" > /tmp/changed.txt
scripts/mutation-test.sh /tmp/changed.txt
```

and confirm:
- it finds the right package and module root
- excluded paths (try adding a `*.sql.go` or a path matching a regex you
  pass as the second argument) produce no output and exit 0
- an empty or missing changed-files file is a silent no-op
- `exit 0` always, by checking `$?` after, even when mutants LIVED

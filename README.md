# mutation-hook

An advisory git pre-push hook that runs mutation testing (via
[gremlins](https://gremlins.dev)) on only the Go packages touched by a push,
and never blocks the push.

## Why this exists

Line coverage answers "did my tests execute this code." It does not answer
"would my tests notice if this code were wrong." A test that calls a
function and only checks "it didn't error" or "the output contains some
substring" can give a package 90%+ coverage while never verifying a single
computed value.

Mutation testing answers the second question directly: it changes one
operator or condition at a time (`+` to `-`, `==` to `!=`, `<` to `<=`, ...)
and reruns the tests. If the tests still pass, that mutant "survived"
(LIVED) - meaning nothing in the suite would catch that class of bug either.

See `example/` for a real, runnable demonstration: a package with 96.8%
line coverage, every test green, and a genuine formatting bug that none of
the tests catch - but gremlins finds in under five seconds.

## What the hook actually does

`scripts/mutation-test.sh`:

1. Reads a list of changed file paths (one per line).
2. Keeps only `.go` files, minus generated/mock files and whatever extra
   exclude pattern the calling repo passes in.
3. Groups the remaining files by the Go package (and module) they belong
   to.
4. Runs `gremlins unleash` on each touched package (capped at
   `MUTATION_HOOK_MAX_PACKAGES`, default 6, to keep hook time bounded).
5. Prints any surviving (LIVED) mutants.
6. Always exits 0. It is advisory: it never fails a push, and it skips
   itself silently if `gremlins` is not installed.

It only looks at packages the push actually touches - not the whole repo -
because a full-repo mutation run on anything nontrivial takes minutes and
drowns real findings in noise from packages where survivors are expected
(see "What this is not good at," below).

## Installing gremlins

```sh
go install github.com/go-gremlins/gremlins/cmd/gremlins@latest
```

Confirm it's on your `PATH`:

```sh
gremlins --version
```

## Wiring it into a repo's pre-push hook

In the target repo's `.githooks/pre-push` (or equivalent), after your normal
test step, with `$changed_files` already holding the list of changed paths
for this push:

```sh
echo "pre-push: advisory mutation testing"
/absolute/path/to/mutation-hook/scripts/mutation-test.sh "$changed_files" 'your/noisy/package/regex'
```

The second argument is optional: an extended regex of additional paths to
skip, on top of the script's built-in `*.sql.go` / mock-file exclusions.
Use it for packages in *your* repo whose tests legitimately can't assert
exact values - chart/image rendering, anything snapshot-tested. Running
mutation testing there just produces survivors nobody will act on.

Because the hook always exits 0, wiring it in is safe even on a machine
without `gremlins` installed, or against a repo this script has never seen.

## Running it manually (not as a hook)

```sh
cd your-package-dir
GOWORK=off gremlins unleash ./...
```

Scope it to one package at a time. A full-module run is slow (minutes) and
most of what it finds in a typical repo will be in rendering/snapshot code,
not real gaps - see the next section.

## What this is good at, and what it is not

**Good at**: pure logic with weak or missing assertions - string/number
formatting, percentage and count calculations, boundary conditions, gating
logic. If nothing in your test suite checks an exact computed value, a
mutated operator there will survive, and that's a real, fixable test gap.

**Not good at (produces noise)**: anything whose correctness can't
practically be asserted exactly - pixel/layout math in chart rendering,
anything tested by "does it render" rather than "is the value right." A
repo with that kind of code will show lots of LIVED mutants there that
aren't bugs, just an inherent limit of the testing style. Exclude those
packages via the regex argument rather than trying to "fix" them.

**Cost**: a single package typically takes a few seconds to ~10s; a whole
module can take 5-10 minutes. That's why this hook scopes to the push's
diff and caps the package count, rather than scanning everything.

## Files

- `scripts/mutation-test.sh` - the hook script itself.
- `example/orderreport/` - a self-contained Go package demonstrating the
  exact failure mode this hook catches. Run `go test -cover ./...` inside
  `example/` to see >80% coverage and all-green tests, then
  `GOWORK=off gremlins unleash ./orderreport/...` from `example/` to see it
  catch the bug coverage missed.
- `AGENTS.md` - notes for an AI coding agent working in this repo.

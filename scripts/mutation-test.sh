#!/bin/sh
# Advisory mutation testing for Go packages touched by a push.
#
# What it does: takes a list of changed files (one path per push, relative to
# the calling repo's root), finds which Go packages they belong to, and runs
# gremlins (https://gremlins.dev) mutation testing on just those packages.
# It never fails the push - gremlins is a local dev aid, not a CI gate - and
# it is a no-op if gremlins is not installed.
#
# Why advisory, not blocking: mutation testing is slow (seconds to minutes
# per package) and noisy on packages whose tests only assert "it ran" rather
# than "it produced the right value" (pixel/layout rendering, anything
# snapshot-tested). See example/ in this repo for the shape of bug it is
# actually good at catching: >80% line coverage with assertions too weak to
# notice a wrong computed value.
#
# Usage: scripts/mutation-test.sh <changed-files-list> [exclude-regex]
#   changed-files-list - a file with one changed path per line, relative to
#                         the repo root (the pre-push hook's $changed_files).
#   exclude-regex       - optional extended regex of paths to skip, appended
#                         to the built-in generated/mock exclusions. Pass the
#                         calling repo's own noise packages here (e.g. chart
#                         rendering, anything snapshot-tested).
#
# Env overrides:
#   MUTATION_HOOK_MAX_PACKAGES - cap on packages scanned per push (default 6)
set -u

changed_files_list="${1:-}"
extra_exclude="${2:-}"
max_packages="${MUTATION_HOOK_MAX_PACKAGES:-6}"

if [ -z "$changed_files_list" ] || [ ! -s "$changed_files_list" ]; then
	exit 0
fi

if ! command -v gremlins >/dev/null 2>&1; then
	echo "pre-push: gremlins not installed, skipping advisory mutation test (see https://gremlins.dev/latest/install/)"
	exit 0
fi

exclude_regex='\.sql\.go$|/mock_|_mock\.go$'
if [ -n "$extra_exclude" ]; then
	exclude_regex="$exclude_regex|$extra_exclude"
fi

repo_root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
pkg_dirs_file=$(mktemp)
trap 'rm -f "$pkg_dirs_file"' EXIT

while IFS= read -r f; do
	case "$f" in
	*.go) ;;
	*) continue ;;
	esac
	if echo "$f" | grep -qE "$exclude_regex"; then
		continue
	fi

	dir="$repo_root/$(dirname "$f")"
	mod_root="$dir"
	while [ "$mod_root" != "/" ] && [ ! -f "$mod_root/go.mod" ]; do
		mod_root=$(dirname "$mod_root")
	done
	[ -f "$mod_root/go.mod" ] || continue

	rel=${dir#"$mod_root"}
	rel=${rel#/}
	echo "$mod_root|$rel" >>"$pkg_dirs_file"
done <"$changed_files_list"

sort -u "$pkg_dirs_file" -o "$pkg_dirs_file"

count=$(wc -l <"$pkg_dirs_file" | tr -d ' ')
if [ "$count" -eq 0 ]; then
	exit 0
fi

echo "pre-push: advisory mutation testing ($count package(s) touched by this push)"
if [ "$count" -gt "$max_packages" ]; then
	echo "  more than $max_packages packages touched - scanning the first $max_packages only; run gremlins manually on the rest if you want full coverage"
fi

n=0
any_lived=0
while IFS='|' read -r mod_root rel; do
	n=$((n + 1))
	[ "$n" -gt "$max_packages" ] && break

	label=${rel:-.}
	echo "  -- $label --"
	out=$(cd "$mod_root" && GOWORK=off gremlins unleash "./$label/..." 2>&1)
	summary=$(echo "$out" | grep -E '^Killed:')
	if [ -z "$summary" ]; then
		echo "    (no mutable code or gremlins could not run here - see raw output below)"
		echo "$out" | tail -5 | sed 's/^/    /'
		continue
	fi
	echo "    $summary"

	lived=$(echo "$summary" | sed -E 's/.*Lived: ([0-9]+).*/\1/')
	if [ "${lived:-0}" -gt 0 ]; then
		any_lived=1
		echo "$out" | grep ' LIVED ' | sed 's/^/    /'
	fi
done <"$pkg_dirs_file"

if [ "$any_lived" -eq 1 ]; then
	echo "pre-push: mutation testing found surviving mutants above - advisory only, push continues. Worth a look before merging."
fi

exit 0

#!/usr/bin/env bash
# Minimal smoke tests for export-claude-session.sh. Exports go to a mktemp dir, removed on exit.
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
s="$root/export-claude-session.sh"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "${@:2}"; then echo "[PASS] $1"; else echo "[FAIL] $1"; fail=1; fi; }

t_list() { "$s" --list | head -1 | grep -q Session; }
t_unknown() { local o rc; o=$("$s" zzz-no-such-session -o "$tmp/x" 2>&1) && return 1; rc=$?; [ "$rc" = 1 ] && grep -q "Found 0 sessions" <<<"$o"; }
t_badout() { "$s" zzz --out "" >/dev/null 2>&1 && return 1; return 0; }
t_baddepth() { "$s" --list --depth bogus >/dev/null 2>&1 && return 1; return 0; }
t_forbidden() { local id; id=$(basename "$(find ~/.claude/projects -mindepth 2 -maxdepth 2 -name '*.jsonl' | head -1)" .jsonl); "$s" "$id" --out ~/.claude/x >/dev/null 2>&1 && return 1; return 0; }
t_export() {
    local f id; f=$(find ~/.claude/projects -mindepth 2 -maxdepth 2 -name '*.jsonl' -size +20k -size -400k | head -1); [ -n "$f" ] || return 1
    id=$(basename "$f" .jsonl)
    "$s" "${id:0:8}" --out "$tmp/e" >/dev/null 2>&1 || return 1
    [ "$(find "$tmp/e" -name transcript.html -size +1k | wc -l)" = 1 ] && [ "$(find "$tmp/e" -name transcript.md -size +100c | wc -l)" = 1 ]
}
check "--list prints a table" t_list
check "unknown session exits 1 with a clear error" t_unknown
check "empty --out rejected" t_badout
check "invalid --depth rejected" t_baddepth
check "--out inside ~/.claude refused" t_forbidden
check "end-to-end export creates html and md" t_export
exit "$fail"

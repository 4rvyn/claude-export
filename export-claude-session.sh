#!/usr/bin/env bash
# Export one Claude Code session into a single readable folder (Linux port of Export-ClaudeSession.ps1).
#   transcript.html   self-contained page, images embedded
#   transcript.md     same conversation as Markdown, pasted images in images/
#   uploads/          images uploaded into the session (~/.claude/uploads)
#   scratch/          files Claude wrote during the session (/tmp/claude-<uid>/*/<id>/scratchpad)
#
#   export-claude-session.sh                   export $CLAUDE_CODE_SESSION_ID (or list sessions if unset)
#   export-claude-session.sh --list            show recent sessions
#   export-claude-session.sh 472b8bb8          export by (start of) session ID
#   export-claude-session.sh 472b8bb8 --depth agent --out DIR
# Flags also accept the PowerShell spellings: -List, -Out, -Depth.
set -euo pipefail

usage() { echo "usage: ${0##*/} [SESSION] [--out DIR] [--depth session|user|assistant|agent|tool|hook] [--list]" >&2; }
die() { echo "error: $*" >&2; exit 1; }

session=""; out=""; out_set=0; depth=""; list=0
while [ $# -gt 0 ]; do
    case "$1" in
        -List|--list|-l) list=1 ;;
        -Out|--out|-o) [ $# -ge 2 ] || die "$1 needs a value"; out="$2"; out_set=1; shift ;;
        -Depth|--depth|-d) [ $# -ge 2 ] || die "$1 needs a value"; depth="$2"; shift ;;
        -h|--help) usage; exit 0 ;;
        -*) usage; die "unknown option '$1'" ;;
        *) session="$1" ;;
    esac
    shift
done

if [ "$out_set" = 1 ] && [ -z "$out" ]; then die "--out must not be empty"; fi
case "$depth" in ''|session|user|assistant|agent|tool|hook) ;; *) die "invalid --depth '$depth' (session|user|assistant|agent|tool|hook)" ;; esac
[ -n "$out" ] || out="$HOME/Desktop/Claude-Exports"

# Claude Code sets this in shells it starts.
if [ -z "$session" ] && [ "$list" = 0 ]; then session="${CLAUDE_CODE_SESSION_ID:-}"; fi

projects="$HOME/.claude/projects"
[ -d "$projects" ] || die "$projects not found"
mapfile -t all < <(find "$projects" -mindepth 2 -maxdepth 2 -name '*.jsonl' -type f)

if [ "$list" = 1 ] || [ -z "$session" ]; then
    printf '%-8s  %-16s  %5s  %s\n' Session 'Last used' MB 'Project folder'
    for f in "${all[@]}"; do
        [ "$(stat -c %s "$f")" -gt 20480 ] || continue
        stat -c '%Y|%s|%n' "$f"
    done | sort -t'|' -k1,1nr | head -20 | while IFS='|' read -r mt sz path; do
        b=$(basename "$path" .jsonl)
        printf '%-8s  %-16s  %5s  %s\n' "${b:0:8}" "$(date -d "@$mt" '+%Y-%m-%d %H:%M')" \
            "$(awk -v s="$sz" 'BEGIN{printf "%.1f", s/1048576}')" "$(basename "$(dirname "$path")")"
    done
    exit 0
fi

match=()
for f in "${all[@]}"; do
    b=$(basename "$f" .jsonl)
    case "${b,,}" in "${session,,}"*) match+=("$f") ;; esac
done
[ "${#match[@]}" -eq 1 ] || die "Found ${#match[@]} sessions starting with '$session'. Use --list and give more characters."
jsonl="${match[0]}"
id=$(basename "$jsonl" .jsonl)

# Absolute now: claude-code-log runs from $HOME below, so a relative --out would split the export.
out=$(realpath -m -- "$out")
tmpbase="${TMPDIR:-/tmp}/claude-$(id -u)"
for src in "$tmpbase/" "$HOME/.claude/" "/tmp/claude-$(id -u)/"; do
    case "$out/" in "$src"*) die "--out must not be inside $src" ;; esac
done

# Widen the short id if another session already owns a same-day folder (marker file records the owner).
day=$(date -d "@$(stat -c %Y "$jsonl")" +%F)
len=8
while :; do
    short="${id:0:$len}"
    dest="$out/${day}_$short"
    marker="$dest/.session-id"
    [ -e "$dest" ] || break
    if [ -f "$marker" ] && [ "$(tr -d '[:space:]' < "$marker")" = "$id" ]; then break; fi
    [ "$len" -lt "${#id}" ] || break
    len=$((len + 4))
done
mkdir -p "$dest"
printf '%s' "$id" > "$marker"   # dotfile: stays out of the summary listing
echo "Exporting $id to $dest"

export PATH="$HOME/.local/bin:$PATH"
convert_failed=0
for fmt in html md; do
    # Pinned to a known-good version rather than "latest"; bump deliberately.
    args=(convert "$jsonl" --format "$fmt")
    if [ "$fmt" = md ]; then args+=(--image-export-mode referenced); else args+=(--image-export-mode embedded); fi
    if [ -n "$depth" ]; then
        args+=(--depth "$depth")
        if [ "$fmt" = md ]; then args+=(--compact); fi
    fi
    args+=(-o "$dest/transcript.$fmt")
    # Run from $HOME: uvx refuses to start inside its own cache.
    log=$(cd "$HOME" && uvx claude-code-log@1.7.0 "${args[@]}" 2>&1) || true
    if [ ! -e "$dest/transcript.$fmt" ]; then
        convert_failed=1
        echo "WARNING: transcript.$fmt was not created:" >&2
        printf '%s\n' "$log" | grep -Ev 'Loading agent|unrecognized message type' | tail -n 10 || true
    fi
done

# A resumed session gets a new ID but its uploads/scratch stay under the old one; collect every ID mentioned.
mapfile -t ids < <({ echo "$id"; grep -oE '"session_?[iI]d":"[0-9a-f-]{36}"' "$jsonl" | grep -oE '[0-9a-f-]{36}' || true; } | awk '!seen[$0]++')

copy_folder() { mkdir -p "$2" && cp -rP "$1/." "$2/"; }  # -P: never follow symlinks

shopt -s nullglob
for sid in "${ids[@]}"; do
    [ -d "$HOME/.claude/uploads/$sid" ] && copy_folder "$HOME/.claude/uploads/$sid" "$dest/uploads"
    for scratch in "$tmpbase"/*/"$sid"/scratchpad; do
        if [ -d "$scratch" ] && [ -n "$(ls -A "$scratch")" ]; then
            if [ "${#ids[@]}" -gt 1 ]; then target="$dest/scratch/${sid:0:8}"; else target="$dest/scratch"; fi
            copy_folder "$scratch" "$target"
        fi
        break
    done
done

printf '\n%-18s %s\n%-18s %s\n' Name MB ---- --
for e in "$dest"/*; do
    [ -e "$e" ] || continue
    printf '%-18s %s\n' "$(basename "$e")" "$(du -sb "$e" | awk '{printf "%.1f", $1/1048576}')"
done
exit "$convert_failed"

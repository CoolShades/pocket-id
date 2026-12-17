#!/usr/bin/env bash
# Rebase the fork's feature commits onto <onto> (main, already synced to the
# upstream release <tag>), resolving conflicts without a human:
#   1. append-only hotspots (union-files.txt) use git's "union" merge driver
#   2. anything left is handed to claude-assist.sh
#
#   rebase.sh <tag> <onto> <feature>
#
# Exit 0: <feature> now sits on <onto>.
# Exit 2: unresolved conflict; the rebase was aborted and <feature> is untouched.
#         The conflicting files are listed in $SYNC_CONFLICTS_FILE if set.
set -euo pipefail
TAG=${1:?tag}; ONTO=${2:?onto}; FEATURE=${3:?feature}
HERE=$(cd "$(dirname "$0")" && pwd)
cd "$(git rev-parse --show-toplevel)"
export GIT_EDITOR=true
# Forensics: with SYNC_LOG_DIR set, every agent round leaves
#   conflict-N-before.diff   the tree as the agent saw it (markers included)
#   conflict-N-after.diff    what the agent changed, before it was staged
#   agent-conflict-N.log     the agent's transcript (via ai-assist.sh)
LOGDIR=${SYNC_LOG_DIR:-}; [ -z "$LOGDIR" ] || mkdir -p "$LOGDIR"
snapshot() { [ -z "$LOGDIR" ] || git diff > "$LOGDIR/$1.diff" 2>/dev/null || true; }
round=0

ATTR="$(git rev-parse --git-path info)/attributes"
mkdir -p "$(dirname "$ATTR")"
grep -vE '^\s*(#|$)' "$HERE/union-files.txt" | while read -r f; do
  grep -qxF "$f merge=union" "$ATTR" 2>/dev/null || echo "$f merge=union" >> "$ATTR"
done

in_progress() {
  [ -d "$(git rev-parse --git-path rebase-merge)" ] || [ -d "$(git rev-parse --git-path rebase-apply)" ]
}
msgnum() { cat "$(git rev-parse --git-path rebase-merge/msgnum)" 2>/dev/null || echo 0; }
fail() {
  echo "::error::rebase: $1"
  [ -n "${SYNC_CONFLICTS_FILE:-}" ] && printf '%s\n' "${conflicted[@]:-}" > "$SYNC_CONFLICTS_FILE"
  git rebase --abort || true
  exit 2
}

git checkout -q "$FEATURE"
echo "rebase: $(git rev-list --count "${REBASE_FROM:-$ONTO}".."$FEATURE") feature commit(s) onto $ONTO ($TAG)"
# REBASE_FROM = the upstream release the feature currently sits on, so only the fork's own commits are replayed and
# never upstream history that is not on <onto> (2.19.x came from a v2 maintenance branch and broke v3.0.0).
if git rebase --onto "$ONTO" "${REBASE_FROM:-$ONTO}"; then
  echo "rebase: clean"
  exit 0
fi

conflicted=()
while in_progress; do
  conflicted=()
  while IFS= read -r f; do [ -n "$f" ] && conflicted+=("$f"); done < <(git diff --name-only --diff-filter=U)
  # Modify/delete: upstream (HEAD, "us" in a rebase) deleted a file the feature edits. Git leaves the feature's
  # copy in the tree with NO markers, so the marker check can't see it, and `git add -A` would resurrect the
  # old file (v3.0.0 deleted app_config_dto.go and the old settings page). The agent ports the hunk to wherever
  # the code moved; the old path stays deleted.
  deleted_upstream=()
  while IFS= read -r f; do [ -n "$f" ] && deleted_upstream+=("$f"); done < <(git status --porcelain | sed -n 's/^DU //p')
  export SYNC_DELETED_UPSTREAM="${deleted_upstream[*]:-}"
  if ((${#conflicted[@]})); then
    echo "rebase: conflicts applying '$(git log -1 --format=%s REBASE_HEAD)':"
    printf '  %s\n' "${conflicted[@]}"
    round=$((round + 1))
    snapshot "conflict-$round-before"
    SYNC_LOG_TAG="conflict-$round" "$HERE/ai-assist.sh" conflicts "$TAG" "${conflicted[@]}" \
      || { snapshot "conflict-$round-after"; fail "could not resolve conflicts automatically"; }
    snapshot "conflict-$round-after"
    if git grep -lE '^(<<<<<<<|>>>>>>>) ' -- "${conflicted[@]}"; then
      fail "conflict markers left behind"
    fi
    for f in "${deleted_upstream[@]:-}"; do
      [ -n "$f" ] || continue
      git rm -q --cached --ignore-unmatch -- "$f"; rm -f -- "$f"
      echo "rebase: kept upstream's deletion of $f"
    done
    # Stage everything: adapting the feature to upstream may touch files beyond the conflicted ones.
    git add -A
  fi
  before=$(msgnum)
  git rebase --continue || true
  if in_progress && [ "$(msgnum)" = "$before" ] && [ -z "$(git diff --name-only --diff-filter=U)" ]; then
    fail "no progress after resolution (commit became empty?)"
  fi
done
echo "rebase: done"

#!/usr/bin/env bash
# public-audit.sh - read-only check that this git repository is safe to make public.
# Run from anywhere inside the repository:   scripts/public-audit.sh
# It changes nothing. Exit code 0 = no failures, 1 = at least one FAIL.
set -u

FAIL=0
fail() { printf '  FAIL  %s\n' "$*"; FAIL=1; }
pass() { printf '  ok    %s\n' "$*"; }
warn() { printf '  warn  %s\n' "$*"; }

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "Run this inside a git repository." >&2; exit 2; }
cd "$(git rev-parse --show-toplevel)" || exit 2
SELF='scripts/public-audit.sh'

FORBIDDEN='(^|/)(\.vault_pass|vault\.yml|id_rsa|id_ed25519|\.env)$|\.(key|pem|box|p12|pfx|kdbx|tfstate)$|^pki/|^etcd-backups/|(^|/)\.vagrant/'

echo "1. Tracked files that must never be public"
hits=$(git ls-files | grep -E "$FORBIDDEN" || true)
if [ -n "$hits" ]; then fail "sensitive paths are tracked:"; echo "$hits" | sed 's/^/          /'; else pass "none tracked"; fi

echo "2. The same paths anywhere in history"
hist=$(git log --all --name-only --pretty=format: 2>/dev/null | sort -u | grep -E "$FORBIDDEN" || true)
if [ -n "$hist" ]; then fail "sensitive paths exist in history (rewrite history before publishing):"; echo "$hist" | sed 's/^/          /'; else pass "history is clean"; fi

echo "3. Secret markers in file contents (all history)"
markers='BEGIN ([A-Z]+ )?PRIVATE KEY|ANSIBLE_VAULT;|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{20,}|xox[baprs]-[A-Za-z0-9-]{10,}'
found=$(git log --all -p --no-color -- . ":(exclude)$SELF" 2>/dev/null | grep -E "$markers" | head -5 || true)
if [ -n "$found" ]; then fail "secret-looking content found (first lines shown):"; echo "$found" | cut -c1-100 | sed 's/^/          /'; else pass "no private keys, vault blobs or tokens"; fi

echo "4. Password-like assignments (heuristic, review by eye)"
assign='(password|passphrase|secret|token)[a-z_]*"?[[:space:]]*[:=][[:space:]]*"?[A-Za-z0-9+/_-]{12,}'
sus=$(git log --all -p --no-color -- . ":(exclude)$SELF" 2>/dev/null | grep -E '^\+' | grep -iE "$assign" | grep -viE 'CHANGE_ME|PASTE|EXAMPLE|placeholder|YOUR_|\{\{' | head -5 || true)
if [ -n "$sus" ]; then warn "possible hard-coded values:"; echo "$sus" | cut -c1-100 | sed 's/^/          /'; else pass "nothing suspicious"; fi

echo "5. Large files in history (over 5 MiB)"
big=$(git rev-list --objects --all 2>/dev/null | git cat-file --batch-check='%(objecttype) %(objectsize) %(rest)' 2>/dev/null | awk '$1=="blob" && $2>5242880 {print $2" bytes  "$3}' || true)
if [ -n "$big" ]; then fail "large blobs in history:"; echo "$big" | sed 's/^/          /'; else pass "none"; fi

echo "6. Commit identities (visible to everyone once public)"
ids=$(git log --all --format='%an <%ae>' 2>/dev/null | sort -u || true)
if [ -z "$ids" ]; then warn "no commits yet"; else
  echo "$ids" | sed 's/^/          /'
  if echo "$ids" | grep -vq 'noreply.github.com'; then warn "an address that is not a GitHub no-reply address is in history"; else pass "only no-reply addresses"; fi
fi

echo "7. .gitignore protects the right things"
for entry in '.vault_pass' '/pki/' '*.box' '.vagrant/' 'etcd-backups/' 'ansible/group_vars/*/vault.yml'; do
  if [ -f .gitignore ] && grep -qxF -- "$entry" .gitignore; then pass "$entry"; else fail "missing from .gitignore: $entry"; fi
done

echo "8. Files a public repository should have"
for f in README.md LICENSE; do [ -f "$f" ] && pass "$f" || fail "missing $f"; done
if grep -qE 'YOUR_USER|YOUR_LINKEDIN_URL|YOUR_EMAIL' README.md 2>/dev/null; then fail "README.md still contains YOUR_... placeholders"; else pass "README placeholders filled in"; fi

echo "9. Personal absolute paths in tracked files"
paths=$(git grep -nIE '/home/[a-z_][a-z0-9_-]*/' -- . ":(exclude)$SELF" 2>/dev/null | head -5 || true)
if [ -n "$paths" ]; then warn "home-directory paths found:"; echo "$paths" | cut -c1-100 | sed 's/^/          /'; else pass "none"; fi

echo
if [ "$FAIL" -eq 0 ]; then echo "RESULT: no failures. Review any warnings, then publish."; else echo "RESULT: failures found. Do NOT publish yet."; fi
exit "$FAIL"

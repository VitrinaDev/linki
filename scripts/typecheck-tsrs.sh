#!/usr/bin/env bash
# The type check of this repo (`npm run typecheck`): runs tsrs, the Rust port of the
# TypeScript 7.1 checker (github.com/oxc-project/tsrs, pinned exactly in package.json).
# The old compiler stays one command away: `npm run typecheck:tsc`. Builds keep their own
# TypeScript.
#
# Fails loudly, never green by accident:
#   - a missing or crashing binary is a non-zero exit, passed through;
#   - a run that reports fewer files than the repo's sources hold (a broken include
#     that "checks" nothing, or stats missing from the output) is exit 1.
#
#   scripts/typecheck-tsrs.sh
#   TSRS_CMD="pnpm dlx --package=typescript@7.1.2 tsc" scripts/typecheck-tsrs.sh   (official TS 7.1)
set -euo pipefail
cd "$(dirname "$0")/.."

read -r -a cmd <<<"${TSRS_CMD:-node_modules/.bin/tsrs}"
"${cmd[@]}" --version >/dev/null

# Route types (.next/types) are part of the program; generate them first.
node_modules/.bin/next typegen >/dev/null

out=$(mktemp)
trap 'rm -f "${out:?}"' EXIT
start=$(date +%s)
set +e
"${cmd[@]}" --noEmit --incremental false -p tsconfig.json --extendedDiagnostics >"$out" 2>&1
rc=$?
set -e
# Diagnostics first, the statistics after them.
grep -v -E '^[A-Za-z][A-Za-z0-9 :+()-]*: +[0-9.]+[sKM]?$' "$out" || true
files=$(awk '/^Files:/{print $2}' "$out" | tail -1)
want=$(git ls-files '*.ts' '*.tsx' '*.mts' | wc -l | tr -d ' ')
secs=$(( $(date +%s) - start ))
if [ "$rc" != 0 ]; then echo "typecheck-tsrs: RED (exit $rc in ${secs}s)"; exit "$rc"; fi
if [ -z "${files:-}" ] || [ "$files" -lt "$want" ]; then
  echo "typecheck-tsrs: RED: the compiler reported ${files:-no} files but the repo holds $want sources; the config checks less than the code"
  exit 1
fi
echo "typecheck-tsrs: GREEN ($files files, $want sources, ${secs}s; $("${cmd[@]}" --version))"

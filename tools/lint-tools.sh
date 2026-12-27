#!/usr/bin/env bash
# The linters for the JavaScript, Python and shell tools.
# Mistakes only, no style, and no file is changed. The rules are in .oxlintrc.json and
# ruff.toml; npx and pipx keep the pinned versions in their own caches.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

fail=0
files() { git ls-files -z -co --exclude-standard -- "$@" ':!tests/vendor'; }

files '*.mjs' '*.js' | xargs -0 npx --yes -p oxlint@1.99.0 -p oxlint-tsgolint@7.1.2000 \
  oxlint --type-aware || fail=1
files '*.py' | xargs -0 pipx run --spec ruff==0.17.8 ruff check || fail=1
files '*.sh' | xargs -0 shellcheck --severity=warning || fail=1
exit $fail

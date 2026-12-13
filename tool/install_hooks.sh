#!/usr/bin/env bash
# Uses the hooks in .githooks/ for this clone. Run once after cloning.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
chmod +x .githooks/*
git config core.hooksPath .githooks
echo "Git hooks installed (core.hooksPath = .githooks)."

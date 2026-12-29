#!/bin/sh
# Checks, tests and confirms that core stays free of host access.
set -e
cd "$(dirname "$0")/.."
export PATH="$HOME/.blood/bin:$PATH"
blood check
blood test
if grep -nE 'needs *\{' core/*.blood | grep -v '_tests\.blood:'; then
    echo "core must not declare needs" >&2
    exit 1
fi
echo "ALL OK"

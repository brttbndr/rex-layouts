#!/bin/sh
# Runs the specs with luacov and fails unless every line of the module ran.
set -eu
rm -f luacov.stats.out luacov.report.out
busted --coverage >/dev/null
luacov
sed -n '/^Summary/,$p' luacov.report.out
total="$(awk '/^Total/ { print $NF }' luacov.report.out)"
if [ "$total" != "100.00%" ]; then
    echo "coverage is $total; every line of the module must run in the specs" >&2
    exit 1
fi

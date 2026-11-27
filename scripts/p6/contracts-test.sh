#!/usr/bin/env bash
# P6 contract fixes, run on the test host from the workdir root through the resource hook.
#   1. Build and run every unit, fuzz and invariant test on the fixed contracts (contracts/).
#   2. Run test/Regression.t.sol against the contracts deployed in P4 (out/p6/old-src, the source
#      verified on OKLink, last changed in commit e30b94b), where each of its three tests must FAIL. That shows the tests
#      catch the three findings of the outside read (2026-11-27).
# The old copy is built in out/p6/old (a throwaway folder in the workdir).
set -euo pipefail
FOUNDRY=ghcr.io/foundry-rs/foundry@sha256:4a16a86f41d30418fbdca47ce2868121bbb0aeaa0a34bde2dd1e2911c4be2464
ROOT="$PWD"
mkdir -p logs out/p6 .home
run() { # run <name> <dir> <cmd>
  docker run --rm --user 1000:1000 -e HOME=/w/.home --name "payproof-p6-$1" --cpus 4 --memory 8g --network none \
    -v "$ROOT:/w" -w "/w/$2" "$FOUNDRY" "$3"
}

echo "== 1. fixed contracts: build and all tests (no fork)"
run fixed contracts "forge --version | head -1 && forge build --sizes > ../logs/p6-forge-build.log 2>&1; rc=\$?; tail -20 ../logs/p6-forge-build.log; [ \$rc -eq 0 ] || exit \$rc; forge test -vv --no-match-contract ForkXLayer > ../logs/p6-forge-test.log 2>&1; rc=\$?; tail -80 ../logs/p6-forge-test.log; exit \$rc"

echo "== 2. the regression tests against the P4 contracts (each must fail)"
rm -rf out/p6/old
mkdir -p out/p6/old/test
cp contracts/foundry.toml out/p6/old/
cp -r out/p6/old-src out/p6/old/src
ln -s ../../../contracts/lib out/p6/old/lib
cp contracts/test/MockCircuits.sol contracts/test/Regression.t.sol out/p6/old/test/
set +e
run old out/p6/old "forge test -vv --match-contract RegressionTest > /w/logs/p6-regression-old.log 2>&1; tail -40 /w/logs/p6-regression-old.log"
set -e
# forge lists failing tests twice (results, then a summary), so count distinct lines.
failed=$({ grep -E '^\[FAIL' logs/p6-regression-old.log || true; } | sort -u | wc -l)
passed=$({ grep -E '^\[PASS\]' logs/p6-regression-old.log || true; } | sort -u | wc -l)
echo "on the P4 contracts: $failed failed, $passed passed (expected 3 failed, 0 passed)"
[ "$failed" -eq 3 ] && [ "$passed" -eq 0 ] || { echo "FAIL: the regression tests do not catch all three findings on the old code"; exit 1; }
rm -rf out/p6/old
echo "contracts test: fixed contracts pass; the three regression tests fail on the P4 contracts"

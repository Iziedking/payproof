#!/usr/bin/env bash
# P6 SIMULATION: rehearse the final DeWEB publish of circuit <#ID>: the landing at the root and the
# app under app/, built by scripts/p6/site-build.sh (out/chain-site, copied to chain/site), over
# the live site (the P5 app, kept as chain/site.live). Same path as the owner's command
# (chain/script/DeWebPublish.s.sol) on an anvil fork of X Layer. The P5 script prepared chain/site
# from app/dist, which is the app alone; this one publishes the whole prepared site. The deployer is
# impersonated on the fork only (--unlocked, no key) and its balance is raised there only; the run
# measures the OKB spent. Nothing is sent to the live chain. Runs from the workdir root on
# node-services through the resource hook.
#
# Checks, in order:
#   1. chain/site.live reads back from the live site byte for byte; chain/site has index.html last;
#   2. without --broadcast forge only simulates: the nonce does not move;
#   3. with --broadcast, one transaction per 24,000-byte chunk of every new or changed file;
#   4. every file of chain/site reads back byte for byte;
#   5. a second run with --broadcast sends nothing.
set -euo pipefail
# The first run (2026-11-27) lost its SSH session in step 3 and the script died with it while the
# fork kept publishing. So the work runs detached (setsid, nohup) and writes logs/deweb-final-run.log
# and its exit code to logs/deweb-final-run.exit; this foreground part only follows the log, and a
# dropped session no longer stops the rehearsal.
if [ -z "${DEWEB_DETACHED:-}" ]; then
  mkdir -p logs
  rm -f logs/deweb-final-run.exit
  DEWEB_DETACHED=1 setsid nohup bash "$0" "$@" > logs/deweb-final-run.log 2>&1 < /dev/null &
  pid=$!
  tail --pid="$pid" -n +1 -f logs/deweb-final-run.log
  code=$(cat logs/deweb-final-run.exit 2>/dev/null || echo 1)
  exit "$code"
fi

FOUNDRY=ghcr.io/foundry-rs/foundry@sha256:4a16a86f41d30418fbdca47ce2868121bbb0aeaa0a34bde2dd1e2911c4be2464
NODE=node@sha256:be8204d4bd327363357f532187b752ff62759c31bedf98e9e18fc08c9cbd605c
LIVE=${XLAYER_RPC:-https://xlayerrpc.okx.com}
ID=${1:-9}
MONTHS=${2:-12}
DEPLOYER=0x5c807eA36fC11a72192d83ecff2b3D4746767612
FORK=http://127.0.0.1:8545
SITE=chain/site
LIVE_SITE=chain/site.live
NAME=payproof-p6-deweb-anvil
mkdir -p out logs .home
cleanup() { docker rm -f "$NAME" payproof-p6-deweb-forge >/dev/null 2>&1 || true; }
trap 'rc=$?; cleanup; echo $rc > logs/deweb-final-run.exit' EXIT
cleanup
rm -rf chain/broadcast chain/cache chain/out

docker run -d --name "$NAME" --cpus 2 --memory 6g "$FOUNDRY" \
  "anvil --fork-url $LIVE --host 127.0.0.1 --port 8545 --timeout 120000 --gas-limit 210000000" >/dev/null
for i in $(seq 1 90); do
  if docker exec "$NAME" sh -c "cast block-number --rpc-url $FORK" >/dev/null 2>&1; then break; fi
  sleep 2
done
docker exec "$NAME" sh -c 'anvil --version | head -1'
echo "fork block $(docker exec "$NAME" sh -c "cast block-number --rpc-url $FORK")"
LIVE_BAL=$(docker exec "$NAME" sh -c "cast balance $DEPLOYER --rpc-url $FORK")
echo "deployer live balance $LIVE_BAL wei"
docker exec "$NAME" sh -c "cast rpc --rpc-url $FORK anvil_impersonateAccount $DEPLOYER" >/dev/null
# Fork only: 1 OKB, so the run is limited by the publish and not by today's balance.
docker exec "$NAME" sh -c "cast rpc --rpc-url $FORK anvil_setBalance $DEPLOYER 0xde0b6b3a7640000" >/dev/null

node_run() { docker run --rm --network "container:$NAME" --cpus 1 --memory 3g --user 1000:1000 \
  -e HOME=/w/.home -v "$PWD:/w" -w /w "$NODE" node scripts/p2/deweb-plan.mts "$@"; }
forge_run() { docker run --rm --name payproof-p6-deweb-forge --network "container:$NAME" --cpus 2 --memory 6g \
  --user 1000:1000 -e HOME=/w/.home -v "$PWD:/w" -w /w/chain "$FOUNDRY" "$1"; }
nonce() { docker exec "$NAME" sh -c "cast nonce $DEPLOYER --rpc-url $FORK"; }
# --gas-limit: forge runs the whole script as one EVM call in simulation, and a publish of this size
# (about 1.2 billion gas over all its transactions) passes forge's default limit for that call
# (first rehearsal: DeployFailed from OutOfGas). It does not change any transaction's own gas.
COMMON="--rpc-url $FORK --chain 196 --sender $DEPLOYER --unlocked --legacy --with-gas-price 20000001 --slow --gas-limit 100000000000"
RUN="forge script script/DeWebPublish.s.sol --sig 'run(uint256,uint256)' $ID $MONTHS $COMMON"

echo "== 1. live copy reads back; new site prepared"
node_run landed "$FORK" "$LIVE_SITE" "$ID" out/deweb-final-before.json >/dev/null \
  || { echo "FAIL: $LIVE_SITE does not match the live site"; exit 1; }
cp "$LIVE_SITE/manifest.json" out/deweb-final-manifest-before.json
EXPECT=$(docker run --rm --user 1000:1000 -v "$PWD:/w" -w /w "$NODE" node -e '
  const before = require("./out/deweb-final-before.json"), old = require("./out/deweb-final-manifest-before.json"), m = require("./chain/site/manifest.json");
  if (m.paths[m.paths.length - 1] !== "index.html") { console.error("FAIL: index.html is not last"); process.exit(1); }
  const onChain = new Map(before.checks.filter((c) => c.sameBytes).map((c) => [c.path, old.sha256[old.paths.indexOf(c.path)]]));
  let tx = 0, bytes = 0, files = 0;
  m.paths.forEach((p, i) => { if (onChain.get(p) !== m.sha256[i]) { tx += Math.ceil(m.sizes[i] / 24000); bytes += m.sizes[i]; files++; } });
  console.error(`${m.paths.length} files in the new site; ${files} new or changed (${bytes} bytes, ${tx} chunks)`);
  console.log(tx);')
echo "expected transactions: $EXPECT"
echo "== owner command and cost estimate, as printed for the live chain"
node_run command "$LIVE" "$SITE" "$ID" "$MONTHS" || true

echo "== 2. simulation only (no --broadcast)"
n0=$(nonce)
t0=$(date +%s)
forge_run "forge --version | head -1; $RUN" > logs/deweb-final-simulate.log 2>&1 || { tail -30 logs/deweb-final-simulate.log; exit 1; }
tail -12 logs/deweb-final-simulate.log
[ "$(nonce)" = "$n0" ] || { echo "FAIL: a simulation changed the nonce"; exit 1; }
echo "nonce before and after $n0; simulation took $(( $(date +%s) - t0 )) s"

echo "== 3. publish with --broadcast (fork)"
b0=$(docker exec "$NAME" sh -c "cast balance $DEPLOYER --rpc-url $FORK")
blk0=$(docker exec "$NAME" sh -c "cast block-number --rpc-url $FORK")
t0=$(date +%s)
forge_run "$RUN --broadcast" > logs/deweb-final-broadcast.log 2>&1 || { tail -30 logs/deweb-final-broadcast.log; exit 1; }
tail -8 logs/deweb-final-broadcast.log
n1=$(nonce)
b1=$(docker exec "$NAME" sh -c "cast balance $DEPLOYER --rpc-url $FORK")
blk1=$(docker exec "$NAME" sh -c "cast block-number --rpc-url $FORK")
SPENT=$((b0 - b1))
echo "nonce $n0 -> $n1: $((n1 - n0)) transactions (expected $EXPECT); spent $SPENT wei; blocks $blk0 -> $blk1; took $(( $(date +%s) - t0 )) s"
[ "$((n1 - n0))" = "$EXPECT" ] || { echo "FAIL: transaction count differs from the expected chunks"; exit 1; }
cp chain/broadcast/DeWebPublish.s.sol/196/run-latest.json out/deweb-final-run-latest.json
docker run --rm --user 1000:1000 -v "$PWD:/w" -w /w "$NODE" node -e '
  const r = require("./out/deweb-final-run-latest.json"); const g = r.receipts.map((x) => Number(BigInt(x.gasUsed)));
  const sum = g.reduce((a, b) => a + b, 0);
  console.log(JSON.stringify({ receipts: g.length, gasUsed: sum, maxGasOneTx: Math.max(...g), okbAt20000001: sum * 20000001 / 1e18 }));' \
  | tee out/deweb-final-gas.json

echo "== 4. read every file back"
node_run landed "$FORK" "$SITE" "$ID" out/deweb-final-landed.json

echo "== 5. a second run with --broadcast must send nothing"
forge_run "$RUN --broadcast" > logs/deweb-final-rerun.log 2>&1 || true
[ "$(nonce)" = "$n1" ] || { echo "FAIL: a second run sent transactions"; exit 1; }
echo "nonce before and after $n1"
echo "{\"liveBalanceWei\":\"$LIVE_BAL\",\"balanceRaisedOnForkOnly\":true,\"nonceStart\":$n0,\"nonceAfterPublish\":$n1,\"transactions\":$((n1 - n0)),\"expected\":$EXPECT,\"spentWei\":\"$SPENT\"}" > out/deweb-final-summary.json
docker logs "$NAME" > logs/anvil-p6-deweb-final-dryrun.log 2>&1 || true
echo "ALL CHECKS PASSED"

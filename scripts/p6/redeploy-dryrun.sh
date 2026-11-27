#!/usr/bin/env bash
# P6 SIMULATION: the redeploy after the outside read, end to end, on an anvil fork of X Layer,
# with the forge and cast commands the owner will sign on mainnet. Nothing is sent to X Layer and
# no key is used: every sender (the deployer and the three test holders) is impersonated on the
# fork only.
#
#   1. Deploy.s.sol redeploy(): new SplitVault and Listings on the existing RuleRegistry.
#   2. Deploy.s.sol setup(): split 1 on the fee circuit (FEE_ID) with the existing ShareToken, and
#      a listing of SIMULATED engine B (circuit 16) with a BOUNTY of USDT0.
#   3. The deployer, as operator, opens round 1 with DEPOSIT vault units.
#   4. A holder that is not the operator tries to open a round: refused (the new rule).
#   5. Each holder claims the payout circuit 8 accepts for its shares at the snapshot.
#   6. Holder 2 commits and reveals a bonus of 17 fen against engine B and is paid the bounty.
#
# The deployer sends each holder HOLDER_OKB wei first (plain transfers, as on mainnet), so a pass
# shows those amounts pay for the claims. If the deployer holds less USDT0 than the round and the
# bounty need, it is given that much with anvil_dealERC20 ON THE FORK ONLY, and the log says so.
# Writes out/p6/redeploy/: gas and OKB per transaction, and a summary. Runs from the workdir root on
# the test host through the resource hook.
set -euo pipefail
FOUNDRY=ghcr.io/foundry-rs/foundry@sha256:4a16a86f41d30418fbdca47ce2868121bbb0aeaa0a34bde2dd1e2911c4be2464
LIVE=${XLAYER_RPC:-https://xlayerrpc.okx.com}
DEPLOYER=0x5c807eA36fC11a72192d83ecff2b3D4746767612
USDT0=0x779Ded0c9e1022225f8E0630b35a9b54bE713736
REGISTRY=0xBc7187E1C31841396962f8498dEaa513df28cC50
TOKEN=0x7845A53c8E5E5352576FbBB821351260B56cFC2c
TREASURY=0xDcDa62b9044911474Bd2A7d00b12A3cb985dF84A
H1=0x6E0A5DD087e451620601C5c03cc0c6AB94b709F5
H2=0xdbf10E16E30D681f2926546401e7E85869898008
H3=0x5AB0bB350C9Dc781C404d9eb5d8C5772411b7E51
SPLIT_RULE=1
CN_RULE=2
FEE_ID=17
DEPOSIT=${DEPOSIT:-100}      # vault units: 1.00 USDT0 (owner decision D5)
BOUNTY=${BOUNTY:-1000000}    # base units: 1.00 USDT0 (D5)
WINDOW=604800                # 7 days
HOLDER_OKB=${HOLDER_OKB:-2200000000000000,2600000000000000,2200000000000000}
FORK=http://127.0.0.1:8545
NAME=payproof-p6-redeploy-anvil
OUT=out/p6/redeploy
IFS=, read -r O1 O2 O3 <<< "$HOLDER_OKB"
mkdir -p "$OUT" logs .home
cleanup() { docker rm -f "$NAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT
cleanup
rm -rf contracts/broadcast
: > "$OUT/tx.tsv"

docker run -d --name "$NAME" --cpus 3 --memory 6g --user 1000:1000 -e HOME=/w/.home -v "$PWD:/w" -w /w/contracts \
  "$FOUNDRY" "anvil --fork-url $LIVE --host 127.0.0.1 --port 8545 --timeout 120000" >/dev/null
x() { docker exec "$NAME" sh -c "$1"; }
for i in $(seq 1 90); do x "cast block-number --rpc-url $FORK" >/dev/null 2>&1 && break; sleep 2; done
x 'anvil --version | head -1'
FORKBLOCK=$(x "cast block-number --rpc-url $FORK")
echo "fork block $FORKBLOCK"
GASPRICE=$(x "cast gas-price --rpc-url $LIVE")
echo "live gas price $GASPRICE wei"
for a in $DEPLOYER $H1 $H2 $H3; do x "cast rpc --rpc-url $FORK anvil_impersonateAccount $a" >/dev/null; done
call() { x "cast call --rpc-url $FORK $*"; }
okb() { x "cast balance $1 --rpc-url $FORK"; }

echo "== 0. live state"
# rule() returns one struct, so the return type is a tuple inside a tuple.
RULE_T="'rule(uint256)(((address,uint64),(address,uint64),uint32,uint32,address,bytes32,bytes32,string))'"
echo "rule $SPLIT_RULE: $(call $REGISTRY "$RULE_T" $SPLIT_RULE)"
echo "rule $CN_RULE: $(call $REGISTRY "$RULE_T" $CN_RULE)"
S1=$(call $TOKEN "'balanceOf(address)(uint256)'" $H1); S2=$(call $TOKEN "'balanceOf(address)(uint256)'" $H2); S3=$(call $TOKEN "'balanceOf(address)(uint256)'" $H3)
TOTAL=$(call $TOKEN "'totalSupply()(uint256)'" | awk '{print $1}')
echo "shares now: $S1 $S2 $S3 of $TOTAL"
DEP_OKB0=$(okb $DEPLOYER); DEP_USD0=$(call $USDT0 "'balanceOf(address)(uint256)'" $DEPLOYER | awk '{print $1}')
echo "deployer before: OKB $DEP_OKB0 wei, USDT0 $DEP_USD0"
for h in $H1 $H2 $H3; do echo "holder $h before: OKB $(okb $h) wei"; done
NEED=$((DEPOSIT * 10000 + BOUNTY))
if [ "$DEP_USD0" -lt "$NEED" ]; then
  x "cast rpc --rpc-url $FORK anvil_dealERC20 $DEPLOYER $USDT0 $(printf '0x%x' $NEED)" >/dev/null
  echo "SIMULATED funding on the fork: deployer USDT0 set to $NEED (live it holds $DEP_USD0; it needs $NEED for the round and the bounty)"
fi

COMMON="--rpc-url $FORK --chain 196 --legacy --gas-price $GASPRICE"
send() { # send <label> <from> <to> <sig> [args...]: one transaction; logs label, hash, status, gas
  local label=$1 from=$2; shift 2
  local out; out=$(x "cast send --unlocked --from $from $COMMON $*")
  local h s g; h=$(echo "$out" | awk '$1=="transactionHash"{print $2}'); s=$(echo "$out" | awk '$1=="status"{print $2}'); g=$(echo "$out" | awk '$1=="gasUsed"{print $2}')
  printf '%s\t%s\t%s\t%s\t%s\n' "$label" "$from" "$h" "$s" "$g" >> "$OUT/tx.tsv"
  echo "$label: status $s gas $g"
  [ "$s" = "1" ] || { echo "FAIL: $label"; exit 1; }
}
script_gas() { # sums gas of a forge broadcast record into tx.tsv
  local label=$1 file=$2
  x "cat $file" | python3 -c "
import json,sys
j=json.load(sys.stdin)
for t,r in zip(j['transactions'],j['receipts']):
    name=t.get('contractName') or t.get('function') or 'call'
    print(chr(9).join(['$label '+name,r['from'],r['transactionHash'],str(int(r['status'],16)),str(int(r['gasUsed'],16))]))
" >> "$OUT/tx.tsv"
}

echo "== 1. fund the holders for gas (deployer -> holders)"
send "fund h1" $DEPLOYER $H1 --value $O1
send "fund h2" $DEPLOYER $H2 --value $O2
send "fund h3" $DEPLOYER $H3 --value $O3

echo "== 2. redeploy SplitVault and Listings"
DEP=$(x "REGISTRY=$REGISTRY TREASURY=$TREASURY forge script script/Deploy.s.sol --sig 'redeploy()' \
  --rpc-url $FORK --chain 196 --sender $DEPLOYER --unlocked --legacy --with-gas-price $GASPRICE --slow --broadcast")
echo "$DEP" | grep -E '^ +(VAULT|LISTINGS) ' || { echo "$DEP" | tail -30; exit 1; }
VAULT=$(echo "$DEP" | awk '$1=="VAULT"{print $2}'); LISTINGS=$(echo "$DEP" | awk '$1=="LISTINGS"{print $2}')
script_gas redeploy broadcast/Deploy.s.sol/196/redeploy-latest.json
echo "$DEP" | grep -E 'Estimated total gas|Estimated amount required|Total Paid' || true

echo "== 3. setup: split and engine B listing"
SET=$(x "REGISTRY=$REGISTRY VAULT=$VAULT LISTINGS=$LISTINGS SHARE_TOKEN=$TOKEN SPLIT_RULE=$SPLIT_RULE CN_RULE=$CN_RULE \
  FEE_ID=$FEE_ID PAY_TOKEN=$USDT0 CLAIM_WINDOW=$WINDOW BOUNTY=$BOUNTY forge script script/Deploy.s.sol --sig 'setup()' \
  --rpc-url $FORK --chain 196 --sender $DEPLOYER --unlocked --legacy --with-gas-price $GASPRICE --slow --broadcast")
echo "$SET" | grep -E '^ +(SPLIT_ID|LISTING_ID) ' || { echo "$SET" | tail -30; exit 1; }
SPLIT=$(echo "$SET" | awk '$1=="SPLIT_ID"{print $2}'); LISTING=$(echo "$SET" | awk '$1=="LISTING_ID"{print $2}')
script_gas setup broadcast/Deploy.s.sol/196/setup-latest.json
echo "$SET" | grep -E 'Estimated total gas|Estimated amount required|Total Paid' || true

echo "== 4. open round 1 ($DEPOSIT units) as the operator"
send "approve vault" $DEPLOYER $USDT0 "'approve(address,uint256)'" $VAULT $((DEPOSIT * 10000))
send "openRound" $DEPLOYER $VAULT "'openRound(uint256,uint32)'" $SPLIT $DEPOSIT
ROUND=1
echo "round: $(call $VAULT "'round(uint256,uint256)((uint32,uint32,uint32,uint32,uint64,uint64,uint256,bool))'" $SPLIT $ROUND)"

echo "== 5. a holder is not the operator: opening a round is refused"
if x "cast call --from $H2 --rpc-url $FORK $VAULT 'openRound(uint256,uint32)' $SPLIT 1" >/dev/null 2>&1; then
  echo "FAIL: a holder could open a round"; exit 1
fi
echo "holder 2 openRound(1): refused, as it must be"

POT=$DEPOSIT
pay() { echo $(( POT * 8500 * $1 / (TOTAL * 10000) )); }
P1=$(pay $S1); P2=$(pay $S2); P3=$(pay $S3)
echo "== 6. claims: the rule gives $P1, $P2, $P3 for shares $S1, $S2, $S3 of $TOTAL"
send "claim h1" $H1 $VAULT "'claim(uint256,uint256,uint32)'" $SPLIT $ROUND $P1
send "claim h2" $H2 $VAULT "'claim(uint256,uint256,uint32)'" $SPLIT $ROUND $P2
send "claim h3" $H3 $VAULT "'claim(uint256,uint256,uint32)'" $SPLIT $ROUND $P3

echo "== 7. holder 2 disproves SIMULATED engine B with a bonus of 17 fen"
SALT=0x7061797072000000000000000000000000000000000000000000000000000002
C=$(call $LISTINGS "'commitmentOf(uint256,bytes,bytes32,address)(bytes32)'" $LISTING 0x11000000 $SALT $H2)
send "commit" $H2 $LISTINGS "'commit(bytes32)'" $C
send "reveal" $H2 $LISTINGS "'reveal(uint256,bytes,bytes32)'" $LISTING 0x11000000 $SALT

echo "== end"
for h in $H1 $H2 $H3; do echo "holder $h after: OKB $(okb $h) wei, USDT0 $(call $USDT0 "'balanceOf(address)(uint256)'" $h)"; done
DEP_OKB1=$(okb $DEPLOYER)
echo "deployer after: OKB $DEP_OKB1 wei"
python3 - "$OUT" "$GASPRICE" <<PY
import json,sys
out,gp=sys.argv[1],int(sys.argv[2])
rows=[l.split(chr(9)) for l in open(out+'/tx.tsv').read().strip().splitlines()]
total=0;by={}
for label,frm,h,st,gas in rows:
    g=int(gas);total+=g;by[frm.lower()]=by.get(frm.lower(),0)+g
f=lambda w:'%.6f'%(w/1e18)
res={'forkBlock':$FORKBLOCK,'gasPrice':str(gp),'vault':'$VAULT','listings':'$LISTINGS','split':$SPLIT,'listing':$LISTING,
 'payouts':[$P1,$P2,$P3],'shares':[$S1,$S2,$S3],'transactions':len(rows),'gasTotal':str(total),'okbTotal':f(total*gp),
 'gasBySender':{k:{'gas':str(v),'okb':f(v*gp)} for k,v in by.items()},
 'holderFunding':['$O1','$O2','$O3'],'deployerOkbBefore':'$DEP_OKB0','deployerOkbAfter':'$DEP_OKB1','simulated':True}
json.dump(res,open(out+'/summary.json','w'),indent=2);print(json.dumps(res,indent=2))
PY
cp "$OUT/tx.tsv" "$OUT/tx-$FORKBLOCK.tsv"
docker logs "$NAME" 2>&1 | sed -E 's/(0x[0-9a-f]{64})/<cut>/g' > logs/anvil-p6-redeploy.log || true
echo "redeploy dry run: redeploy, setup, round by the operator, refusal for a holder, 3 claims and the engine B disproof passed on the fork"

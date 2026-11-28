# P6: fixing three contract issues and redeploying (2026-11-27)

An outside read of the P4 contracts found three issues. This records the fixes, the tests that
show them, the fork rehearsal of the redeploy and the commands the owner signs.

## The three issues and the fixes

| # | Contract | Issue | Fix chosen | Why this one |
| --- | --- | --- | --- | --- |
| 1 | Listings | A withdraw request never lapsed. A lister could ask on day one and, from day 7 on, withdraw at any moment, ready to pull the bounty as soon as a disproof showed up | A request is usable for 3 days (`WITHDRAW_WINDOW`) once its 7-day delay has passed, then lapses; a new request starts a new 7-day wait | The other option, blocking withdrawal while a young commitment exists, does not work here: a commitment is a hash that hides which listing it is for, so the contract cannot tell which listing to block. It would also let anyone block every withdrawal for ever by sending a commitment every few blocks |
| 2 | SplitVault | Anyone could open a round with the smallest deposit, which pulls the whole carry into the pot at a snapshot one block earlier. Someone who bought shares just before could time it | Only the split's operator opens rounds | A minimum deposit would only raise the price of the attack: a buyer with a large share gets most of the deposit back as a holder, so the minimum would have to be larger than any carry the split might build up. The operator already opens every round in the product (PLAN J4) |
| 3 | Listings | `reveal` checked the engine's and the decision circuit's netlist hashes but not the validity circuit's | `reveal` checks the validity netlist against `validityNetlistHash` before running it | The registry already stores the hash; this makes the validity circuit pinned like the other two |

What each fix leaves open is in `docs/threat-model.md` (T12, T14, T18).

## Tests (task `p6-contracts-test`, node-services, 2026-11-27)

`scripts/p6/contracts-test.sh`, Foundry 1.8.6 image, no network:

- The fixed contracts: 47 tests pass (unit, fuzz with 1,000 runs, invariants with 256 runs).
  New: `test_withdrawRequestLapsesAfterItsWindow`, `test_lapsedRequestNeedsANewRequestAndTheFullDelay`,
  `test_withdrawOnTheLastSecondOfTheWindow`, `test_changedValidityCircuitStopsTheReveal`,
  `test_onlyTheOperatorOpensRounds`, `test_aBuyerCannotTimeTheCarry`. The existing SplitVault
  tests now open rounds as the operator.
- `test/Regression.t.sol` against the P4 source (the code verified on OKLink, last changed in
  commit e30b94b): all three tests fail ("next call did not revert as expected"), as they must.
  The file compiles against both versions, so the failures come from behaviour, not from names
  that did not exist before.

Logs: `docs/evidence/p6/contracts-test/`.

## What is redeployed

Only `SplitVault` and `Listings` changed. Both are deployed again on the existing
`RuleRegistry` (`0xBc7187E1C31841396962f8498dEaa513df28cC50`), which keeps rules 1 to 3 and the
17 proof attestations. The `ShareToken` (`0x7845A53c8E5E5352576FbBB821351260B56cFC2c`) is kept;
its holders now hold 40, 30 and 30 shares (h1 moved 10 to h3 in the P4 round). The P4
`SplitVault` and `Listings` stay on chain as history; the README marks them superseded.

## Rehearsal (task `p6-redeploy-dryrun`, SIMULATION)

`scripts/p6/redeploy-dryrun.sh` on an anvil 1.8.6 fork of X Layer at block 77,004,210, live gas
price 20,000,001 wei, every sender impersonated (no key). The deployer's live USDT0 (0.202) is
less than the round and the bounty need (2.00), so on the fork only it was set to 2.00 USDT0.

| Step | Sender | Gas |
| --- | --- | --- |
| Fund h1, h2, h3 with 0.0022, 0.0026, 0.0022 OKB | deployer | 21,000 each |
| Deploy SplitVault | deployer | 2,411,261 |
| Deploy Listings | deployer | 2,037,724 |
| Create split 1 | deployer | 3,177,592 |
| Approve the bounty | deployer | 53,365 |
| List SIMULATED engine B (circuit 16), 1.00 USDT0 | deployer | 511,329 |
| Approve the deposit | deployer | 53,365 |
| Open round 1 with 1.00 USDT0 | deployer | 4,126,922 |
| h2 tries to open a round | h2 | refused (call only) |
| h1 claims 0.34 USDT0 (40 shares) | h1 | 98,313,080 |
| h2 claims 0.25 USDT0 (30 shares) | h2 | 98,301,594 |
| h3 claims 0.25 USDT0 (30 shares) | h3 | 98,301,594 |
| h2 commits a disproof of engine B | h2 | 45,986 |
| h2 reveals a bonus of 17 fen; engine B disproved, 1.00 USDT0 paid | h2 | 17,358,590 |

| Cost at 20,000,001 wei | Gas | OKB |
| --- | --- | --- |
| All 15 transactions | 324,755,402 | 0.006495 |
| Paid by the deployer | 12,434,558 | 0.000249 |
| Sent by the deployer to the holders for their gas | | 0.007000 |
| Spent by h1, h2, h3 | 98,313,080 / 115,706,170 / 98,301,594 | 0.001966 / 0.002314 / 0.001966 |

The deployer's OKB went from 0.030673 to 0.023424 on the fork (0.007249 in all). Each holder
ended with about 0.0005 OKB left. Evidence: `docs/evidence/p6/redeploy-dryrun/` (summary, every
transaction with its gas, the run log).

## Commands for the owner

Not run yet. Each command is sent by the owner from `contracts/`, one at a time; the agent reads
each result back before the next. Gas limits are set by hand because the public RPC does not
estimate calls as heavy as a claim.

### Step 0: the holders send their USDT0 back (owner's choice, 2026-11-27)

Live read at block 77,005,685: the deployer holds 0.030673 OKB and 0.202 USDT0; h1, h2 and h3 hold
0.42, 1.25 and 0.17 USDT0 and 0.000231, 0.000286 and 0.000234 OKB. A USDT0 transfer to the
deployer estimates at 44,395 gas from each holder (`eth_estimateGas`, live), which is
0.00000089 OKB at 20,000,001 wei, so each holder pays it from what it holds. Each holder sends its
whole USDT0 balance back (1.84 in all), leaving the deployer 2.042 USDT0, enough for the 1.00
round and the 1.00 bounty. The rest of the run is as rehearsed.

| Step | Sender | Gas | OKB |
| --- | --- | --- | --- |
| h1, h2, h3 send 0.42, 1.25, 0.17 USDT0 to the deployer | each holder | 44,395 each (estimate) | 0.00000089 each |

## Live run (X Layer mainnet, 2026-11-27)

Each result was read back from https://xlayerrpc.okx.com before the next command.

| Step | Sender | Transaction | Block | Gas | Rehearsal gas |
| --- | --- | --- | --- | --- | --- |
| h1 sends 0.42 USDT0 to the deployer | h1 | 0x972b028e6927b8c83b75dcc1c94625fd034d525965ad0ae4dd4f9d549032022b | 77,006,112 | 39,012 | not rehearsed |
| h2 sends 1.25 USDT0 to the deployer | h2 | 0xba6b8baac567e4c06091cd10e8f392cd767dcf65ef337e800234592a77b6a8f2 | 77,006,422 | 39,012 | not rehearsed |
| h3 sends 0.17 USDT0 to the deployer | h3 | 0x98dcc0e4fc4b4af43ef7ee6efd13050998517a20c7480fb679d097163ccfc949 | 77,006,605 | 39,012 | not rehearsed |
| Fund h1, h2, h3 with 0.0022, 0.0026, 0.0022 OKB | deployer | nonces 548, 549, 550 (hashes to be read from the explorer) | | 21,000 each | 21,000 each |
| Deploy SplitVault `0x17C61b15D2EB59Cb9bA11B9d0816109b109C3aB5` | deployer | 0x3801c0cc28317f8690cffc223e1d56336897a1792b670522b154a70fdb02a082 | 77,018,148 | 2,411,261 | 2,411,261 |
| Deploy Listings `0x213112cC44C8B0B036C7F2Cab9e1f858d5d3199f` | deployer | 0xa7285ef53cfb4bf9eda7ea1e9b531d40316e6ebb61ea2cfb2d81b256cb62eb8e | 77,018,150 | 2,037,724 | 2,037,724 |
| Create split 1 (operator: deployer) | deployer | 0x5d9238f1410db0e9914f36ec4eb4b9be345579f6a016f23698762a145a43d72d | 77,047,461 | 3,177,592 | 3,177,592 |
| Approve the 1.00 USDT0 bounty | deployer | 0xcf8b903ec96921ccb25699b603831353ee8cf31743e8654ee9adf4ca4ca12f33 | 77,047,480 | 53,365 | 53,365 |
| List SIMULATED engine B (circuit 16), listing 1, bounty 1.00 USDT0 | deployer | 0x0828cc4c3ea805aea71453ea49533e6140f28b8b88a962d2df90f921c040ad29 | 77,047,486 | 511,329 | 511,329 |
| Approve the vault for the 1.00 USDT0 deposit | deployer | 0x81141fbaa62bb4b3262f3309561aa44cd115d92d78d12fba3a1ac62d5ef2ce34 | 77,048,786 | 53,365 | 53,365 |
| Open round 1 with 1.00 USDT0 (pot 100, fee 10 paid to the operator, snapshot block 77,048,853, claim deadline 2026-12-04 22:18:10 UTC) | deployer | 0xe1f8a69b8e0de8f967d1a330e7f81efa4d5d79dce0b01b3ad6c824dd742aa81e | 77,048,854 | 4,126,922 | 4,126,922 |
| h1 claims 0.34 USDT0 (34 units, 40 shares) | h1 | 0x92b9fd6b050497b431e06dc2472ed76928c65e624591cd829d54a07340bf5541 | 77,088,510 | 98,330,180 | 98,313,080 |
| h2 claims 0.25 USDT0 (25 units, 30 shares) | h2 | 0x464e9ea70ef6c644d4ade9e863b3e6f615e32d0ae365ada91501f4bbac95b154 | 77,088,639 | 98,318,694 | 98,301,594 |
| h3 claims 0.25 USDT0 (25 units, 30 shares) | h3 | 0xdddc7c1d168713f165ae06cfe393c318981700a42d553b12b6be7592ba9d1876 | 77,088,922 | 98,318,694 | 98,301,594 |
| h2 commits to a disproof of engine B (commitment 0x56d10c41012b0028ceedc254b6515ff5e5af5314c96a2217f40e613111f76e65) | h2 | 0x96e2ecad2d6b8893ee6b2e79b48d7d18dfd70e08b922f831546391acfccf46cf | 77,089,086 | 45,986 | 45,986 |
| h2 reveals a bonus of 17 fen; SIMULATED engine B disproved, 1.00 USDT0 bounty paid to h2 | h2 | 0x312538ed7717fa68ad2dc0ed368a465946a63ad2b2b68af65ff827be5de8c0c8 | 77,090,967 | 17,358,590 | 17,358,590 |

Read back after the deploy: SplitVault has 10,790 bytes of code, `registry()` is the kept
RuleRegistry and `TREASURY()` the treasury; Listings has 8,940 bytes, the same registry and
treasury, and `owner()` is the deployer. After the refunds the deployer held 2.042 USDT0; after the
deploy it holds 0.023583 OKB at nonce 553.

Source verification: both contracts were submitted with `forge verify-contract --verifier oklink`
(the P4 settings, constructor arguments from `cast abi-encode`). On 2026-11-27 both OKLink contract
pages show "Contract source code verified", contract names SplitVault and Listings, compiler
v0.8.28+commit.7893614a.

After setup: Listings holds the 1.00 USDT0 bounty; the deployer holds 1.042 USDT0 and 0.023508 OKB. The first setup attempt stopped in forge's own simulation on an RPC timeout (xlayerrpc.okx.com) and sent nothing (nonce stayed 553); the second used https://rpc.xlayer.tech.

The h1 claim used 17,100 gas more than the rehearsal. That is exactly the difference between writing a USDT0 balance slot that is zero (20,000 gas) and one that is not (2,900 gas): on the fork h1 still held 0.42 USDT0 when it claimed, but live it had sent all of it back to the deployer first (step 0), so the payout wrote to an empty slot. h2 and h3 also sent their whole balance back, so the same 17,100 was expected on their claims, 98,318,694 each; h2 and h3 both came in at exactly that.

After the disproof: Listings holds 0 USDT0; the vault holds 0.06 USDT0 (the part of round 1 the rule does not pay out, carried to the next round); the deployer holds 0.142 USDT0 (1.042 less the 1.00 deposit plus the 0.10 operator fee); h1 0.34, h2 1.25 (claim 0.25 plus the 1.00 bounty), h3 0.25. Every live gas figure equals the rehearsal except the three claims, which each used 17,100 more for the reason above.

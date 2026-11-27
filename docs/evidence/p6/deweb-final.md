# P6: rehearsal of the final DeWEB publish (2026-11-27, SIMULATION)

Task `p6-deweb-final-dryrun` on node-services, `scripts/p6/deweb-final-dryrun.sh`, anvil 1.8.6 fork of
X Layer at block 77,006,260. The deployer was impersonated on the fork only and its balance raised
there only. Nothing was sent to the live chain.

What was published on the fork: the candidate site from `scripts/p6/site-build.sh`, the landing at
the root and the app under `app/`, with the self-hosted fonts. It still uses the P4 contract
addresses; the final build after the redeploy changes only the app's JavaScript chunk that holds them,
so its size and cost should be close to this. It will be rehearsed again before the live publish.

The P5 script (`scripts/p5/deweb-update-dryrun.sh`) prepares `chain/site` from `app/dist`, which is
the app alone. A first attempt with it was stopped on 2026-11-27 and is not used here.

## Results

| Check | Result |
| --- | --- |
| The committed copy of the live site (`chain/site.live`) reads back from the fork byte for byte | passed |
| New site | 334 files, 331 new or changed, 8,671,155 bytes, 626 chunks of 24,000 bytes |
| Cost estimate printed with the owner's command | 0.039945 OKB at 20,000,001 wei |
| Simulation without `--broadcast` | nonce unchanged (548); forge estimated 2,864,447,835 gas and asked for 0.057289 OKB up front |
| Publish with `--broadcast` | 626 transactions, nonces 548 to 1,173, all status 1, blocks 77,006,261 to 77,006,886 |
| Gas used | 2,034,294,797 in all; the largest single transaction 5,537,164 |
| OKB spent at 20,000,001 wei | 0.040686 |
| Every file reads back byte for byte after the publish | NOT RUN (see below) |
| A second run sends nothing | NOT RUN (see below) |

The SSH session to node-services dropped during the publish step (exit 255). The fork kept running and
the publish finished at 11:29 UTC, but the fork was gone by the time the remaining checks could start,
so the read-back and the second-run check did not run. The count, status and gas above come from the
receipts forge saved (`chain/broadcast/DeWebPublish.s.sol/196/run-latest.json` on the host), totalled
in `deweb-final/deweb-final-gas.json`. Both missing checks run in the rehearsal of the final build.

## What this means for the live publish

- Forge asks for 0.057289 OKB in the wallet before it sends, and spent 0.040686 on the fork.
- After the redeploy the deployer holds about 0.0234 OKB, so it needs about 0.034 OKB more before the
  publish. At 84.11 USDT per OKB (OKX OKB-USDT ticker, 10:26 UTC 2026-11-27) the publish costs about
  3.42 USDT.

Evidence: `deweb-final/run.log` (the run up to the drop), `deweb-final/deweb-final-simulate.log`,
`deweb-final/deweb-final-gas.json`.

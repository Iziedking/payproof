# P6: rehearsal of the final DeWEB publish (2026-11-28, SIMULATION)

Task `p6-deweb-final-dryrun` on node-services, `scripts/p6/deweb-final-dryrun.sh`, anvil 1.8.6 fork of
X Layer at block 77,091,229 (after the live redeploy, round 1, the three claims and the disproof).
The deployer was impersonated on the fork only and its balance raised there only. Nothing was sent
to the live chain.

What was published on the fork: the final site from `scripts/p6/site-build.sh` (task `p6-site-build`
on host-service, 2026-11-28), the landing at the root and the app under `app/`, with the self-hosted
fonts, the new SplitVault and Listings addresses in the app and the new round on the landing. This is
the same build as `chain/site` (manifest SHA-256 `afc6ae5e1e1f3b08776465034e5185af3de28d8a6e72514a1905187709ae1ed5`,
root `index.html` `464a933cd3831fbad0b9dfcbda39f813eebf22166c0aba10e582349bb4f62bb9`).

The P5 script (`scripts/p5/deweb-update-dryrun.sh`) prepares `chain/site` from `app/dist`, the app
alone, so it is not used here. On 2026-11-27 a first rehearsal of an earlier candidate lost its SSH
session during the publish step and its read-back did not run; the script now runs detached on the
host, and this run lost its SSH session too but finished and passed every check.

## Results

| Check | Result |
| --- | --- |
| The committed copy of the live site (`chain/site.live`) reads back from the fork byte for byte | passed |
| New site | 334 files, 331 new or changed, 8,672,046 bytes, 626 chunks of 24,000 bytes |
| Cost estimate printed with the owner's command | 0.039949 OKB at 20,000,001 wei |
| Simulation without `--broadcast` | nonce unchanged (558); forge estimated 2,864,838,056 gas and asks for 0.057297 OKB up front |
| Publish with `--broadcast` | 626 transactions (626 expected), nonces 558 to 1,183, blocks 77,091,229 to 77,091,855, 2,336 s |
| Gas used | 2,034,487,972 in all; the largest single transaction 5,537,164 |
| OKB spent at 20,000,001 wei | 0.040690 |
| Every file reads back byte for byte after the publish | passed, 334 of 334; the name `9.2.425.tape` and the container are live |
| A second run with `--broadcast` sends nothing | passed, nonce stays 1,184 |

## What this means for the live publish

- The deployer holds 0.023424 OKB. Forge asks for 0.057297 OKB before it sends, so the deployer
  needs 0.033873 OKB more; 0.035 OKB leaves a small margin.
- The publish spends about 0.040690 OKB, about 3.42 USDT at 84.11 USDT per OKB (OKX OKB-USDT
  ticker, 10:26 UTC 2026-11-27). The deployer keeps about 0.0177 OKB after it.

Evidence: `deweb-final/deweb-final-run.log`, `deweb-final/deweb-final-simulate.log`,
`deweb-final/deweb-final-gas.json`, `deweb-final/deweb-final-summary.json`,
`deweb-final/deweb-final-landed.json`.

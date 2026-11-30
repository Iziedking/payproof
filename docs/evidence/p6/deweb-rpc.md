# P6: the RPC update on DeWEB

## The fault

The full walk on 30 Nov 2026 found that the app asked xlayerrpc.okx.com first and
waited up to 20 s before it tried rpc.xlayer.tech. That day each RPC failed from
the owner's network at a different time. When the first one failed:

- a first-time Check my pay waited about 40 s while it loaded the circuits;
- Check my payout stayed on "Reading X Layer…" for over 40 s.

## The fix

`app/src/chain/rpc.ts` sends each JSON-RPC request to both RPCs at once. The
first usable reply wins, and the other request is cancelled.

- A revert is the chain's answer, so it ends the race.
- Other errors, such as a rate limit, only rule out that RPC.
- Netlists stay hash-checked (`read.ts`), so a wrong reply cannot change an
  answer.
- The viem client uses the race first. The two plain per-RPC transports stay
  behind it as a last resort.

`rpc.test.ts` adds 6 tests. The app check on node-services (task
p3-app-check: tsc, 37 tests, build) passed.

## Before publishing

A preview of the build was served from node-services and opened in a browser.
xlayerrpc.okx.com was made to hang inside the page:

| Page | Before | After |
| --- | --- | --- |
| Check my payout, holder 0x6E0A… | over 40 s | 2.0 s |
| Check my pay, first visit, ¥36,001 | about 40 s to load circuits | answer 0.5 s after Check |

Splits, Engines, listing 1 and the missing listing 2 read as before.

## Rehearsal (node-services, task p6-deweb-rpc-dryrun)

The rehearsal ran on a copy of X Layer with the live balance.

- 93 transactions, 307,772,266 gas, 0.006155 OKB.
- 334 of 334 files read back.
- A second run sent nothing.

Files: `deweb-rpc/dryrun-summary.json`, `dryrun-gas.json`, `dryrun-landed.json`,
`dryrun-run.log`.

## Live update

The owner ran `DeWebPublish.s.sol run(9,12) --broadcast`.

| Measure | Rehearsal | Live |
| --- | --- | --- |
| Transactions | 93 | 93, all status 1 |
| Calls | | 54 putFile, 39 appendChunk |
| Nonces | 1279 to 1371 | 1279 to 1371 |
| Gas used | 307,772,266 | 307,772,266 |
| Spent | 0.006155445627772266 OKB | 0.006155445627772266 OKB |

- Blocks 77,268,271 to 77,268,545.
- First tx `0x50f13855a7622cf4ca9134a3d7744e067d0ff635c5fdf2b4283dbe844e7e69a7`.
- Last tx `0x1c661e47636a24937207b643a3b6ef17a0f52d31a3cdaec5da0db1f89f5df0c0`.
- The deployer balance went from 0.048617 to 0.042461 OKB.

File: `deweb-rpc/live-broadcast.json`.

## Read back from the chain (task p2-deweb-live-landed)

At block 77,268,934, all 334 files of container
`0x2b6CEdC361719B551d1410F9fa25d90719770Adf` match the build. Bytes, sha256 and
content type all agree, and the site is live.

The first attempt failed on an SSH drop (exit 255) and was run again.

File: `deweb-rpc/live-landed.json`.

## Walk on the gateway (https://9-2-425.tapekit.org/)

The gateway serves the new main script, index-DHBmyXUv.js.

With xlayerrpc.okx.com made to hang:
- Check my payout loaded in 2.5 s.
- A first-visit Check my pay answered ¥32,610.90.

Without the simulation:
- Splits, Engines, listing 2 and Proofs read correctly.

From this PC at the time, rpc.xlayer.tech failed its TLS check
(ERR_CERT_AUTHORITY_INVALID). The app used the other RPC without waiting. The
only sign is console errors from the failed requests.

## Not checked yet

The mirror (payproof.kingizie.tech) changes only after the owner pushes and the
Publish site workflow runs.

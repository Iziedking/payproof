# P6: the wording-fix update on DeWEB

The walk on 29 Nov 2026 found wording and counting faults in the live site. They
were fixed in the app (commit "fix(site): correct landing wording, proof counts
and saved checks"), rebuilt on host-service, rehearsed on a copy of X Layer, and
then published to the existing DeWEB container by the owner on 30 Nov 2026.

## What changed in the site

- Landing: the China rule line now says the announcement was read from gov.cn on
  21 Nov 2026 and is not yet reviewed by a tax professional. It used to say the
  official text was not yet checked.
- Landing FAQ: it no longer says "two listed engines". Both engines are
  simulated, and only engine B is listed.
- Proofs page and rule rows: a fact counts as proved only when two tools proved
  it. A fact one tool proved is shown apart, as the on-chain attestation records
  it as undecided.
- Nigeria card: it says "yearly pay", which matches the form.
- Saved checks: each saved row on the profile page has a Remove button.

## Rehearsal (node-services, task p6-deweb-fix-dryrun)

On a copy of X Layer, with the live balance:

| Measure | Value |
| --- | --- |
| Transactions | 95 of 95 expected |
| Gas used | 317,880,670 |
| Cost at 20,000,001 wei | 0.006358 OKB |
| Read back | 334 of 334 files |

Files: `deweb-fix/dryrun-summary.json`, `dryrun-gas.json`, `dryrun-landed.json`,
`dryrun-run.log`.

## Live update

The owner ran `DeWebPublish.s.sol run(9,12) --broadcast` from the deployer
`0x5c807eA36fC11a72192d83ecff2b3D4746767612`.

| Measure | Rehearsal | Live |
| --- | --- | --- |
| Transactions | 95 | 95, all status 1 |
| Calls | | 56 putFile, 39 appendChunk |
| Nonces | 1184 to 1278 | 1184 to 1278 |
| Gas used | 317,880,670 | 317,880,670 |
| Spent | 0.006357613717880670 OKB | 0.006357613717880670 OKB |

- Blocks 77,259,156 to 77,259,422.
- First tx `0xc3e5de36b9ae663fb90f37711c9e4b1e557c83c262cddaeedcd3af8195fe8f76`.
- Last tx (root index.html) `0x2ce473ee83459ba2c5e4def607d75d5237da49ee6e3461c30994dee08021c5c2`.
- The deployer balance went from 0.054975 to 0.048617 OKB. The difference is the
  gas above to the wei.

File: `deweb-fix/live-broadcast.json`.

## Read back from the chain (node-services, task p2-deweb-live-landed)

At block 77,259,446 all 334 files of container
`0x2b6CEdC361719B551d1410F9fa25d90719770Adf` (8,674,745 bytes) match the local
build: same bytes, same sha256, right content type. The container is opened and
live, and 9.2.425.tape points at it.

File: `deweb-fix/live-landed.json`.

## Walk on the gateway (https://9-2-425.tapekit.org/)

Guest, desktop, 30 Nov 2026:

- Landing shows the new China line and FAQ text. "official text not yet checked"
  and "two listed engines" no longer appear.
- Proofs: "11 proved by two tools · 1 by one tool · 2 fail · 1 not decided".
- Rules list: China 2 of 3, Nigeria 2 of 5, Pool split 7 of 7 proved by two
  tools.
- The Nigeria card is titled "Nigeria · yearly pay".

## The mirror (https://payproof.kingizie.tech)

The owner pushed after the read-back. The Publish site run 46386777439 for
commit 9464c7d passed its build, deploy and check jobs. The check job compares
`chain/site` with the chain.

Walk on 30 Nov 2026:

- index.html (sha256 starts 411c613c), app/index.html (32c9d1c4) and the main
  script index-DESCt8rj.js match `chain/site`.
- The landing, Rules, Proofs and the Nigeria card read the same as on the
  gateway.
- Signed in, the profile page shows a Remove button on the saved Nigeria check
  from 29 Nov. It was not clicked, so that saved check is kept.

## Not checked yet

- Pressing Remove. The button is there and wired to `remove()` in
  `app/src/saved.ts`, but no saved check was deleted to try it.

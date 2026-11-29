# P6: the final DeWEB publish, live (2026-11-28 and 2026-11-29)

The owner published the final site (landing at the root, app under `app/`) to the DeWEB container of
circuit 9, `0x2b6CEdC361719B551d1410F9fa25d90719770Adf`, name `9.2.425.tape`, gateway
<https://9-2-425.tapekit.org/>. The command was `chain/script/DeWebPublish.s.sol` `run(9,12)` from
the owner's PC with `--account payproof-deployer`. The owner signed every transaction. The build is
the one rehearsed in `deweb-final.md`: manifest SHA-256
`afc6ae5e1e1f3b08776465034e5185af3de28d8a6e72514a1905187709ae1ed5`, 334 files.

## It ran in two parts

| | Part 1 (2026-11-28) | Part 2 (2026-11-29) | Both |
| --- | --- | --- | --- |
| Transactions | 441, all status 1 | 185, all status 1 | 626 (626 planned) |
| Nonces | 558 to 998 | 999 to 1,183 | 558 to 1,183 |
| Blocks | 77,117,470 to 77,118,745 | 77,160,656 to 77,161,162 | |
| Gas used | 1,168,741,804 | 865,746,168 | 2,034,487,972 |
| OKB spent at 20,000,001 wei | 0.023374837248741804 | 0.017314924225746168 | 0.040689761474487972 |

Part 1 stopped with "insufficient funds" because the broadcast was started before the top-up
arrived. The deployer then held 0.0000495 OKB at nonce 999. After the top-up the same command was
run again. The script reads how many chunks of each file are already on chain: it skipped
finished files, went on with files that were partly written, and wrote the root `index.html` last
(nonce 1,183, tx `0x4ff5b92857163dce31cecc68fb46c4ee53bf091f5a077beabdeece8c3cf847f1`). Until that
last transaction, the gateway served the old P5 app.

## Measured against the rehearsal

| | Rehearsal on a fork (`deweb-final.md`) | Live |
| --- | --- | --- |
| Transactions | 626 | 626 |
| Gas used | 2,034,487,972 | 2,034,487,972 |
| OKB spent | 0.040689761474487972 | 0.040689761474487972 |

The live figures match the rehearsal exactly. Forge's simulation on the owner's PC also matched it
(2,864,838,056 gas estimated, 0.057297 OKB asked up front).

After the publish the deployer holds 0.054974538681075618 OKB at nonce 1,184 (read 2026-11-29).
The top-ups after the rehearsal, worked out from the balances, add up to 0.07224 OKB, more than the
0.035 OKB asked for.

## Read back from the live chain

Task `p2-deweb-live-landed` on node-services, public RPC `https://xlayerrpc.okx.com`, block
77,195,065:

- 334 of 334 files read back byte for byte, with the declared SHA-256 and the content type of the
  manifest. That is 8,673,834 bytes in 629 chunks.
- The container is opened, `9.2.425.tape` is live and the container is live.

The first read-back, at block 77,194,708, failed one file: `media/payproof-film.mp4` (2,964,615
bytes, 124 chunks, correct declared SHA-256). A single `read(address,string)` of that file reverts
on both public RPCs, `xlayerrpc.okx.com` and `rpc.xlayer.tech`, because of their `eth_call` limit.
On the fork with no such limit it read back. The gateway itself does not use one `read` for large
files. It reads them in 96 KB pieces with `readRange(address,string,uint256,uint256)`
(`.tape/kernel/config.js`, `LIMITS.rangeBytes`). `scripts/p2/deweb-plan.mts` now does the same for
any file over 96 KB. With that change all 334 files, the film included, matched.

Evidence: `deweb-live/live-part1-receipts.json`, `deweb-live/live-part2-receipts.json`,
`deweb-live/live-landed.json`.

## The mirror (2026-11-29)

The push of commits 34a3a1c and 42f8658 ran the "Publish site" workflow, run 46276303252, and it
passed:

- "Check chain/site against X Layer": the committed `chain/site` matched the live container. This
  run read the film in ranges, as above.
- The deploy to <https://iziedking.github.io/payproof/> succeeded.
- "Check the mirror serves the files on X Layer" passed: every file the mirror serves matches the
  chain.

A spot check by hand gave the same SHA-256 on the mirror and in `chain/site` for `index.html`
(`464a933c…`) and `app/index.html` (`1d05fa9f…`). The film is served whole: 2,964,615 bytes,
HTTP 200.

## The custom domain (2026-11-29)

<https://payproof.kingizie.tech/> is a CNAME to `iziedking.github.io` and is set as the custom
domain of the mirror. It does not point at the DeWEB gateway: the gateway (`sw.js`) works out the
on-chain name from a hostname of the form `9-2-425.<gateway domain>`, so another hostname cannot
reach `9.2.425.tape` there.

Checked by hand after the certificate was issued. Over HTTPS, `index.html` (`464a933c…`) and
`app/index.html` (`1d05fa9f…`) give the same SHA-256 as `chain/site`. The film is served whole:
2,964,615 bytes, HTTP 200. In Chrome the landing and the app load with no console errors. The old
address `https://iziedking.github.io/payproof/` answers with a 301 to the domain.

## Gateway walk, guest (2026-11-29, Chrome, desktop width)

- `/`: the landing loads from the chain. The hero, the "Check my pay" sample and the links show.
  The page has no "not live yet" or "not built yet" text, and no sideways scroll.
- `/app/`: Check my pay, China year-end bonus. A bonus of ¥36,001 with ¥3,390.10 tax shown returns
  "You keep ¥32,610.90", "Matches the rule", with the trap warning, all read from the circuit on
  X Layer.
- `/app/#/proofs`: the Proofs page lists results by circuit and block.
- `/app/#/splits`: Split 1 (split-v1) with round 1 open, snapshot block 77,045,853, paid out 0.04.
- The landing film points to `media/payproof-film.mp4` on the gateway.

## Signed-in and phone walks (2026-11-29)

- Gateway: the owner signed in with Privy at `https://9-2-425.tapekit.org/app/` and reports that it
  works.
- Domain: the owner signed in at `https://payproof.kingizie.tech/app/`. The profile page loads.
- Phone width: the owner reports that the walk is done.

## Full walk on the domain, signed in (2026-11-29, the owner's Chrome, desktop width)

These worked:

- Landing: the film plays (34 s, 1920x1080, muted loop) and the top-bar links jump to their
  sections. The sample's split figures (snapshot block 77,048,853, 0.34 USDT0 for 40 of 100
  shares, fee 0.10) and its disproof block (77,090,967) match the chain.
- Rules, and the China rule page.
- Proofs: 12 hold, 2 fail, 1 not decided.
- Engines: listing 1 on Listings `0x2131…199f`. On its hunt page a bonus of ¥0.17 gives rule tax
  ¥0.00 and engine tax ¥0.01.
- Splits: vault `0x17C6…3aB5`, round 1 open until 2026-12-04, 0.84 paid out.
- Check my payout for h1: 40 of 100 shares, the rule gives 0.34, 0.34 received.
- Check my pay, Nigeria: ₦6,000,000 a year gives ₦870,000 tax, that is ₦330,000 on the 15% band
  plus ₦540,000 on the 18% band.
- Saving a check, then the saved list on the profile.
- The 中文 switch.
- No console errors.

Wording points found, none of them wrong figures. They need a new site build and another DeWEB
publish, so they are left as they are:

- The landing sample says "official text not yet checked" for the China rule. The rule page says
  the text was read from gov.cn on 21 Nov 2026.
- The landing FAQ says "the two listed engines are simulated". Only engine B is listed on
  Listings; engine A is a simulated circuit that was never listed.
- The Proofs page counts `more-pay-more-tax` (Nigeria, proved by Bitwuzla only) among the 12 that
  hold, and the Nigeria rule card says 3 of 5 proved. On chain it is attested as undecided, by the
  rule in `docs/evidence/p4/mainnet-round.md` that a fact proved by one tool is attested as
  undecided. Its row on the Proofs page does say "proved by one tool".
- The Nigeria rule card on Check my pay says "monthly pay", but the form asks for gross pay for
  the year.
- A saved check cannot be removed from the profile.
- The plain `http://payproof.kingizie.tech/` root returned a cached 404 from GitHub's CDN
  (`X-Cache: HIT`, age about 23 minutes) after HTTPS was enforced. Other `http://` paths redirect
  to `https://`. Re-running the Publish site workflow should clear it.

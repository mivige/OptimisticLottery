# Echidna results

| Path | Content |
|---|---|
| `before.txt` | Run on the original `OptLottery.sol` |
| `after.txt` | Final run on the fully fixed contract (Part 1) |
| `part2.txt` | Final run on the payment-enabled contract, `OptLotteryPayable.sol` (Part 2) |
| `issues/issue-<n>.txt` | Intermediate run on the branch of GitHub issue `#<n>`, after its fix |

Each intermediate run is done on its issue branch, with a clean corpus:

```bash
rm -rf echidna-corpus
echidna test/OptLotteryHarness.sol --contract OptLotteryHarness --config echidna.yaml --format text | tee test/results/issues/issue-<n>.txt
grep -E ': (passing|failed)' test/results/issues/issue-<n>.txt
```

The Part 2 run uses its own harness and config:

```bash
rm -rf echidna-corpus-payable
echidna test/OptLotteryPayableHarness.sol --contract OptLotteryPayableHarness --config echidna-payable.yaml --format text --test-limit 1000000 | tee test/results/part2.txt
grep -E ': (passing|failed)' test/results/part2.txt
```

## GitHub issues

| # | Title | Tests it should make pass |
|---|---|---|
| 1 | Fix the phase time windows | `prop_commitOnlyInCommitPhase`, `prop_revealOnlyInRevealPhase`, `prop_complainOnlyInComplainPhase`, `prop_resolveOnlyInResolvePhase`, `prop_endOnlyAfterEndTime` |
| 2 | Prevent repeated participation and copied commitments | `prop_noDoubleCommit`, `prop_noDoubleReveal`, `prop_revealRequiresCommit`, `prop_noCopiedCommitment`, `inv_noDuplicateParticipants` |
| 3 | Fix the complaint logic | `prop_honestNotRecorded`, `prop_nonRevealerNotRecorded`, `prop_noDoubleComplaint` |
| 4 | Fix `resolve` for players without a complaint | `prop_resolveOnlyIfComplained` |
| 5 | Fix `endLottery` | `prop_noWinnerWithPendingComplaints`, `act_endLottery`, `inv_winnerIsCorrect`, `inv_revealedAreCommitted`, `inv_timesMatchPhase`, `inv_idleStateIsClean` |
| 6 | Re-run Echidna on the fixed contract | all 28 tests |
| 7 | Part 2: payment-enabled lottery | – |
| 8 | Part 2: Echidna properties for payments | – |
| 9 | Decide the open questions for Part 2 | – |
| 10 | Prepare the submission | – |

The harness setup and the run on the original contract (`before.txt`) were done before these issues were opened.

Note: the commit that fixed #2 (`72173c8`) says "#4" in its message, because it was written with an older numbering.

Because each issue branch fixes only part of the contract, an intermediate run still shows the failures of the other issues. Only the tests listed for that issue are expected to change from `failed` to `passing`.

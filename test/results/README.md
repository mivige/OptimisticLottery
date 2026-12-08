# Echidna results

| Path | Content |
|---|---|
| `before.txt` | Run on the original `OptLottery.sol` |
| `after.txt` | Final run on the fully fixed contract (Part 1) |
| `issues/issue-<n>.txt` | Intermediate run on the branch of GitHub issue `#<n>`, after its fix |

Each intermediate run is done on its issue branch, with a clean corpus:

```bash
rm -rf echidna-corpus
echidna test/OptLotteryHarness.sol --contract OptLotteryHarness --config echidna.yaml --format text | tee test/results/issues/issue-<n>.txt
grep -E ': (passing|failed)' test/results/issues/issue-<n>.txt
```

## GitHub issues

| # | Title | Tests it should make pass |
|---|---|---|
| 1 | Set up the Echidna harness for Part 1 | – |
| 2 | Run Echidna on the original contract | – |
| 3 | Fix the phase time windows | `prop_commitOnlyInCommitPhase`, `prop_revealOnlyInRevealPhase`, `prop_complainOnlyInComplainPhase`, `prop_resolveOnlyInResolvePhase`, `prop_endOnlyAfterEndTime` |
| 4 | Prevent repeated participation and copied commitments | `prop_noDoubleCommit`, `prop_noDoubleReveal`, `prop_revealRequiresCommit`, `prop_noCopiedCommitment`, `inv_noDuplicateParticipants` |
| 5 | Fix the complaint logic | `prop_honestNotRecorded`, `prop_nonRevealerNotRecorded`, `prop_noDoubleComplaint` |
| 6 | Fix `resolve` for players without a complaint | `prop_resolveOnlyIfComplained` |
| 7 | Fix `endLottery` | `prop_noWinnerWithPendingComplaints`, `act_endLottery`, `inv_winnerIsCorrect`, `inv_revealedAreCommitted`, `inv_timesMatchPhase`, `inv_idleStateIsClean` |
| 8 | Re-run Echidna on the fixed contract | all 28 tests |
| 9 | Part 2: payment-enabled lottery | – |
| 10 | Part 2: Echidna properties for payments | – |
| 11 | Decide the open questions for Part 2 | – |
| 12 | Prepare the submission | – |

Because each issue branch fixes only part of the contract, an intermediate run still shows the failures of the other issues. Only the tests listed for that issue are expected to change from `failed` to `passing`.

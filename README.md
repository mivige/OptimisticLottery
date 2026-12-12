# Optimistic Lottery

A lottery smart contract in Solidity, based on a **commit-reveal-complain** protocol. We tested it with [Echidna](https://github.com/crytic/echidna) property-based fuzzing, fixed the defects the fuzzer found, and then extended it with payments.

> ⚠️ University project for the course *Security in Software Applications* (2026/2027). This is an academic exercise. The contracts have not been audited and are not meant to handle real money.

## The protocol

1. **Commit:** each player sends `c = keccak256(x)` for a secret random 256-bit `x`.
2. **Reveal:** each player sends `x`. The contract is *optimistic*: it stores the value without checking it.
3. **Complain:** anyone can call `complain(player)`. The contract checks whether `keccak256(x) != c` and, if so, records a complaint.
4. **Resolve:** players with a complaint against them can send the correct opening.
5. **End:** the winner is `(x1 + … + xn) % n`.

The commitment hides `x` until the reveal phase, so nobody can choose their value after seeing the others'.

## Part 1: finding and fixing the bugs

### The harness
Random commitments and openings almost never match, so the harness works as a wrapper. It takes a fuzzed `x`, commits `keccak256(abi.encode(x))`, and remembers `x` so it can reveal it later, either correctly or with a wrong value. Three proxy contracts act as players, so the lottery sees different addresses.

The harness keeps its own model of how the protocol should behave and compares the contract against it, in Echidna's assertion mode. It has three kinds of tests:

- `act_*`: valid steps, which must succeed
- `prop_*`: pre- and post-conditions, where invalid calls must revert or change nothing
- `inv_*`: invariants, checked between any two steps

### Bugs found
| # | Where | Defect |
|---|---|---|
| 1 | `complain` | The `if` body was empty, so every complaint was recorded, even against a correct opening |
| 2 | `complain` | The same player could be complained about several times, and so could addresses that never revealed |
| 3 | `commit` | A player could commit again and overwrite their commitment |
| 4 | `reveal` | Anyone could reveal without committing, or reveal twice and appear twice in the draw |
| 5 | `resolve` | Players without a complaint could call it and decrease the complaint counter |
| 6 | `endLottery` | A winner was chosen even with unresolved complaints |
| 7 | `endLottery` | Division by zero if nobody revealed, and one huge reveal could overflow the sum and block the lottery forever |
| 8 | `endLottery` | The state was only partly reset, so the next lottery reused old players |
| 9 | All phases | Phases had no end time, and before the lottery started they were all open at once |
| 10 | `commit` | A player could copy another player's commitment and reveal their `x` once it was public |

Each fix is a few `require`s or assignments. We made them one GitHub issue at a time, so the commit history shows each change on its own.

### Results
| Run | Contract | Calls | Passing | Failing |
|---|---|---|---|---|
| `test/results/before.txt` | original | 500,000 | 8 | 20 |
| `test/results/after.txt` | fixed | 1,000,000 | 28 | 0 |

## Part 2: payments

`OptLotteryPayable.sol` adds the payments:

- **Fee:** joining costs exactly 0.1 ETH.
- **Complaint reimbursement:** a valid complaint pays the complainer 0.01 ETH plus the estimated gas cost, `(gasStart − gasleft() + 21000 + overhead) · tx.gasprice`. The money comes out of the cheater's stake, and is capped at 0.1 ETH so other players' money is never used.
- **Exclusion:** players with an unresolved complaint, or who never revealed, are excluded from the draw. Their remaining stake stays in the pot. This way a cheater can't block the lottery by never resolving.
- **Prize:** the winner receives `0.1 · n` minus the reimbursements, and collects it with `withdraw()`, so a winner that can't receive ETH can't block the lottery.
- **Carry-over:** if every player is excluded, the pot carries over to the next lottery.

The Part 2 harness reruns the Part 1 tests on the payable contract and adds eight payment properties: the exact fee, reimbursements, `withdraw`, and the pot, prizes and contract balance. Echidna uses random gas prices, so the gas refund and the cap are tested too. The test players also try reentrancy attacks.

| Run | Calls | Passing | Failing |
|---|---|---|---|
| `test/results/part2.txt` | 1,000,000 | 36 | 0 |

To check that these tests can actually fail, we broke the contract on purpose in nine ways (for example no cap, no exclusion, or reentrancy in `withdraw`). Each time, at least one test failed.

**Known limitation:** a cheater can complain about themselves from a second address, recover 0.01 ETH, then resolve and stay in the draw.

## Repository structure

| Path | Content |
|---|---|
| `OptLottery.sol` | Part 1: the lottery, with our fixes |
| `OptLotteryPayable.sol` | Part 2: the payment-enabled version |
| `test/OptLotteryHarness.sol` | Echidna harness for Part 1 (28 tests) |
| `test/OptLotteryPayableHarness.sol` | Echidna harness for Part 2 (36 tests) |
| `echidna.yaml`, `echidna-payable.yaml` | Echidna configurations |
| `test/results/` | Echidna logs: before and after the fixes, intermediate runs, Part 2 |
| `PROJECT_NOTES.md` | Our analysis, the bugs we found and the design decisions |

## Running the tests

Requirements: [Echidna](https://github.com/crytic/echidna/releases), [crytic-compile](https://github.com/crytic/crytic-compile) and solc 0.8.22 (for example through [solc-select](https://github.com/crytic/solc-select)). On Windows, use WSL.

```bash
# Part 1
echidna test/OptLotteryHarness.sol --contract OptLotteryHarness --config echidna.yaml --format text

# Part 2
echidna test/OptLotteryPayableHarness.sol --contract OptLotteryPayableHarness --config echidna-payable.yaml --format text
```

Each run takes a few minutes. For more confidence, add `--test-limit 1000000`.

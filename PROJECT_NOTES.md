# Optimistic Lottery - Project Notes

## 1. What the project asks

We get a buggy Solidity contract, `OptLottery.sol`, that runs a lottery with a **commit, reveal, complain** protocol:

1. **Commit:** each player sends `c = keccak256(x)` for a secret random 256-bit `x`.
2. **Reveal:** each player sends `x`. The contract stores it **without checking it** (it is "optimistic").
3. **Complain:** anyone can call `complain(usr)`. If `keccak256(x_usr) != c_usr`, the player goes on the complaint list and `compCount` increases.
4. **Resolve:** players on the complaint list can send the correct opening.
5. **End:** if all complaints are resolved, the winner is `revealed[(x1 + … + xn) % n]`.

We must use **Echidna** (property-based fuzzing) for testing. We can edit the code in Remix IDE or locally.

### Part 1: properties and bug fixing
- We write an **Echidna harness**: a wrapper contract that takes a fuzzed `x`, computes `keccak256(abi.encode(x))`, and commits it. This lets the fuzzer produce valid reveals. The harness must also send **wrong openings** on purpose.
- We define **pre-conditions, invariants and post-conditions**. They must cover at least:
  - the same address cannot participate twice
  - incorrect openings are caught by a complaint
  - no winner can be chosen while complaints are unresolved
  - any other vulnerability we find
- We run Echidna on the original contract and take **screenshots of the failures**.
- For each counterexample, we explain the defect and fix the contract.
- We run Echidna again and take **screenshots of the passing run**.

### Part 2: payments
- Committing costs **0.1 ETH**.
- A valid complaint pays the complainer **0.01 ETH plus the gas they spent** on `complain`, charged to the cheater.
- At the end, the winner receives the lottery fees.
- We write Echidna properties for this version too. Only screenshots of the final run are needed.

### What we submit (Google Classroom)
- The Echidna properties
- The corrected contract(s), **with all comments removed**
- Screenshots: before and after the fixes for Part 1, final run only for Part 2

There will be an in-person discussion about our properties and fixes, so **both of us need to understand all of the code**.

## 2. Bugs we found by reading `OptLottery.sol`

Each bug below should get an Echidna property that catches it.

| # | Where | Defect |
|---|---|---|
| 1 | `complain` | The `if` body is empty (`{}`), so **every complaint is recorded**, even against a correct opening. |
| 2 | `complain` | The same user can be complained about several times (this inflates `compCount`), and so can addresses that never played. |
| 3 | `commit` | Repeated commits are allowed, so a player can **overwrite their commitment**. There is no `startTime != 0` check and no `< revealTime` deadline. |
| 4 | `reveal` | No check that the caller committed. No check that they have not revealed already, so the same address is **pushed into `revealed` several times**, which biases the winner. No `< complainTime` deadline. |
| 5 | `resolve` | Does not check `complaints[msg.sender]`, so `compCount--` can underflow or cancel someone else's complaint. No deadline. |
| 6 | `endLottery` | **Does not require `compCount == 0`.** |
| 7 | `endLottery` | Divides by zero when nobody revealed. The sum `total` can overflow and revert, so one player revealing `2^256-1` blocks the lottery forever (DoS). |
| 8 | `endLottery` | Resets state only partly (`complainTime`, `resolveTime`, the mappings, `revealed` and `compCount` keep their values). Because it sets `endTime = 0`, it can be called again at any time. |
| 9 | Phases | Before `startLottery()` every timestamp is 0, so **all phases are open at once**. Phases only check when they start, not when they end, so they overlap. |
| 10 | `commit` | A player can submit a commitment that another player already used, then reveal the same `x` once it is public. Their contribution then depends on someone else's instead of being independent. |

## 3. How we plan to solve it

### Part 1
- We fix the phase checks so each phase is open only inside its own window (`start <= now < next phase`), and only after `startLottery()`.
- We track participation explicitly (e.g. `hasCommitted`, `hasRevealed`) so each address commits once and reveals once.
- `complain` records a complaint only if the opening is wrong, only once per user, and only for users who revealed.
- `resolve` works only for users who have a complaint against them.
- `endLottery` requires all complaints to be resolved (see the timeout below), handles the case where nobody revealed, sums the reveals without overflowing (modular arithmetic in `unchecked`), and fully resets state.
- Following the hint, we add **one property at a time**, fix what it finds, and only then add the next one.

### Part 2: our decisions

We asked the professor about these points and got no answer, so we decided ourselves (GitHub issue #9).

**1. The winner receives 0.1 · n minus the reimbursements.**
On a valid complaint, the contract pays the complainer out of the cheater's 0.1 ETH stake, which is already in the contract. So the pot shrinks, and the winner receives

```
payout = 0.1 · n − (sum of reimbursements paid to complainers)
```

We read the PDF's "0.1 · n ETH" as the gross pot before reimbursements, and we will explain this at the discussion. A cheater who later resolves the complaint stays in the draw, but the reimbursement is still charged to them.

**2. The gas refund is an estimate based on `gasleft()`.**

```
reimbursement = 0.01 ETH + (gasStart − gasleft() + 21000 + overhead) · tx.gasprice
```

`gasStart` is read at the beginning of `complain`. The 21000 is the base cost every transaction pays before any contract code runs, so `gasleft()` cannot see it. `overhead` is a fixed estimate for the calldata and for the instructions after the last `gasleft()`, including the transfer.

**3. The reimbursement is capped at 0.1 ETH.**
With a very high gas price the formula could exceed the cheater's stake. The cap makes sure a cheater never costs more than they paid, so other players' money is never used.

**4. Players with an unresolved complaint, or who never revealed, are excluded from the draw.**
This applies to players who still have a complaint against them when the resolve phase ends, and to players who commit but never reveal. What is left of their stake stays in the pot for the winner. This way nobody can block the lottery by not resolving.

There are therefore two different counts:
- **`n`, for the money:** everyone who committed, including excluded players, because they all paid 0.1 ETH.
- **`m`, for the draw:** only the players who are not excluded. The winner's index is `(x1 + … + xm) % m`, summing only their values.

**5. If every player is excluded (`m = 0`), the pot carries over to the next lottery.**
There is nobody to pay, so `winner` is `address(0)` and the ETH stays in the contract. The next winner receives it on top of their own pot:

```
payout = carried over + 0.1 · n − (sum of reimbursements paid to complainers)
```

`carried over` is 0 unless the previous lottery had no winner. We preferred this to refunding everyone, because a refund needs a loop of transfers, and one address that rejects ETH could block it.

**Properties we plan to check:**
- `commit` reverts unless `msg.value == 0.1 ether`.
- After a valid complaint: complainer's balance ≥ balance before + 0.01 ETH.
- The reimbursement is never more than 0.1 ETH.
- Contract balance == `carried over + 0.1 · n − reimbursements paid` until the lottery ends.
- If there is a winner, they receive exactly the contract's pot, and the contract balance is 0 afterwards.
- If every player is excluded, nobody is paid and the contract balance does not change.
- Excluded players (unresolved complaint, or never revealed) are never chosen as winner.
- `endLottery` succeeds even if some complaints are unresolved.
- An invalid complaint pays nothing.

### Note on Echidna and gas prices
By default `tx.gasprice` is **0** in Echidna, so the gas refund would never be tested. In `echidna-payable.yaml` we set `maxGasprice` to 2000 gwei, so Echidna uses random gas prices. This tests both the gas refund and the 0.1 ETH cap.

The refund is an estimate, so we check a range instead of an exact amount: the complainer receives at least `0.01 ETH + 21000 · tx.gasprice` (or 0.1 ETH, if that is lower) and never more than 0.1 ETH.

## 4. How we split the work

- **Person A:** Echidna setup, the harness/wrapper, and bugs 1, 2, 5, 6 (complaint and resolve logic).
- **Person B:** bugs 3, 4, 7, 8, 9 (participation, phases, winner computation).
- **Part 2, together:** one of us writes the payable contract and the other writes its Echidna properties. Then we swap and review each other's work before the discussion.

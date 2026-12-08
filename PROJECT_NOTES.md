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

**Penalty paid from the cheater's stake.**
On a valid complaint, the contract pays the complainer `0.01 ETH + gas refund` out of the cheater's 0.1 ETH stake, which is already in the contract. So the pot shrinks, and the winner receives

```
payout = 0.1 · n − (sum of penalties paid to complainers)
```

where `n` is the number of players who committed. We read the PDF's "0.1 · n ETH" as the gross pot before penalties, and we will explain this at the discussion.

**Timeout for unresolved complaints.**
If a player still has a complaint against them when the resolve phase ends, they are **excluded** from the draw, and what is left of their stake (`0.1 − penalty`) **stays in the pot** for the winner. This way a cheater who never resolves cannot block the lottery.

**Properties we plan to check:**
- `commit` reverts unless `msg.value == 0.1 ether`.
- After a valid complaint: complainer's balance ≥ balance before + 0.01 ETH.
- Contract balance == `0.1 · n − penalties paid` until the lottery ends.
- The winner receives exactly the contract's pot, and the contract balance is 0 afterwards.
- Excluded players are never chosen as winner.
- An invalid complaint pays nothing.

### Note on Echidna and gas prices
Under Echidna, `tx.gasprice` is usually **0**, so in our tests the gas-refund part of the compensation will be 0 and only the 0.01 ETH will move. We write our properties so they hold whatever the gas price is (using `≥ 0.01 ETH` instead of an exact amount that includes gas).

## 4. Open questions

1. **How do we measure the gas refund?** A contract cannot know exactly how much gas its own transaction costs. One idea is to read `gasleft()` at the start and end of `complain`, add the fixed 21000 base cost plus an estimated overhead, and multiply by `tx.gasprice`. This is only an approximation. We have not decided yet, and we may ask the teacher what is expected.
2. **Should we cap the refund?** With a very high gas price, `0.01 ETH + gas` could be more than the cheater's 0.1 ETH stake. Should we cap the penalty at the stake?
3. **Players who commit but never reveal:** are they also excluded, with their stake going to the pot like unresolved cheaters?
4. **Does n count excluded players?** We currently define `n` as everyone who committed, i.e. the number of fees paid, but the winner index `(x1 + … + xn) % n` is computed only over the players left in the draw. We need to state this clearly.

## 5. How we split the work

- **Person A:** Echidna setup, the harness/wrapper, and bugs 1, 2, 5, 6 (complaint and resolve logic).
- **Person B:** bugs 3, 4, 7, 8, 9 (participation, phases, winner computation).
- **Part 2, together:** one of us writes the payable contract and the other writes its Echidna properties. Then we swap and review each other's work before the discussion.

# Security

Uhodl holds other people's money until a date. This file lists what we defend against, how, and how we checked that the tests would notice if a defence broke.

## Threat model

| Threat | Defence | Where |
|---|---|---|
| Take someone else's savings | The owner comes from `cur.Previous().Address()`, never from an argument; every owner action calls `assertOwner` | `uhodl.gno` |
| Get credited for coins never sent (a script or realm attaches coins to the tx but doesn't forward them) | User writes accept only `IsUserCall()`; realms pay via `DepositSent`, which credits only the measured surplus over `Held()` | `uhodl.gno`, `composable.gno` |
| Leave early without paying | `Withdraw` refuses before `UnlockAt`; `BreakEarly` keeps 10% | `uhodl.gno` |
| Withdraw twice | Status is set before payment; closed goals refuse every action | `uhodl.gno` |
| Drain the pool through rounding | Bonuses run from a rounded-up start (`debtFor`) to a rounded-down end (`owedFor`), so total claims ≤ coins assigned; remainders stay in the pool | `pool.gno` |
| Plans that promise more than exists | A plan's return is reserved from the funded pool at deposit; if it can't be covered the deposit is refused | `plans.gno` |
| Admin rug | The admin can set rates (≤ 30%, new deposits only), pause new plans and withdraw only **unpromised** reward coins; never savings or reserved returns. The admin is hardcoded because on mainnet `init` runs in the approver's tx | `plans.gno` |
| Coins stuck forever | Only `ugnot` is accepted | `uhodl.gno` |
| Gas griefing of realms that read the credential | At most 32 active goals per saver, so `Conviction`/`LockedFor` are bounded | `proof.gno` |
| Fake commitment for a vote or a room | Credentials read live: a broken lock drops out in the same block and stays on `Record` forever | `proof.gno` |
| Page or JSON injection | Goal names are Markdown-escaped, SVG text is XML-escaped, addresses in paths are validated | `render.gno`, `svg.gno`, `json.gno` |
| Overflow | 128-bit `mulDiv`/`mulDivUp`; weights in milli-GNOT-days fit int64 for the whole GNOT supply × 10 years; target and lock length capped | `pool.gno` |

## How it's tested

- **47 tests** across Uhodl, Gift Jar, the Den and the Poll (`gno test ./realm ./giftjar ./examples/den ./examples/poll`).
- **Random play:** three seeded walks of 400 actions (goals, plans, gifts, breaks, withdrawals, extensions, reward funding, time jumps, theft attempts). After every step: coins moved = debts moved = `Held()` moved; locked, reserved and pool weight equal the sums over goals; claims ≤ pool; every Proof of HODL matches the goals; strangers are refused.
- **Replay of a found bug:** `pool_test.gno` replays the exact sequence (found by searching small cases) where rounding both ends down let two savers be owed 1 ugnot more than the pool held.

## Mutation testing: 31 of 31 planted bugs caught

We planted each bug below on its own, ran the full suite, and checked that at least one test fails. Reproduce with `python3 tools/mutate.py` (mutants in `tools/mutants.py`, one-line changes each).

| # | File | Planted bug | Result |
|---|---|---|---|
| 1 | `uhodl.gno` | accept calls from realms/scripts (phantom OriginSend) | caught |
| 2 | `uhodl.gno` | anyone can withdraw or break any goal | caught |
| 3 | `uhodl.gno` | withdraw before the unlock date | caught |
| 4 | `uhodl.gno` | break early after unlock (pay penalty wrongly / skip) | caught |
| 5 | `uhodl.gno` | penalty 1% instead of 10% | caught |
| 6 | `uhodl.gno` | penalty kept but never shared | caught |
| 7 | `uhodl.gno` | pays 1 ugnot too much on withdraw | caught |
| 8 | `uhodl.gno` | early break refunds the penalty too | caught |
| 9 | `uhodl.gno` | accept foreign denoms | caught |
| 10 | `uhodl.gno` | no minimum deposit | caught |
| 11 | `uhodl.gno` | withdraw twice | caught |
| 12 | `uhodl.gno` | realm forgets coins it paid out | caught |
| 13 | `uhodl.gno` | broken lock missing from the record / credential | caught |
| 14 | `uhodl.gno` | kept lock stays in the credential after withdrawal | caught |
| 15 | `uhodl.gno` | extensions over-credit pool weight | caught |
| 16 | `uhodl.gno` | locks beyond the 10-year cap | caught |
| 17 | `pool.gno` | debt rounded down (bonuses can exceed the pool) | caught |
| 18 | `pool.gno` | bonus not capped by the reserve | caught |
| 19 | `pool.gno` | pool weight ignores time (back to balance-only) | caught |
| 20 | `pool.gno` | closed goals keep pool weight | caught |
| 21 | `plans.gno` | plans over-promise returns the pool can't pay | caught |
| 22 | `plans.gno` | admin withdraws reserved returns | caught |
| 23 | `plans.gno` | anyone sets plan rates | caught |
| 24 | `plans.gno` | forfeited return lost instead of refilling pool | caught |
| 25 | `composable.gno` | DepositSent credits nothing (realm payments lost) | caught |
| 26 | `composable.gno` | DepositSent credits a phantom ugnot | caught |
| 27 | `proof.gno` | LockedFor ignores the days-left requirement | caught |
| 28 | `proof.gno` | ended locks still count as conviction | caught |
| 29 | `proof.gno` | no cap on active goals (unbounded credential gas) | caught |
| 30 | `render.gno` | goal names not escaped (markdown/HTML injection) | caught |
| 31 | `json.gno` | JSON injection through the address path | caught |

Two of these (rounding the debt down; removing the bonus cap) first survived. That led to the rounding fix, the replay test and the multi-seed walk. The bonus cap is now defence in depth: it is only reachable if the rounding guarantee is broken, which the replay test catches.

## Known limits

- Conviction measures locked money × time, not people: one person can use several addresses.
- Gifts raise the recipient's conviction (it is still money the recipient cannot move).
- Not audited by a third party.

Found something? Open an issue on GitHub.

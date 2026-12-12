<p><img src="site/brand/uhodl-logo.svg" alt="Uhodl" height="72"></p>

# 🔒 Uhodl: locked savings that other realms can trust

**Lock GNOT until a date. Keep your promise and earn; break it and pay the savers who kept theirs. Every lock is also a live, public credential: Proof of HODL.**

On most chains, "how committed is this address?" needs an indexer, a snapshot or an oracle. On Gno.land any realm can import another and read its state in the same transaction, so Uhodl turns its savings locks into a credential other realms check in one line:

```go
import uhodl "gno.land/r/g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw/uhodl/v1"

if !uhodl.HasLocked(caller, 10_000_000, 30) { // ≥ 10 GNOT locked for ≥ 30 more days
	panic("lock 10 GNOT for 30 days in Uhodl first")
}
weight := uhodl.Conviction(caller) // GNOT-days still promised
```

A lock is a costly signal: the coins can't leave early without a 10% penalty, and a broken lock stays on the owner's record forever. Two example realms in this repo are built on it, and the Gift Jar pays into Uhodl from another realm.

Built for the Gnome Tavern hackathon (DoraHacks · Gno.land).

![How Uhodl fits together](docs/architecture.svg)

## Live

| | Network | Path | Deploy tx |
|---|---|---|---|
| Uhodl | mainnet `gnoland-1` | [`gno.land/r/g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw/uhodl/v1`](https://gno.land/r/g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw/uhodl/v1) | `6247b2b9…9d3bdc` (block 2235236) |
| Gift Jar | mainnet `gnoland-1` | [`gno.land/r/g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw/giftjar`](https://gno.land/r/g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw/giftjar) | `1dc28093…b89419` |
| Uhodl v4 (pre-Proof of HODL) | testnet `onyx-1` | [`…/uhodl/v4`](https://onyx.testnets.gno.land/r/g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw/uhodl/v4) | `HC+5/P8K…` (block 1605202) |

- **Web app:** https://uhodl.pages.dev (Adena wallet). It uses mainnet when the realm answers there and falls back to Onyx otherwise; `?net=testnet` forces Onyx.
- **Demo video:** https://uhodl.pages.dev/demo.mp4 (2 min, real testnet transactions)
- **Project page:** https://uhodl.pages.dev/project.html

Mainnet runs a permissioned package policy: new packages are parked until a core-team approver enables them. The mainnet links above work once the team enables the hackathon packages (announced for 14 Dec 2026). The Den and Poll examples are tested here and deployable with `deploy.sh`.

---

## The problem

Saving is hard because the money is always one tap away. Savings apps help by locking funds, but you have to trust a company to hold the money, follow its own rules and stay in business. Uhodl puts the rules in a contract: the chain enforces the lock and the penalty, and anyone can read exactly what the code does.

On-chain communities have the mirror problem. Token balances are cheap to borrow, move or fake with fresh wallets, so "holders only" rooms and token-weighted votes reward whoever shows up with a flash balance. A lock that costs 10% to break is a much better signal, and Uhodl already has one per saver.

## How saving works

1. **Create a goal** (*"Laptop: 50 GNOT, locked 90 days"*) or **start a 30, 60 or 90-day plan** with a fixed 2%, 5% or 8% return.
2. **Save** whenever you like. Consecutive days grow your 🔥 streak. Friends can **gift** into your goal, directly or from another realm.
3. **When the lock ends, withdraw** your savings, your plan return and your share of the **community pool**.
4. **Can't wait? Break the lock early.** You get 90% back. The 10% and any pool bonus you had earned go to the savers who kept their locks (or, for plans, back into the reward pool).

### The community pool pays conviction, not just size

Penalties are shared by **GNOT-days promised**: each deposit adds *amount × days left until unlock* to its goal's weight, and extending a lock adds *balance × extra days*. 30 GNOT locked for 90 days earns three times the share of 30 GNOT locked for 30 days. A late top-up only weighs the days it actually promises. The same unit, GNOT-days, is what other realms read as `Conviction(addr)`: the savings engine and the credential reward the same thing.

```
weight(g)  += deposit × daysUntilUnlock        (and balance × extraDays on ExtendLock)
acc        += penalty × 10⁹ / totalWeight      (at every penalty)
bonus(g)    = ⌊weight × acc / 10⁹⌋ − ⌈weight × acc₀ / 10⁹⌉
```

Each bonus is measured from a rounded-*up* start to a rounded-*down* end, so the bonuses of all savers together can never exceed the coins in the pool. (Our random-play test found that rounding both ends down let claims exceed the pool by 1 ugnot; this is the fix.)

## Proof of HODL

Every function below is a plain read: any realm can call it, in any transaction, and gets the state as of that moment.

| Function | Returns |
|---|---|
| `LockedFor(addr, minDaysLeft)` | ugnot `addr` has locked in goals that stay locked at least `minDaysLeft` more days |
| `HasLocked(addr, minUgnot, minDaysLeft)` | the one-line gate |
| `Conviction(addr)` | GNOT-days still promised: Σ balance × days left. 10 GNOT for 100 days = 1,000. Falls daily; a broken lock drops out at once |
| `Record(addr)` | locks kept and broken, and the principal in each; never resets |
| `Tier(addr)`, `TierEmoji(tier)` | `bronze` ≥ 100, `silver` ≥ 1,000, `gold` ≥ 10,000, `diamond` ≥ 100,000 GNOT-days |
| `ActiveGoalIDs(addr)` | the saver's active goals |

Each saver can have at most 32 active goals, so reading a credential costs a small, bounded amount of gas.

Every saver also gets a badge page, `:proof/<address>`, drawn by the realm as an SVG, plus `:json/proof/<address>` for frontends.

### Built on it: two example realms ([`examples/`](examples/))

- **[Hodlers' Den](examples/den/den.gno):** a tavern room you can only enter with ≥ 5 GNOT locked for ≥ 30 more days. The den keeps no guest list: it asks Uhodl at the door and again on every row of its wall, so a seated member who breaks their lock shows as *🚪 left the den* in the same block, without any call to the den.
- **[Conviction polls](examples/poll/poll.gno):** anyone asks a question; votes weigh the voter's conviction in GNOT-days, read live. 10 GNOT locked for a year (3,650) outweighs 100 GNOT locked for a week (700). Lock, vote and break, and your weight is gone at once. `Close` freezes the result when the poll ends.

Each one is about 200 lines, needs no integration on Uhodl's side, and has tests that break a lock mid-flight and check the consumer reacts.

### Paying in from other realms

Realms can also pay into a goal or plan: send coins to `uhodl.Address()`, then call `uhodl.DepositSent(cross(cur), goalID)` in the same transaction. Uhodl keeps an exact count of the coins it should hold, so it credits exactly what arrived. **[Gift Jar](giftjar/)** uses this: send GNOT to a friend's goal with a note.

## Pages (gnoweb, no frontend needed)

| Path | What it shows |
|---|---|
| `/` | Totals, savings plans, Proof of HODL, latest goals |
| `:goal/<id>` | SVG lock ring (outer: saved, inner: time passed), countdown, streak, gifts, bonus, and buttons to save, extend, withdraw or break with the exact cost shown |
| `:saver/<address>` | All of a saver's goals |
| `:proof/<address>` | Proof of HODL badge, conviction, kept / broken record, and copy-paste code for your realm |
| `:json/stats`, `:json/latest`, `:json/goal/<id>`, `:json/saver/<addr>`, `:json/proof/<addr>` | JSON for frontends (ugnot, unix seconds) |

## Functions

| Function | Who | What it does |
|---|---|---|
| `CreateGoal(name, targetGnot, lockDays)` | anyone | Opens a goal; attached ugnot is saved at once |
| `StartPlan(name, days)` | anyone | 30/60/90-day plan; its return is reserved from the reward pool on deposit |
| `Deposit(id)` | anyone | Saves the attached ugnot (a gift if you're not the owner) |
| `DepositSent(id)` | another realm | Credits coins the realm just sent to `Address()` |
| `Withdraw(id)` | owner | After unlock: savings + plan return + pool bonus |
| `BreakEarly(id)` | owner | Before unlock: 90% back |
| `ExtendLock(id, extraDays)` | owner | Later, never earlier (free goals only) |
| `FundRewards()` | anyone | Adds to the reward pool |
| `SetPlanRates`, `PausePlans`, `WithdrawRewards`, `TransferAdmin` | admin | Rates capped at 30% and only for new deposits; can only withdraw unpromised rewards; can never touch savings or reserved returns |

Limits: minimum deposit 0.1 GNOT; locks 1–3,650 days; names up to 48 characters; 32 active goals per saver.

## How the money is kept safe

**Every promise is already in the realm.**
- A plan's return is reserved the moment you deposit. If the pool can't cover it, the deposit is refused.
- Pool bonuses use a conviction-weighted reward-per-share accumulator with 128-bit math. Claims round toward the pool, remainders stay in the pool, and the total owed can never exceed coins actually assigned.
- `Held()` is Uhodl's exact count of what it owes; the bank balance must match it, and `DepositSent` credits only the surplus.

**Calls and coins are checked.**
- **Direct wallet calls only.** Every user write checks `cur.Previous().IsUserCall()`, so a script in the middle can't make `OriginSend` describe coins Uhodl never received.
- Realm payments go through `DepositSent`, which credits only the measured surplus above Uhodl's own exact count.
- Only `ugnot` is accepted; other denoms would be stuck forever.
- The owner comes from the chain, never from an argument.
- State changes before payment, so nothing can be withdrawn twice.

**The admin is hardcoded, not taken from `OriginCaller()` in `init`.** On mainnet's permissioned policy, `init` runs in the approver's transaction, so `OriginCaller()` would make the approver the admin. This was found and fixed before enablement.

**Rendering is safe.** User text is escaped before Markdown rendering. SVGs are XML-escaped, and addresses in paths are validated before they reach JSON.

### Tested by random play

The invariant test, `realm/z_zinvariant_test.gno`, runs three seeded walks of 400 random actions by six savers each: goals, plans, gifts, early breaks, withdrawals, lock extensions, reward funding, time jumps and theft attempts. After every step it checks:

1. The realm's coins change by exactly what it owes (savings + community pool + reward pool + reserved returns), and by exactly what `Held()` says.
2. Locked savings, reserved returns and pool weight equal the sums over active goals, and closed goals keep no weight.
3. Bonuses owed never exceed the community pool.
4. Every saver's Proof of HODL matches their goals.
5. A stranger can never withdraw or break someone else's goal.

To confirm the tests can actually catch bugs, we planted 31 of them one at a time (see [SECURITY.md](SECURITY.md)); every one makes the suite fail.

## Tests

47 tests: 40 for Uhodl, 3 for Gift Jar, 2 for the Den and 2 for the Poll. All pass with gno at master `a9d308e`. **Mutation testing: 31 of 31 planted bugs are caught** — see [SECURITY.md](SECURITY.md) for the threat model and the full table.

```sh
gno test ./realm ./giftjar ./examples/den ./examples/poll
```

Coverage beyond the invariant test:
- Happy paths, owner-only actions, gifts and streaks.
- Pool sharing by GNOT-days (3× the days, 3× the share), late top-ups and extensions weighing only what they promise, forfeited bonuses, and no early or double withdrawal.
- Input validation, foreign denoms and realm callers.
- Escaping and the JSON views.
- Plans: returns, forfeits, refusal to over-promise, pro-rata top-ups.
- Limited admin controls and solvency.
- Proof of HODL: conviction maths, time decay, instant drop on a break, permanent record, gifts credited to the owner, the active-goal cap, and the views.
- The consumer realms reacting live to a broken lock.

## Deploy your own

```sh
DRY_RUN=1 ./deploy.sh <g1-address> <key> v5          # simulate
./deploy.sh <g1-address> <key> v5                    # .../uhodl/v5 on Onyx
./deploy.sh <g1-address> <key> v5 giftjar            # .../giftjar wired to v5
./deploy.sh <g1-address> <key> v5 den                # .../hodlden
./deploy.sh <g1-address> <key> v5 poll               # .../hodlpoll
NET=mainnet ./deploy.sh <g1-address> <key> v1        # gnoland-1 (waits for approval)
```

The script copies the package without tests and rewrites import paths and the admin address to yours.

## Honest limitations

- **Conviction measures money and time, not identity.** One person can lock from several addresses; conviction then adds up across them honestly (it's still real locked GNOT), but it is not one-person-one-vote.
- **Gifts count for the recipient.** A friend's gift raises the owner's conviction. It's real locked money the owner can't move, but a consumer that wants "own money only" should read `GetGoal` and look at `GiftTotal`.
- **An unlocked-but-not-withdrawn goal** counts in `LockedFor(addr, 0)` but adds nothing to conviction.
- **Goals are public.** Don't put private details in a goal name.
- **Bigger and longer locks earn more of the pool.** That is the design (GNOT-days), but a whale with a long lock still earns the most.
- **A goal keeps its pool weight after its unlock date** until it is withdrawn.
- **Mainnet is waiting for enablement**, and the testnet deployment (v4) predates Proof of HODL.

## Roadmap

- Proof of HODL in other realms: holder-gated tavern rooms, conviction-weighted grants, and lock-backed reputation for bounty boards.
- Standing orders and spending envelopes.
- Group goals: a family saving together toward rent.

## License

MIT

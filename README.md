<p><img src="site/brand/uhodl-logo.svg" alt="Uhodl" height="72"></p>

# 🔒 Uhodl

**Lock your GNOT in a realm. Hodl till it's time.**

Uhodl is a savings app on Gno.land, in the spirit of locked savings apps like PiggyVest's Safelock: lock GNOT in a **30, 60 or 90-day plan** and earn a **fixed 2%, 5% or 8% return**, or save toward goals of your own.

Uhodl is a personal savings vault on Gno.land. Set a goal, lock it until a date, and save into it whenever you like. The realm holds the coins until the unlock date. If you really can't wait, you can break the lock early: you get 90% back, and the 10% penalty goes to the savers who kept theirs.

Built for the Gnome Tavern hackathon (DoraHacks · Gno.land).

- **Realm:** `gno.land/r/g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw/uhodl/v4` on Onyx (`onyx-1`), deployed in tx `HC+5/P8K1e5G6IKxMDaZRVRFx0Gn965JguD7Sp4l7RM=` at block 1605202
- **Gift Jar (example realm that pays into Uhodl):** `gno.land/r/g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw/giftjar`, tx `c5UmdG0L10VIoFmIb8+NS33Tg70ijjGo5Icjoq5lGQc=` at block 1605205
- **Live realm pages (gnoweb):** https://onyx.testnets.gno.land/r/g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw/uhodl/v4 · https://onyx.testnets.gno.land/r/g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw/giftjar
- **Web app:** https://uhodl.pages.dev (connect with the Adena wallet)
- **Project page:** https://uhodl.pages.dev/project.html
- **Demo video:** https://uhodl.pages.dev/demo.mp4 (2 min, real testnet transactions)

---

## The problem

Saving is hard because the money is always one tap away. Savings apps help by locking funds, but you have to trust a company to hold your money, follow its own rules and stay in business.

Uhodl puts the rules in a contract. The lock is enforced by the chain, the penalty is enforced by the chain, and anyone can read exactly what the code does.

## How it works

1. **Create a goal**, for example *"New laptop: 50 GNOT, locked 90 days"*. You can attach GNOT to start saving straight away.
2. **Save** into it whenever you like. Saving on consecutive days grows your 🔥 streak. Friends and family can **gift** into your goal too.
3. **When the lock ends, withdraw** everything you saved plus your share of the **community pool**.
4. **Can't wait? Break the lock early.** You get 90% back. The other 10%, plus any pool bonus you had earned, is shared among the savers who are still holding.

You can also **extend** a lock. A lock can get longer but never shorter.

## Try it in 5 minutes

1. Get test GNOT from the faucet: <https://faucet.gno.land> (choose **Onyx**). Use the [Adena](https://adena.app) wallet set to Onyx.
2. Open the realm page and click **➕ Create a goal**. Enter a name, a target in GNOT and a lock in days (try `1`), then sign with Adena.
3. Open your goal and click **💰 Save 1 GNOT**.
4. Try **💔 Break the lock early** on a second goal and watch the community pool grow.
5. Come back after the unlock date and click **🔓 Withdraw**.

### With gnokey

```sh
REALM=gno.land/r/g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw/uhodl/v4
NET="-chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443"

# Create a goal: "Laptop", 50 GNOT target, locked 30 days, saving 2 GNOT now
gnokey maketx call -pkgpath $REALM -func CreateGoal \
  -args "Laptop" -args 50 -args 30 -send 2000000ugnot \
  -gas-fee 10000ugnot -gas-wanted 10000000 $NET mykey

# Save 1 GNOT into goal 1
gnokey maketx call -pkgpath $REALM -func Deposit -args 1 -send 1000000ugnot \
  -gas-fee 10000ugnot -gas-wanted 10000000 $NET mykey

# Withdraw after the unlock date (or BreakEarly before it)
gnokey maketx call -pkgpath $REALM -func Withdraw -args 1 \
  -gas-fee 10000ugnot -gas-wanted 10000000 $NET mykey
```

## Web app

`site/index.html` is the Uhodl web app at https://uhodl.pages.dev: one static page with no server and no build step.

- **Reads** go straight to the Onyx RPC (`abci_query` on `vm/qrender`) and use the realm's JSON views.
- **Writes** go through the [Adena](https://adena.app) wallet (`DoContract` with `/vm.m_call`). The app never sees a private key.
- Start a 30/60/90-day plan with a live "you'll get back" preview, or a free goal; save or gift with one-tap amounts; add to the reward pool; break early with a confirmation that shows exactly what you lose; withdraw at the end.
- Claymorphism design with light and night modes and a bottom tab bar on phones. Every number on screen comes from the contract.

The app talks to the realm at `gno.land/r/g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw/uhodl/v4`. Change `CFG.pkg` at the top of the script to point it at your own deployment.

## Pages

Every page is rendered by the realm itself in gnoweb, with no frontend and no server.

| Path | What it shows |
|---|---|
| `/` | Total locked, active goals, community pool, locks kept and broken, latest goals |
| `:goal/<id>` | Progress bar, unlock countdown, streak, gifts, pool bonus earned, and buttons to save, extend, withdraw or break |
| `:saver/<address>` | All goals of one saver |
| `:json/stats`, `:json/latest`, `:json/goal/<id>`, `:json/saver/<address>` | JSON for web frontends (amounts in ugnot, times in unix seconds) |

## Functions

| Function | Who | What it does |
|---|---|---|
| `CreateGoal(name, targetGnot, lockDays)` | anyone | Opens a goal. Attached ugnot is saved immediately. |
| `Deposit(id)` | anyone | Saves the attached ugnot into a goal. A deposit by someone other than the owner counts as a gift. |
| `Withdraw(id)` | owner | After the unlock date: pays the balance plus the pool bonus. |
| `BreakEarly(id)` | owner | Before the unlock date: pays 90%. The penalty and any earned bonus go to the pool. |
| `ExtendLock(id, extraDays)` | owner | Moves the unlock date later. |
| `GetGoal(id)`, `GoalBalance(id)`, `PendingBonus(id)`, `TotalLocked()`, `PoolSize()` | anyone | Read-only views, usable by other realms. |

Limits: minimum deposit 0.1 GNOT; locks from 1 to 3,650 days; names up to 48 characters.

## Savings plans and the reward pool

| Plan | Return for the whole term | 100 GNOT becomes |
|---|---|---|
| 30 days | 2% | 102 GNOT |
| 60 days | 5% | 105 GNOT |
| 90 days | 8% | 108 GNOT |

Returns are paid from a **reward pool funded in advance** (`FundRewards`, open to anyone). When a saver deposits into a plan, their return is **reserved from the pool at that moment**, so every return Uhodl promises is already held by the realm. If the pool can't cover a deposit, the deposit is refused rather than over-promised. Top-ups earn the plan rate for the days left.

- **Kept to the end:** savings + reserved return + share of the community pool (penalties from free goals).
- **Broken early:** 90% of savings back. The reserved return **and the 10% penalty** go back into the reward pool, so every early break refills the pool that pays everyone's returns.
- **Admin** (the creator's address, set in `realm/plans.gno`; `deploy.sh` puts in yours) can `SetPlanRates` (capped at 30%, only for new deposits), `PausePlans`, `WithdrawRewards` (only coins nobody was promised) and `TransferAdmin`. The admin can never touch savers' balances or reserved returns.

| Function | Who | What it does |
|---|---|---|
| `StartPlan(name, days)` | anyone | Opens a 30/60/90-day plan with the attached ugnot and reserves its return. |
| `FundRewards()` | anyone | Adds the attached ugnot to the reward pool. |
| `SetPlanRates(r30, r60, r90)`, `PausePlans(bool)`, `WithdrawRewards(amount)`, `TransferAdmin(addr)` | admin | Pool controls, limited as above. |
| `PlanRate(days)`, `MaxPlanDeposit(days)`, `RewardPool()`, `RewardReserved()`, `Admin()` | anyone | Read-only views. |

## Other contracts can pay into Uhodl

Any Gno realm can pay into a Uhodl goal or plan: send coins to `uhodl.Address()`, then call `uhodl.DepositSent(cross(cur), goalID)` in the same transaction. Uhodl keeps an exact count of the coins it should hold, so it credits exactly what arrived, as a gift from the calling realm (plans earn their return on it too).

```go
b := banker.NewBanker(banker.BankerTypeRealmSend, cur)
b.SendCoins(cur.Address(), uhodl.Address(), chain.Coins{{"ugnot", amount}})
uhodl.DepositSent(cross(cur), goalID)
```

**[Gift Jar](giftjar/)** is a working example: send GNOT to a friend's savings goal with a note; the jar forwards it into Uhodl and shows a public wall of notes. A bounty board could pay winners straight into their savings the same way.

## How the community pool is shared

Penalties are shared among active savers **in proportion to their locked balance at the moment the penalty arrives**. The realm uses a reward-per-share accumulator, so a penalty costs the same gas whether there are 2 savers or 20,000:

```
acc       += penalty × 10⁹ / totalLocked        (at every penalty)
bonus(g)   = g.balance × acc / 10⁹ − g.debt      (computed when needed)
```

- Someone who joins after a penalty gets nothing from it.
- Someone who breaks their lock is removed before their penalty is shared, so they get none of it back.
- If nobody else is saving, the penalty waits in the pool and is shared with the next penalty.

## Security

- **Direct wallet calls only.** Every write checks `cur.Previous().IsUserCall()`. A realm or a `maketx run` script in the middle could attach coins to the transaction without forwarding them, so `OriginSend` would describe coins Uhodl never received. This follows the pattern used by `r/sys/namereg`.
- **The owner is taken from the chain** (`cur.Previous().Address()`), never from an argument.
- **Only ugnot is accepted.** Other denoms would be stuck in the realm, so they are refused.
- **The realm can't become insolvent through rounding.** All division rounds down, remainders stay in the pool, and every bonus is capped by the coins actually assigned (`bonusReserve`). A test runs a busy scenario with odd amounts and checks coins in minus coins out against what is owed.
- **128-bit math** (`math/bits`) for the accumulator, with an overflow guard that keeps a penalty in the pool rather than failing.
- **State changes before payment.** Status and balances are updated before coins are sent, and a goal can't be withdrawn or broken twice.
- **Goal names are escaped** before rendering, so a name can't inject links or HTML into the page.

## Tests

32 tests (29 for Uhodl, 3 for Gift Jar), all passing on Gno v1.8.1:

```sh
cd realm && gno test -v .
cd ../giftjar && gno test -v .
```

They cover the happy path, owner-only actions, gifts, streaks, penalty sharing in proportion to balance, forfeited bonuses, no early withdrawal and no double withdrawal, lock extension, input validation, rejection of foreign denoms and of realm callers, rendering and escaping, the JSON views, savings plans (returns paid at maturity, forfeited when broken, reservation refusing over-promises, pro-rata top-ups, fixed terms), limited admin controls, and solvency including the reward pool.

## Deploy your own

You need [`gnokey`](https://docs.gno.land/users/interact-with-gnokey) and a key funded from the faucet.

```sh
DRY_RUN=1 ./deploy.sh <your-g1-address> <key-name> v4   # simulate first
./deploy.sh <your-g1-address> <key-name> v4             # deploys .../uhodl/v4
./deploy.sh <your-g1-address> <key-name> v4 giftjar     # deploys .../giftjar, wired to uhodl/v4
```

The script deploys under `gno.land/r/<your-address>/uhodl/<version>`. It leaves out the test files to save storage deposit, and caps the deposit at 25 GNOT. Realms can't be changed once deployed, so to ship a fix, deploy a new version (`v5`). Earlier versions: v1 (goals only) and v3 (plans) are live; v2 stayed inert because its 5 GNOT deposit cap was too low. v4 adds pool refills and contract deposits.

## Honest limitations

- **Testnet only for now.** Onyx GNOT has no value. Uhodl is built to move to mainnet.
- **Goals and the page are public.** Anyone can see a goal's name and balance, so don't put private details in a goal name.
- **The pool rewards bigger savers more.** Sharing is proportional to the amount locked. A future version could also weight by how long you lock.
- **Saved goals keep earning after their unlock date** until they are withdrawn.
- **Only direct wallet calls are accepted**, so other realms can read Uhodl but can't yet pay into it on someone's behalf.

## Roadmap

- **Standing orders:** prefunded automatic payments ("2 GNOT to my brother every Friday"), triggered by anyone for a small tip.
- **Spending envelopes:** Food, Transport and Data with weekly limits.
- **Pay into a goal from another realm**, for example a bounty paid straight into the winner's laptop fund.
- **Group goals:** a family saving together toward rent.

## License

MIT

## Project page

`site/index.html` is a static project page (overview and full source), deployable to Cloudflare Pages with no build step: set the build output directory to `site`.

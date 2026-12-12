package uhodl_test

import (
	"strconv"
	"testing"
	"time"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"

	hodl "gno.land/r/uhodl/v0"
)

// TestZZInvariantsUnderRandomPlay runs 400 random actions by six savers
// (goals, plans, gifts, early breaks, withdrawals, reward funding, time jumps
// and theft attempts) and checks after every step that no ugnot is created or
// lost:
//
//  1. the realm's coins change by exactly what it owes: locked savings +
//     community pool + reward pool + reserved returns;
//  2. locked savings and reserved returns equal the sums over active goals;
//  3. bonuses owed to active goals never exceed the community pool;
//  4. every saver's Proof of HODL matches their active goals;
//  5. a stranger can never withdraw or break someone else's goal.
//
// The sequence is seeded, so a failure is reproducible. It runs last because
// it leaves goals behind.
func TestZZInvariantsUnderRandomPlay(cur realm, t *testing.T) {
	users := []address{
		testutils.TestAddress("inv1"), testutils.TestAddress("inv2"), testutils.TestAddress("inv3"),
		testutils.TestAddress("inv4"), testutils.TestAddress("inv5"), testutils.TestAddress("inv6"),
	}
	thief := testutils.TestAddress("thief")
	var seed uint64 = 0x9e3779b97f4a7c15
	rnd := func(n int) int {
		seed ^= seed << 13
		seed ^= seed >> 7
		seed ^= seed << 17
		return int(seed % uint64(n))
	}
	owed := func() int64 {
		return hodl.TotalLocked() + hodl.PoolSize() + hodl.RewardPool() + hodl.RewardReserved()
	}
	bal0, owed0 := balanceOf(realmAddr), owed()
	locked0, reserved0 := hodl.TotalLocked(), hodl.RewardReserved()

	var mine []uint64
	counts := map[string]int{}
	for step := 0; step < 400; step++ {
		u := users[rnd(len(users))]
		amount := int64(100_000 + rnd(40)*1_000_003)
		now := time.Now()
		switch rnd(10) {
		case 0, 1:
			if len(hodl.ActiveGoalIDs(u)) >= hodl.MaxActiveGoals {
				continue
			}
			testing.SetRealm(testing.NewUserRealm(u))
			send(amount)
			mine = append(mine, hodl.CreateGoal(cross(cur), "g"+strconv.Itoa(step), 50, 1+rnd(60)))
			counts["create"]++
		case 2:
			days := []int{30, 60, 90}[rnd(3)]
			if amount*hodl.PlanRate(days)/10_000 >= hodl.RewardPool() || len(hodl.ActiveGoalIDs(u)) >= hodl.MaxActiveGoals {
				continue
			}
			testing.SetRealm(testing.NewUserRealm(u))
			send(amount)
			mine = append(mine, hodl.StartPlan(cross(cur), "p"+strconv.Itoa(step), days))
			counts["plan"]++
		case 3:
			if len(mine) == 0 {
				continue
			}
			id := mine[rnd(len(mine))]
			g := hodl.GetGoal(id)
			if g.Status != hodl.Active || !now.Before(g.UnlockAt) ||
				(g.Plan != 0 && amount*g.RateBps/10_000 >= hodl.RewardPool()) {
				continue
			}
			testing.SetRealm(testing.NewUserRealm(u)) // often a gift from someone else
			send(amount)
			hodl.Deposit(cross(cur), id)
			counts["deposit"]++
		case 4:
			if len(mine) == 0 {
				continue
			}
			id := mine[rnd(len(mine))]
			g := hodl.GetGoal(id)
			if g.Status != hodl.Active || !now.Before(g.UnlockAt) {
				continue
			}
			testing.SetRealm(testing.NewUserRealm(g.Owner))
			send(0)
			hodl.BreakEarly(cross(cur), id)
			counts["break"]++
		case 5:
			if len(mine) == 0 {
				continue
			}
			id := mine[rnd(len(mine))]
			g := hodl.GetGoal(id)
			if g.Status != hodl.Active || now.Before(g.UnlockAt) {
				continue
			}
			testing.SetRealm(testing.NewUserRealm(g.Owner))
			send(0)
			hodl.Withdraw(cross(cur), id)
			counts["withdraw"]++
		case 6:
			testing.SetRealm(testing.NewUserRealm(u))
			send(amount)
			hodl.FundRewards(cross(cur))
			counts["fund"]++
		case 7:
			if len(mine) == 0 {
				continue
			}
			id := mine[rnd(len(mine))]
			testing.SetRealm(testing.NewUserRealm(thief))
			send(0)
			uassert.AbortsContains(t, cur, "only the owner", func() { hodl.Withdraw(cross(cur), id) })
			testing.SetRealm(testing.NewUserRealm(thief))
			uassert.AbortsContains(t, cur, "only the owner", func() { hodl.BreakEarly(cross(cur), id) })
			counts["theft refused"]++
		case 8, 9:
			testing.SkipHeights(int64(1+rnd(15)) * 86400 / 5)
		}

		at := "step " + strconv.Itoa(step) + ": "
		if d, o := balanceOf(realmAddr)-bal0, owed()-owed0; d != o {
			t.Fatalf(at+"coins changed by %d but debts by %d", d, o)
		}
		var locked, reserved, bonus int64
		perUser := map[address]int64{}
		for _, id := range mine {
			g := hodl.GetGoal(id)
			if g.Status != hodl.Active {
				if g.Balance != 0 {
					t.Fatalf(at+"closed goal %d still holds %d", id, g.Balance)
				}
				continue
			}
			locked += g.Balance
			reserved += g.Reward
			bonus += hodl.PendingBonus(id)
			perUser[g.Owner] += g.Balance
		}
		if hodl.TotalLocked()-locked0 != locked || hodl.RewardReserved()-reserved0 != reserved {
			t.Fatalf(at+"goal sums drifted: locked %d vs %d, reserved %d vs %d",
				hodl.TotalLocked()-locked0, locked, hodl.RewardReserved()-reserved0, reserved)
		}
		if bonus > hodl.PoolSize() {
			t.Fatalf(at+"bonuses owed %d exceed the pool %d", bonus, hodl.PoolSize())
		}
		for _, u := range users {
			if hodl.LockedFor(u, 0) != perUser[u] {
				t.Fatalf(at+"proof says %d locked, goals say %d", hodl.LockedFor(u, 0), perUser[u])
			}
		}
	}
	for _, k := range []string{"create", "plan", "deposit", "break", "withdraw", "fund", "theft refused"} {
		if counts[k] < 5 {
			t.Fatalf("only %d %s actions ran: the walk is not exercising the realm", counts[k], k)
		}
	}
}

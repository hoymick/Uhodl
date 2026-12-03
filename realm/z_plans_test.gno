package uhodl_test

import (
	"strconv"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"

	hodl "gno.land/r/uhodl/v0"
)

var (
	dave    = testutils.TestAddress("dave")
	sponsor = testutils.TestAddress("sponsor")
)

func fund(cur realm, amount int64) {
	testing.SetRealm(testing.NewUserRealm(sponsor))
	send(amount)
	hodl.FundRewards(cross(cur))
}

func TestPlanRatesDefault(cur realm, t *testing.T) {
	uassert.Equal(t, int64(200), hodl.PlanRate(30))
	uassert.Equal(t, int64(500), hodl.PlanRate(60))
	uassert.Equal(t, int64(800), hodl.PlanRate(90))
	uassert.Equal(t, int64(0), hodl.PlanRate(45))
}

func TestPlanRefusedWhenPoolCannotPay(cur realm, t *testing.T) {
	urequire.Equal(t, int64(0), hodl.RewardPool())
	testing.SetRealm(testing.NewUserRealm(dave))
	send(10 * gnot)
	uassert.AbortsContains(t, cur, "reward pool can't cover", func() { hodl.StartPlan(cross(cur), "Too early", 90) })
}

func TestPlanPaysReturnAtMaturity(cur realm, t *testing.T) {
	fund(cur, 10*gnot)
	urequire.Equal(t, int64(10*gnot), hodl.RewardPool())

	testing.SetRealm(testing.NewUserRealm(dave))
	send(100 * gnot)
	id := hodl.StartPlan(cross(cur), "Safelock 90", 90)

	g := hodl.GetGoal(id)
	uassert.Equal(t, 90, g.Plan)
	uassert.Equal(t, int64(800), g.RateBps)
	uassert.Equal(t, int64(8*gnot), g.Reward, "8% of 100 GNOT is reserved at once")
	uassert.Equal(t, int64(2*gnot), hodl.RewardPool())
	uassert.Equal(t, int64(8*gnot), hodl.RewardReserved())

	// Not enough left for a 200 GNOT 30-day plan (needs 4 GNOT).
	testing.SetRealm(testing.NewUserRealm(alice))
	send(200 * gnot)
	uassert.AbortsContains(t, cur, "the most you can add is 100 GNOT", func() { hodl.StartPlan(cross(cur), "Too big", 30) })

	// Locked until day 90.
	testing.SetRealm(testing.NewUserRealm(dave))
	uassert.AbortsContains(t, cur, "still locked", func() { hodl.Withdraw(cross(cur), id) })

	skipDays(91)
	testing.SetRealm(testing.NewUserRealm(dave))
	before := balanceOf(dave)
	bonus := hodl.PendingBonus(id)
	hodl.Withdraw(cross(cur), id)
	uassert.Equal(t, before+108*gnot+bonus, balanceOf(dave), "100 saved + 8 return + pool bonus")
	uassert.Equal(t, int64(0), hodl.RewardReserved())
}

func TestBreakingAPlanReturnsTheRewardToThePool(cur realm, t *testing.T) {
	fund(cur, 5*gnot)
	pool0 := hodl.RewardPool()

	testing.SetRealm(testing.NewUserRealm(dave))
	send(50 * gnot)
	id := hodl.StartPlan(cross(cur), "Safelock 60", 60)
	uassert.Equal(t, int64(2_500_000), hodl.GetGoal(id).Reward)
	uassert.Equal(t, pool0-2_500_000, hodl.RewardPool())

	testing.SetRealm(testing.NewUserRealm(dave))
	before := balanceOf(dave)
	hodl.BreakEarly(cross(cur), id)
	uassert.Equal(t, before+45*gnot, balanceOf(dave), "90% back, no return")
	uassert.Equal(t, pool0+5*gnot, hodl.RewardPool(), "the promised return and the 5 GNOT penalty go to the reward pool")
	g := hodl.GetGoal(id)
	uassert.Equal(t, int64(0), g.Reward)
	uassert.Equal(t, int64(2_500_000), g.RewardForfeit)
}

func TestOnlyPlanPenaltiesRefillThePool(cur realm, t *testing.T) {
	// A free goal's penalty is shared with savers, not added to the reward pool.
	testing.SetRealm(testing.NewUserRealm(dave))
	send(20 * gnot)
	id := hodl.CreateGoal(cross(cur), "Free goal", 20, 30)
	pool0 := hodl.RewardPool()
	testing.SetRealm(testing.NewUserRealm(dave))
	hodl.BreakEarly(cross(cur), id)
	uassert.Equal(t, pool0, hodl.RewardPool())
	uassert.True(t, strings.Contains(hodl.Render("json/stats"), `"rewardRefilled":`))
}

func TestTopUpEarnsForTheTimeLeft(cur realm, t *testing.T) {
	fund(cur, 20*gnot)
	testing.SetRealm(testing.NewUserRealm(dave))
	send(100 * gnot)
	id := hodl.StartPlan(cross(cur), "Half way", 90)
	uassert.Equal(t, int64(8*gnot), hodl.GetGoal(id).Reward)

	skipDays(45)
	testing.SetRealm(testing.NewUserRealm(dave))
	send(100 * gnot)
	hodl.Deposit(cross(cur), id)
	r := hodl.GetGoal(id).Reward
	uassert.True(t, r >= 12*gnot-1 && r <= 12*gnot, "a top-up half way earns half the rate: got "+strconv.FormatInt(r, 10))

	// Gifts earn the return too, and it goes to the owner.
	testing.SetRealm(testing.NewUserRealm(bob))
	send(10 * gnot)
	hodl.Deposit(cross(cur), id)
	uassert.True(t, hodl.GetGoal(id).Reward > r)
}

func TestPlansHaveAFixedTerm(cur realm, t *testing.T) {
	fund(cur, 1*gnot)
	testing.SetRealm(testing.NewUserRealm(dave))
	send(1 * gnot)
	id := hodl.StartPlan(cross(cur), "Fixed", 30)
	testing.SetRealm(testing.NewUserRealm(dave))
	uassert.AbortsContains(t, cur, "fixed term", func() { hodl.ExtendLock(cross(cur), id, 10) })

	testing.SetRealm(testing.NewUserRealm(dave))
	send(1 * gnot)
	uassert.AbortsContains(t, cur, "30, 60 or 90-day", func() { hodl.StartPlan(cross(cur), "Odd", 45) })
	testing.SetRealm(testing.NewUserRealm(dave))
	send(50_000)
	uassert.AbortsContains(t, cur, "at least 0.1 GNOT", func() { hodl.StartPlan(cross(cur), "Tiny", 30) })
}

func TestStrangersCannotUseAdminControls(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(eve))
	uassert.AbortsContains(t, cur, "only the Uhodl admin", func() { hodl.SetPlanRates(cross(cur), 3000, 3000, 3000) })
	uassert.AbortsContains(t, cur, "only the Uhodl admin", func() { hodl.WithdrawRewards(cross(cur), 1) })
	uassert.AbortsContains(t, cur, "only the Uhodl admin", func() { hodl.PausePlans(cross(cur), true) })
	uassert.AbortsContains(t, cur, "only the Uhodl admin", func() { hodl.TransferAdmin(cross(cur), eve) })
}

func TestPlanViews(cur realm, t *testing.T) {
	fund(cur, 5*gnot)
	testing.SetRealm(testing.NewUserRealm(dave))
	send(20 * gnot)
	id := hodl.StartPlan(cross(cur), "View me", 60)
	sid := strconv.FormatUint(id, 10)

	g := hodl.Render("json/goal/" + sid)
	uassert.True(t, strings.Contains(g, `"plan":60,"rateBps":500,"reward":1000000`), g)
	s := hodl.Render("json/stats")
	uassert.True(t, strings.Contains(s, `"plans":[{"days":30,"rateBps":200,`), s)
	uassert.True(t, strings.Contains(s, `"rewardPool":`), s)

	home := hodl.Render("")
	uassert.True(t, strings.Contains(home, "Savings plans"))
	uassert.True(t, strings.Contains(home, "| 90 days | 8% | 108 GNOT |"), home)
	page := hodl.Render("goal/" + sid)
	uassert.True(t, strings.Contains(page, "earns 1 GNOT"), page)
}

// Runs last among plan tests: coins in minus coins out must cover what is owed.
func TestZPlanSolvency(cur realm, t *testing.T) {
	owed0 := hodl.TotalLocked() + hodl.PoolSize() + hodl.RewardPool() + hodl.RewardReserved()
	bal0 := balanceOf(realmAddr)

	fund(cur, 7_777_777)
	testing.SetRealm(testing.NewUserRealm(alice))
	send(33_333_333)
	a := hodl.StartPlan(cross(cur), "S1", 30)
	testing.SetRealm(testing.NewUserRealm(bob))
	send(12_345_678)
	b := hodl.StartPlan(cross(cur), "S2", 60)
	skipDays(7)
	testing.SetRealm(testing.NewUserRealm(carol))
	send(4_444_444)
	hodl.Deposit(cross(cur), a)
	testing.SetRealm(testing.NewUserRealm(bob))
	hodl.BreakEarly(cross(cur), b)
	skipDays(30)
	testing.SetRealm(testing.NewUserRealm(alice))
	hodl.Withdraw(cross(cur), a)

	owed := hodl.TotalLocked() + hodl.PoolSize() + hodl.RewardPool() + hodl.RewardReserved()
	bal := balanceOf(realmAddr)
	uassert.True(t, bal-bal0 >= owed-owed0,
		"realm must stay solvent: coin delta "+strconv.FormatInt(bal-bal0, 10)+", owed delta "+strconv.FormatInt(owed-owed0, 10))
}

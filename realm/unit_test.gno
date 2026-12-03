package uhodl

import (
	"chain"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

func TestFmtGnot(t *testing.T) {
	uassert.Equal(t, "0 GNOT", fmtGnot(0))
	uassert.Equal(t, "1 GNOT", fmtGnot(1_000_000))
	uassert.Equal(t, "1.5 GNOT", fmtGnot(1_500_000))
	uassert.Equal(t, "0.000001 GNOT", fmtGnot(1))
}

func TestMulDiv(t *testing.T) {
	uassert.Equal(t, uint64(6), mulDiv(4, 3, 2))
	// a*b overflows 64 bits but the result fits.
	uassert.Equal(t, uint64(1<<62), mulDiv(1<<62, 1<<40, 1<<40))
}

func TestEscape(t *testing.T) {
	uassert.Equal(t, `\[x\]\(javascript:alert\)`, escape("[x](javascript:alert)"))
	uassert.Equal(t, `\<script\>`, escape("<script>"))
}

func TestAdminControlsAreLimited(cur realm, t *testing.T) {
	boss := testutils.TestAddress("boss")
	saver := testutils.TestAddress("saver")
	self := chain.PackageAddress("gno.land/r/uhodl/v0")
	admin = boss
	give := func(n int64) {
		testing.SetOriginSend(chain.Coins{{"ugnot", n}})
		testing.IssueCoins(self, chain.Coins{{"ugnot", n}})
	}

	testing.SetRealm(testing.NewUserRealm(saver))
	give(10_000_000)
	FundRewards(cross(cur))
	testing.SetRealm(testing.NewUserRealm(saver))
	give(50_000_000)
	id := StartPlan(cross(cur), "Kept safe", 90) // reserves 4 GNOT
	reserved, pool := rewardReserved, rewardPool
	uassert.True(t, reserved >= 4_000_000)

	// The admin can only take back what nobody was promised.
	testing.SetRealm(testing.NewUserRealm(boss))
	testing.SetOriginSend(nil)
	uassert.AbortsContains(t, cur, "you can withdraw up to", func() { WithdrawRewards(cross(cur), pool+1) })
	testing.SetRealm(testing.NewUserRealm(boss))
	WithdrawRewards(cross(cur), pool)
	uassert.Equal(t, int64(0), rewardPool)
	uassert.Equal(t, reserved, rewardReserved, "reserved returns are untouched")

	// Rates are capped; 0 closes a plan.
	testing.SetRealm(testing.NewUserRealm(boss))
	uassert.AbortsContains(t, cur, "between 0 and 3000", func() { SetPlanRates(cross(cur), 100, 200, 3001) })
	testing.SetRealm(testing.NewUserRealm(boss))
	SetPlanRates(cross(cur), 0, 600, 900)
	uassert.Equal(t, int64(0), PlanRate(30))
	uassert.Equal(t, int64(900), PlanRate(90))

	// Pausing stops new plans.
	testing.SetRealm(testing.NewUserRealm(boss))
	PausePlans(cross(cur), true)
	testing.SetRealm(testing.NewUserRealm(saver))
	give(1_000_000)
	uassert.AbortsContains(t, cur, "paused", func() { StartPlan(cross(cur), "Paused", 90) })

	// Handing over the controls.
	testing.SetRealm(testing.NewUserRealm(boss))
	testing.SetOriginSend(nil)
	TransferAdmin(cross(cur), saver)
	uassert.Equal(t, saver, Admin())

	// Close the plan so the other tests start from an empty vault.
	testing.SkipHeights(91 * 86400 / 5)
	testing.SetRealm(testing.NewUserRealm(saver))
	testing.SetOriginSend(nil)
	Withdraw(cross(cur), id)
	uassert.Equal(t, int64(0), rewardReserved)
	uassert.Equal(t, int64(0), totalShares)

	// restore defaults for other tests
	admin = address("")
	plansPaused = false
	planRates = map[int]int64{30: 200, 60: 500, 90: 800}
}

package uhodl

import (
	"chain"
	"strconv"
	"testing"

	"gno.land/p/nt/testutils/v0"
)

// TestClaimsNeverExceedThePool replays a case found by search: with every
// rounding done downward, two keepers' bonuses add up to 1 ugnot more than
// the pool holds. Debts are rounded up, so they never can.
func TestClaimsNeverExceedThePool(cur realm, t *testing.T) {
	self := chain.PackageAddress("gno.land/r/uhodl/v0")
	give := func(n int64) {
		testing.SetOriginSend(chain.Coins{{"ugnot", n}})
		testing.IssueCoins(self, chain.Coins{{"ugnot", n}})
	}
	a, b := testutils.TestAddress("round-a"), testutils.TestAddress("round-b")
	x, y := testutils.TestAddress("round-x"), testutils.TestAddress("round-y")
	reserve0 := bonusReserve

	testing.SetRealm(testing.NewUserRealm(x))
	give(2_479_520)
	gx := CreateGoal(cross(cur), "x", 3, 1)
	testing.SetRealm(testing.NewUserRealm(y))
	give(1_213_840)
	gy := CreateGoal(cross(cur), "y", 2, 1)

	testing.SetRealm(testing.NewUserRealm(a))
	give(13_534_000)
	ga := CreateGoal(cross(cur), "a", 14, 1) // weight 13,534
	testing.SetRealm(testing.NewUserRealm(x))
	testing.SetOriginSend(nil)
	BreakEarly(cross(cur), gx) // penalty 247,952

	testing.SetRealm(testing.NewUserRealm(b))
	give(136_759_000)
	gb := CreateGoal(cross(cur), "b", 137, 1) // weight 136,759
	testing.SetRealm(testing.NewUserRealm(y))
	testing.SetOriginSend(nil)
	BreakEarly(cross(cur), gy) // penalty 121,384

	owed := PendingBonus(ga) + PendingBonus(gb)
	if owed > bonusReserve-reserve0 {
		t.Fatalf("keepers are owed %d but the pool assigned %d", owed, bonusReserve-reserve0)
	}
	if owed < 247_952+121_384-10 {
		t.Fatalf("keepers should get almost all of both penalties, got " + strconv.FormatInt(owed, 10))
	}

	// Close both goals so later tests start from an empty vault.
	testing.SkipHeights(2 * 86400 / 5)
	testing.SetRealm(testing.NewUserRealm(a))
	testing.SetOriginSend(nil)
	Withdraw(cross(cur), ga)
	testing.SetRealm(testing.NewUserRealm(b))
	Withdraw(cross(cur), gb)
	if bonusReserve < 0 || totalWeight != 0 || totalShares != 0 {
		t.Fatalf("vault not empty after the replay")
	}
}

package uhodl_test

import (
	"strconv"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"

	hodl "gno.land/r/uhodl/v0"
)

// Penalties are shared by conviction: amount × days promised.
func TestPoolIsSharedByConviction(cur realm, t *testing.T) {
	month := testutils.TestAddress("w-month")
	quarter := testutils.TestAddress("w-quarter")
	quitter := testutils.TestAddress("w-quitter")

	testing.SetRealm(testing.NewUserRealm(month))
	send(30 * gnot)
	m := hodl.CreateGoal(cross(cur), "Month", 30, 30)
	testing.SetRealm(testing.NewUserRealm(quarter))
	send(30 * gnot)
	q := hodl.CreateGoal(cross(cur), "Quarter", 30, 90)
	uassert.Equal(t, int64(30_000*30), hodl.GoalWeight(m))
	uassert.Equal(t, int64(30_000*90), hodl.GoalWeight(q))

	bm, bq := hodl.PendingBonus(m), hodl.PendingBonus(q)
	testing.SetRealm(testing.NewUserRealm(quitter))
	send(100 * gnot)
	x := hodl.CreateGoal(cross(cur), "Quit", 100, 10)
	testing.SetRealm(testing.NewUserRealm(quitter))
	send(0)
	hodl.BreakEarly(cross(cur), x)

	gm, gq := hodl.PendingBonus(m)-bm, hodl.PendingBonus(q)-bq
	// Same amount, three times the promise: three times the share.
	uassert.True(t, gq >= 3*gm-3*gm/10_000 && gq <= 3*gm+3*gm/10_000,
		"quarter should earn 3× month: month "+strconv.FormatInt(gm, 10)+", quarter "+strconv.FormatInt(gq, 10))
	uassert.True(t, gm > 0)
}

func TestLateDepositsAndExtensionsWeighWhatTheyPromise(cur realm, t *testing.T) {
	saver := testutils.TestAddress("w-late")
	testing.SetRealm(testing.NewUserRealm(saver))
	send(10 * gnot)
	id := hodl.CreateGoal(cross(cur), "Late", 100, 60)
	uassert.Equal(t, int64(10_000*60), hodl.GoalWeight(id))

	// 50 days later, a deposit only promises the 10 days left.
	skipDays(50)
	testing.SetRealm(testing.NewUserRealm(saver))
	send(10 * gnot)
	hodl.Deposit(cross(cur), id)
	uassert.Equal(t, int64(10_000*60+10_000*10), hodl.GoalWeight(id))

	// Extending by 20 days promises 20 more days on all 20 GNOT.
	testing.SetRealm(testing.NewUserRealm(saver))
	send(0)
	hodl.ExtendLock(cross(cur), id, 20)
	uassert.Equal(t, int64(10_000*60+10_000*10+20_000*20), hodl.GoalWeight(id))

	// After the unlock date, extending only counts days from now.
	skipDays(31)
	testing.SetRealm(testing.NewUserRealm(saver))
	w := hodl.GoalWeight(id)
	hodl.ExtendLock(cross(cur), id, 5)
	added := hodl.GoalWeight(id) - w
	uassert.True(t, added >= 0 && added <= 20_000*5, "extension after unlock added "+strconv.FormatInt(added, 10))

	// Closing a goal takes all its weight out of the pool.
	before := hodl.TotalWeight()
	wt := hodl.GoalWeight(id)
	skipDays(6)
	testing.SetRealm(testing.NewUserRealm(saver))
	hodl.Withdraw(cross(cur), id)
	uassert.Equal(t, before-wt, hodl.TotalWeight())
	uassert.Equal(t, int64(0), hodl.GoalWeight(id))
}

func TestLocksCannotReachPastTheCap(cur realm, t *testing.T) {
	saver := testutils.TestAddress("w-cap")
	testing.SetRealm(testing.NewUserRealm(saver))
	send(1 * gnot)
	id := hodl.CreateGoal(cross(cur), "Long", 1, hodl.MaxLockDays)
	testing.SetRealm(testing.NewUserRealm(saver))
	send(0)
	uassert.AbortsContains(t, cur, "cannot end more than 3650 days from now", func() { hodl.ExtendLock(cross(cur), id, 1) })
}

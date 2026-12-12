package uhodl_test

import (
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"

	hodl "gno.land/r/uhodl/v0"
)

var (
	priya = testutils.TestAddress("priya")
	quinn = testutils.TestAddress("quinn")
	rex   = testutils.TestAddress("rex")
)

func TestProofStartsEmpty(cur realm, t *testing.T) {
	uassert.Equal(t, int64(0), hodl.LockedFor(priya, 0))
	uassert.Equal(t, int64(0), hodl.Conviction(priya))
	uassert.Equal(t, "", hodl.Tier(priya))
	uassert.False(t, hodl.HasLocked(priya, 1, 0))
	k, b, ku, bu := hodl.Record(priya)
	uassert.Equal(t, 0, k+b)
	uassert.Equal(t, int64(0), ku+bu)
}

func TestConvictionIsAmountTimesDaysLeft(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(priya))
	send(10 * gnot)
	short := hodl.CreateGoal(cross(cur), "Short", 10, 10)
	testing.SetRealm(testing.NewUserRealm(priya))
	send(20 * gnot)
	long := hodl.CreateGoal(cross(cur), "Long", 20, 100)

	// 10 GNOT × 10 days + 20 GNOT × 100 days
	uassert.Equal(t, int64(2_100), hodl.Conviction(priya))
	uassert.Equal(t, "silver", hodl.Tier(priya))
	uassert.Equal(t, int64(30*gnot), hodl.LockedFor(priya, 0))
	uassert.Equal(t, int64(20*gnot), hodl.LockedFor(priya, 30))
	uassert.True(t, hodl.HasLocked(priya, 20*gnot, 30))
	uassert.False(t, hodl.HasLocked(priya, 20*gnot+1, 30))
	uassert.False(t, hodl.HasLocked(priya, 1, 101))

	ids := hodl.ActiveGoalIDs(priya)
	urequire.Equal(t, 2, len(ids))
	uassert.Equal(t, short, ids[0])
	uassert.Equal(t, long, ids[1])

	// Conviction falls as time passes: 10 days later only the long lock counts.
	skipDays(10)
	uassert.Equal(t, int64(20*90), hodl.Conviction(priya))
	uassert.Equal(t, int64(30*gnot), hodl.LockedFor(priya, 0), "an ended lock still holds coins until withdrawn")
	uassert.Equal(t, int64(20*gnot), hodl.LockedFor(priya, 1))
	// A lock that ended a day ago adds nothing either.
	skipDays(1)
	uassert.Equal(t, int64(20*89), hodl.Conviction(priya))

	// Withdrawing the ended lock is a kept promise.
	testing.SetRealm(testing.NewUserRealm(priya))
	send(0)
	hodl.Withdraw(cross(cur), short)
	k, b, ku, _ := hodl.Record(priya)
	uassert.Equal(t, 1, k)
	uassert.Equal(t, 0, b)
	uassert.Equal(t, int64(10*gnot), ku)
	uassert.Equal(t, 1, len(hodl.ActiveGoalIDs(priya)))
}

func TestBreakingALockShowsAtOnceAndForever(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(quinn))
	send(50 * gnot)
	id := hodl.CreateGoal(cross(cur), "Pledge", 50, 365)
	uassert.True(t, hodl.HasLocked(quinn, 50*gnot, 300))
	uassert.Equal(t, "gold", hodl.Tier(quinn)) // 50 × 365 = 18,250

	testing.SetRealm(testing.NewUserRealm(quinn))
	send(0)
	hodl.BreakEarly(cross(cur), id)

	// The same block: every realm that checks quinn now sees nothing locked.
	uassert.False(t, hodl.HasLocked(quinn, 1, 0))
	uassert.Equal(t, int64(0), hodl.Conviction(quinn))
	_, b, _, bu := hodl.Record(quinn)
	uassert.Equal(t, 1, b)
	uassert.Equal(t, int64(50*gnot), bu)

	// A new lock restores conviction but not the record.
	testing.SetRealm(testing.NewUserRealm(quinn))
	send(1 * gnot)
	hodl.CreateGoal(cross(cur), "Again", 1, 200)
	uassert.Equal(t, int64(200), hodl.Conviction(quinn))
	_, b, _, _ = hodl.Record(quinn)
	uassert.Equal(t, 1, b, "a broken lock stays on the record")
}

func TestGiftsCountForTheOwnerNotTheGiver(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(rex))
	send(1 * gnot)
	id := hodl.CreateGoal(cross(cur), "Gifted", 10, 10)
	testing.SetRealm(testing.NewUserRealm(priya))
	before := hodl.LockedFor(priya, 0)
	send(4 * gnot)
	hodl.Deposit(cross(cur), id)
	uassert.Equal(t, int64(5*gnot), hodl.LockedFor(rex, 0))
	uassert.Equal(t, before, hodl.LockedFor(priya, 0), "the giver's own credential does not change")
}

func TestActiveGoalsAreCapped(cur realm, t *testing.T) {
	spam := testutils.TestAddress("spam")
	for i := 0; i < hodl.MaxActiveGoals; i++ {
		testing.SetRealm(testing.NewUserRealm(spam))
		send(0)
		hodl.CreateGoal(cross(cur), "g", 1, 1)
	}
	testing.SetRealm(testing.NewUserRealm(spam))
	send(0)
	uassert.AbortsContains(t, cur, "you already have 32 active goals", func() {
		hodl.CreateGoal(cross(cur), "one too many", 1, 1)
	})
	// Closing one frees a slot.
	skipDays(2)
	testing.SetRealm(testing.NewUserRealm(spam))
	hodl.Withdraw(cross(cur), hodl.ActiveGoalIDs(spam)[0])
	testing.SetRealm(testing.NewUserRealm(spam))
	hodl.CreateGoal(cross(cur), "fits now", 1, 1)
	uassert.Equal(t, hodl.MaxActiveGoals, len(hodl.ActiveGoalIDs(spam)))
}

func TestProofViews(cur realm, t *testing.T) {
	page := hodl.Render("proof/" + quinn.String())
	uassert.True(t, strings.Contains(page, "# Proof of HODL"), page)
	uassert.True(t, strings.Contains(page, "data:image/svg+xml;base64,"), page)
	uassert.True(t, strings.Contains(page, "| 💔 Locks broken | 1 (50 GNOT) |"), page)
	uassert.True(t, strings.Contains(page, "uhodl.HasLocked"), page)

	j := hodl.Render("json/proof/" + quinn.String())
	uassert.True(t, strings.Contains(j, `"conviction":200,"tier":"bronze","kept":0,"broken":1`), j)

	uassert.True(t, strings.Contains(hodl.Render(`proof/x"y`), "Not found"))
	uassert.Equal(t, `{"error":"bad address"}`, hodl.Render(`json/proof/x"},{"a`))
	uassert.True(t, strings.Contains(hodl.Render(""), "## Proof of HODL"))
}

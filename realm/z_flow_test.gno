package uhodl_test

import (
	"chain"
	"chain/banker"
	"strconv"
	"strings"
	"testing"
	"time"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"

	hodl "gno.land/r/uhodl/v0"
)

var (
	alice = testutils.TestAddress("alice")
	bob   = testutils.TestAddress("bob")
	carol = testutils.TestAddress("carol")
	eve   = testutils.TestAddress("eve")

	realmAddr = chain.PackageAddress("gno.land/r/uhodl/v0")
)

const gnot = hodl.UgnotPerGnot

// send attaches `amount` ugnot to the next call. The coins are issued to the
// realm, as the chain does for a real tx. (testing.SetRealm must be called in
// the test function itself: it applies to the calling frame.)
func send(amount int64) {
	if amount > 0 {
		testing.SetOriginSend(chain.Coins{{"ugnot", amount}})
		testing.IssueCoins(realmAddr, chain.Coins{{"ugnot", amount}})
	} else {
		testing.SetOriginSend(nil)
	}
}

func balanceOf(a address) int64 {
	return banker.NewReadonlyBanker().GetCoins(a).AmountOf("ugnot")
}

// skipDays moves the chain clock forward (5 seconds per block).
func skipDays(days int) {
	testing.SkipHeights(int64(days) * 86400 / 5)
}

// Runs first, while no goal exists yet.
func TestPoolWaitsWhenNobodyElseIsSaving(cur realm, t *testing.T) {
	urequire.Equal(t, int64(0), hodl.TotalLocked())
	pool0 := hodl.PoolSize() // rounding dust left by earlier tests, if any

	testing.SetRealm(testing.NewUserRealm(alice))
	send(10 * gnot)
	id := hodl.CreateGoal(cross(cur), "Lonely", 10, 30)
	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	hodl.BreakEarly(cross(cur), id)
	// Nobody else is saving: the 1 GNOT penalty waits in the pool.
	uassert.Equal(t, pool0+1*gnot, hodl.PoolSize())

	// The next penalty is shared with the waiting pool among active savers.
	testing.SetRealm(testing.NewUserRealm(bob))
	send(10 * gnot)
	keep := hodl.CreateGoal(cross(cur), "Keeper", 10, 30)
	testing.SetRealm(testing.NewUserRealm(carol))
	send(10 * gnot)
	brk := hodl.CreateGoal(cross(cur), "Breaker", 10, 30)
	testing.SetRealm(testing.NewUserRealm(carol))
	send(0)
	hodl.BreakEarly(cross(cur), brk)

	got := hodl.PendingBonus(keep)
	uassert.True(t, got >= 2*gnot-2 && got <= 2*gnot, "keeper should get the waiting pool plus the new penalty, got "+strconv.FormatInt(got, 10))

	skipDays(31)
	testing.SetRealm(testing.NewUserRealm(bob))
	send(0)
	before := balanceOf(bob)
	hodl.Withdraw(cross(cur), keep)
	uassert.Equal(t, before+10*gnot+got, balanceOf(bob))
}

func TestHappyPath(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	send(2 * gnot)
	id := hodl.CreateGoal(cross(cur), "Laptop", 50, 30)
	urequire.Equal(t, int64(2*gnot), hodl.GoalBalance(id))

	testing.SetRealm(testing.NewUserRealm(alice))
	send(3 * gnot)
	hodl.Deposit(cross(cur), id)
	uassert.Equal(t, int64(5*gnot), hodl.GoalBalance(id))

	// Locked: withdrawing now must fail.
	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	uassert.AbortsContains(t, cur, "still locked", func() { hodl.Withdraw(cross(cur), id) })

	skipDays(31)
	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	before := balanceOf(alice)
	hodl.Withdraw(cross(cur), id)
	uassert.Equal(t, before+5*gnot, balanceOf(alice))

	g := hodl.GetGoal(id)
	uassert.True(t, g.Status == hodl.Withdrawn, "status should be kept")
	uassert.Equal(t, int64(0), g.Balance)
	uassert.Equal(t, int64(5*gnot), g.PaidOut)

	// Cannot withdraw twice.
	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	uassert.AbortsContains(t, cur, "closed", func() { hodl.Withdraw(cross(cur), id) })
}

func TestOnlyOwnerCanTouchGoal(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	send(1 * gnot)
	id := hodl.CreateGoal(cross(cur), "Rent", 10, 1)

	testing.SetRealm(testing.NewUserRealm(eve))
	send(0)
	uassert.AbortsContains(t, cur, "only the owner", func() { hodl.BreakEarly(cross(cur), id) })
	uassert.AbortsContains(t, cur, "only the owner", func() { hodl.ExtendLock(cross(cur), id, 5) })

	skipDays(2)
	testing.SetRealm(testing.NewUserRealm(eve))
	send(0)
	uassert.AbortsContains(t, cur, "only the owner", func() { hodl.Withdraw(cross(cur), id) })

	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	hodl.Withdraw(cross(cur), id)
}

func TestGiftsCountButNotForStreak(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	send(1 * gnot)
	id := hodl.CreateGoal(cross(cur), "School fees", 20, 10)

	testing.SetRealm(testing.NewUserRealm(bob))
	send(2 * gnot)
	hodl.Deposit(cross(cur), id)

	g := hodl.GetGoal(id)
	uassert.Equal(t, int64(3*gnot), g.Balance)
	uassert.Equal(t, 1, g.Gifts)
	uassert.Equal(t, int64(2*gnot), g.GiftTotal)
	uassert.Equal(t, 1, g.Deposits)
	uassert.Equal(t, 1, g.Streak)

	// The gift goes to alice at withdrawal, not back to bob.
	skipDays(11)
	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	before := balanceOf(alice)
	hodl.Withdraw(cross(cur), id)
	uassert.Equal(t, before+3*gnot, balanceOf(alice))
}

func TestStreak(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	send(1 * gnot)
	id := hodl.CreateGoal(cross(cur), "Streaky", 100, 60)
	for i := 0; i < 3; i++ {
		skipDays(1)
		testing.SetRealm(testing.NewUserRealm(alice))
		send(1 * gnot)
		hodl.Deposit(cross(cur), id)
	}
	uassert.Equal(t, 4, hodl.GetGoal(id).Streak)

	// Same day again: unchanged.
	testing.SetRealm(testing.NewUserRealm(alice))
	send(1 * gnot)
	hodl.Deposit(cross(cur), id)
	uassert.Equal(t, 4, hodl.GetGoal(id).Streak)

	// Miss two days: back to 1, best stays 4.
	skipDays(3)
	testing.SetRealm(testing.NewUserRealm(alice))
	send(1 * gnot)
	hodl.Deposit(cross(cur), id)
	g := hodl.GetGoal(id)
	uassert.Equal(t, 1, g.Streak)
	uassert.Equal(t, 4, g.BestStreak)
}

func TestBreakEarlyPaysPenaltyToKeepers(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(bob))
	send(30 * gnot)
	bobID := hodl.CreateGoal(cross(cur), "Bob car", 100, 30)
	testing.SetRealm(testing.NewUserRealm(carol))
	send(10 * gnot)
	carolID := hodl.CreateGoal(cross(cur), "Carol phone", 50, 30)
	testing.SetRealm(testing.NewUserRealm(alice))
	send(20 * gnot)
	aliceID := hodl.CreateGoal(cross(cur), "Alice trip", 50, 30)

	bob0 := hodl.PendingBonus(bobID)
	carol0 := hodl.PendingBonus(carolID)

	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	before := balanceOf(alice)
	hodl.BreakEarly(cross(cur), aliceID)

	// Alice gets 90% back.
	uassert.Equal(t, before+18*gnot, balanceOf(alice))
	g := hodl.GetGoal(aliceID)
	uassert.True(t, g.Status == hodl.Broken, "status should be broken")
	uassert.Equal(t, int64(2*gnot), g.Penalty)

	// The 2 GNOT penalty is shared among everyone still saving, by balance.
	bobGain := hodl.PendingBonus(bobID) - bob0
	carolGain := hodl.PendingBonus(carolID) - carol0
	uassert.True(t, bobGain > 0, "bob should earn a bonus")
	uassert.True(t, carolGain > 0, "carol should earn a bonus")
	diff := bobGain - 3*carolGain // bob saves 3x carol
	if diff < 0 {
		diff = -diff
	}
	uassert.True(t, diff <= 3, "bonus must be proportional to balance")

	// The breaker earns nothing from her own penalty.
	uassert.Equal(t, int64(0), hodl.PendingBonus(aliceID))

	// Breaking twice is impossible.
	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	uassert.AbortsContains(t, cur, "closed", func() { hodl.BreakEarly(cross(cur), aliceID) })

	// Bob keeps his lock and collects principal + bonus.
	skipDays(31)
	testing.SetRealm(testing.NewUserRealm(bob))
	send(0)
	expected := 30*gnot + hodl.PendingBonus(bobID)
	before = balanceOf(bob)
	hodl.Withdraw(cross(cur), bobID)
	uassert.Equal(t, before+expected, balanceOf(bob))
	uassert.Equal(t, int64(0), hodl.PendingBonus(bobID))
}

func TestBreakerForfeitsEarnedBonus(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	send(10 * gnot)
	a := hodl.CreateGoal(cross(cur), "A", 10, 30)
	testing.SetRealm(testing.NewUserRealm(bob))
	send(10 * gnot)
	b := hodl.CreateGoal(cross(cur), "B", 10, 30)
	testing.SetRealm(testing.NewUserRealm(carol))
	send(10 * gnot)
	c := hodl.CreateGoal(cross(cur), "C", 10, 30)

	// carol breaks: alice and bob both earn.
	testing.SetRealm(testing.NewUserRealm(carol))
	send(0)
	hodl.BreakEarly(cross(cur), c)
	aliceBonus := hodl.PendingBonus(a)
	uassert.True(t, aliceBonus > 0)

	// alice breaks too: she loses her bonus, and it flows to bob.
	bobBefore := hodl.PendingBonus(b)
	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	hodl.BreakEarly(cross(cur), a)
	uassert.Equal(t, aliceBonus, hodl.GetGoal(a).Forfeit)
	uassert.True(t, hodl.PendingBonus(b)-bobBefore >= aliceBonus, "forfeited bonus must go to keepers")
}

func TestCannotBreakAfterUnlockOrDepositIntoUnlocked(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	send(1 * gnot)
	id := hodl.CreateGoal(cross(cur), "Short", 5, 1)
	skipDays(2)

	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	uassert.AbortsContains(t, cur, "lock has ended", func() { hodl.BreakEarly(cross(cur), id) })
	testing.SetRealm(testing.NewUserRealm(alice))
	send(1 * gnot)
	uassert.AbortsContains(t, cur, "already unlocked", func() { hodl.Deposit(cross(cur), id) })
}

func TestExtendLockOnlyLonger(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	send(1 * gnot)
	id := hodl.CreateGoal(cross(cur), "Extend me", 5, 10)
	unlock := hodl.GetGoal(id).UnlockAt

	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	hodl.ExtendLock(cross(cur), id, 5)
	uassert.True(t, hodl.GetGoal(id).UnlockAt.Sub(unlock) == 5*24*time.Hour)

	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	uassert.AbortsContains(t, cur, "extraDays must be", func() { hodl.ExtendLock(cross(cur), id, 0) })
	uassert.AbortsContains(t, cur, "extraDays must be", func() { hodl.ExtendLock(cross(cur), id, -3) })
}

func TestInputValidation(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	uassert.AbortsContains(t, cur, "give your goal a name", func() { hodl.CreateGoal(cross(cur), "   ", 10, 10) })
	uassert.AbortsContains(t, cur, "too long", func() { hodl.CreateGoal(cross(cur), strings.Repeat("x", 49), 10, 10) })
	uassert.AbortsContains(t, cur, "control characters", func() { hodl.CreateGoal(cross(cur), "bad\nname", 10, 10) })
	uassert.AbortsContains(t, cur, "target must be", func() { hodl.CreateGoal(cross(cur), "zero", 0, 10) })
	uassert.AbortsContains(t, cur, "lock must be", func() { hodl.CreateGoal(cross(cur), "nolock", 10, 0) })
	uassert.AbortsContains(t, cur, "lock must be", func() { hodl.CreateGoal(cross(cur), "toolong", 10, 3651) })

	testing.SetRealm(testing.NewUserRealm(alice))
	send(50_000) // below the 0.1 GNOT minimum
	uassert.AbortsContains(t, cur, "minimum deposit", func() { hodl.CreateGoal(cross(cur), "tiny", 10, 10) })

	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	id := hodl.CreateGoal(cross(cur), "Empty start", 10, 10)
	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	uassert.AbortsContains(t, cur, "send some GNOT", func() { hodl.Deposit(cross(cur), id) })
	testing.SetRealm(testing.NewUserRealm(alice))
	send(1 * gnot)
	uassert.AbortsContains(t, cur, "not found", func() { hodl.Deposit(cross(cur), 999999) })
}

func TestOtherDenomsRejected(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	id := hodl.CreateGoal(cross(cur), "Denoms", 10, 10)
	testing.SetRealm(testing.NewUserRealm(alice))
	send(0)
	testing.SetOriginSend(chain.Coins{{"foo", 1000000}})
	uassert.AbortsContains(t, cur, "only ugnot", func() { hodl.Deposit(cross(cur), id) })
}

func TestRealmCallersRejected(cur realm, t *testing.T) {
	// A realm in the middle could claim coins it never forwarded.
	testing.SetRealm(testing.NewCodeRealm("gno.land/r/evil/middleman"))
	testing.SetOriginSend(chain.Coins{{"ugnot", 5 * gnot}})
	uassert.AbortsContains(t, cur, "direct calls from a wallet", func() {
		hodl.CreateGoal(cross(cur), "steal", 10, 10)
	})
}

func TestRender(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	send(2 * gnot)
	id := hodl.CreateGoal(cross(cur), "Render *me* [now]", 10, 10)

	home := hodl.Render("")
	uassert.True(t, strings.Contains(home, "Uhodl"))
	uassert.True(t, strings.Contains(home, `Render \*me\* \[now\]`), "names must be escaped")

	page := hodl.Render("goal/" + strconv.FormatUint(id, 10))
	uassert.True(t, strings.Contains(page, "2 GNOT of 10 GNOT"), page)
	uassert.True(t, strings.Contains(page, "Save 1 GNOT"))
	uassert.True(t, strings.Contains(page, "Break the lock early"))

	uassert.True(t, strings.Contains(hodl.Render("saver/"+alice.String()), "Render"))
	uassert.True(t, strings.Contains(hodl.Render("goal/abc"), "Not found"))
	uassert.True(t, strings.Contains(hodl.Render("goal/424242"), "Not found"))
}

func TestJSON(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	send(3 * gnot)
	id := hodl.CreateGoal(cross(cur), `Say "hi" <b>`, 10, 7)
	sid := strconv.FormatUint(id, 10)

	g := hodl.Render("json/goal/" + sid)
	uassert.True(t, strings.Contains(g, `"id":`+sid+`,`), g)
	uassert.True(t, strings.Contains(g, `"name":"Say \"hi\" \u003cb\u003e"`), g)
	uassert.True(t, strings.Contains(g, `"balance":3000000`), g)
	uassert.True(t, strings.Contains(g, `"status":"active"`), g)

	s := hodl.Render("json/stats")
	uassert.True(t, strings.HasPrefix(s, `{"now":`) && strings.Contains(s, `"penaltyBps":1000`), s)
	uassert.True(t, strings.Contains(hodl.Render("json/saver/"+alice.String()), `"owner":"`+alice.String()+`"`))
	uassert.True(t, strings.HasPrefix(hodl.Render("json/latest"), `{"goals":[{"id":`+sid))
	uassert.Equal(t, `{"error":"not found"}`, hodl.Render("json/goal/999999"))
	uassert.Equal(t, `{"goals":[]}`, hodl.Render("json/saver/"+eve.String()))
}

// Runs last. Coin balances reset between tests while realm state persists,
// so this checks solvency on deltas: across a busy scenario with odd amounts,
// coins received minus coins paid must cover the growth of what is owed.
func TestZSolvency(cur realm, t *testing.T) {
	owed0 := hodl.TotalLocked() + hodl.PoolSize() + hodl.RewardPool() + hodl.RewardReserved()
	bal0 := balanceOf(realmAddr)

	savers := []address{alice, bob, carol, eve}
	amounts := []int64{1_234_567, 7_654_321, 333_333, 9_999_999}
	ids := make([]uint64, 0)
	for i, who := range savers {
		testing.SetRealm(testing.NewUserRealm(who))
		send(amounts[i])
		ids = append(ids, hodl.CreateGoal(cross(cur), "Solvency "+strconv.Itoa(i), 50, 20))
	}
	// gifts and top-ups
	testing.SetRealm(testing.NewUserRealm(bob))
	send(1_111_111)
	hodl.Deposit(cross(cur), ids[0])
	// two break early, at different times
	testing.SetRealm(testing.NewUserRealm(carol))
	hodl.BreakEarly(cross(cur), ids[2])
	skipDays(3)
	testing.SetRealm(testing.NewUserRealm(alice))
	send(777_777)
	hodl.Deposit(cross(cur), ids[0])
	testing.SetRealm(testing.NewUserRealm(eve))
	hodl.BreakEarly(cross(cur), ids[3])
	// the rest keep their locks and withdraw
	skipDays(30)
	testing.SetRealm(testing.NewUserRealm(alice))
	hodl.Withdraw(cross(cur), ids[0])
	testing.SetRealm(testing.NewUserRealm(bob))
	hodl.Withdraw(cross(cur), ids[1])

	owed := hodl.TotalLocked() + hodl.PoolSize() + hodl.RewardPool() + hodl.RewardReserved()
	bal := balanceOf(realmAddr)
	uassert.True(t, bal-bal0 >= owed-owed0,
		"realm must stay solvent: coin delta "+strconv.FormatInt(bal-bal0, 10)+", owed delta "+strconv.FormatInt(owed-owed0, 10))
}

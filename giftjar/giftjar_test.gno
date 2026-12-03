package giftjar_test

import (
	"chain"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"

	jar "gno.land/r/uhodl/giftjar"
	uhodl "gno.land/r/uhodl/v0"
)

var (
	saver  = testutils.TestAddress("saver")
	friend = testutils.TestAddress("friend")
	uAddr  = chain.PackageAddress("gno.land/r/uhodl/v0")
	jAddr  = chain.PackageAddress("gno.land/r/uhodl/giftjar")
)

func TestGiftLandsInTheGoal(cur realm, t *testing.T) {
	// The saver opens a goal with 2 GNOT.
	testing.SetRealm(testing.NewUserRealm(saver))
	testing.SetOriginSend(chain.Coins{{"ugnot", 2_000_000}})
	testing.IssueCoins(uAddr, chain.Coins{{"ugnot", 2_000_000}})
	id := uhodl.CreateGoal(cross(cur), "Bike", 20, 30)

	// A friend gifts 3 GNOT through the jar (the coins land at the jar first).
	testing.SetRealm(testing.NewUserRealm(friend))
	testing.SetOriginSend(chain.Coins{{"ugnot", 3_000_000}})
	testing.IssueCoins(jAddr, chain.Coins{{"ugnot", 3_000_000}})
	jar.Gift(cross(cur), id, "Happy birthday!")

	g := uhodl.GetGoal(id)
	uassert.Equal(t, int64(5_000_000), g.Balance)
	uassert.Equal(t, 1, g.Gifts)
	uassert.Equal(t, int64(3_000_000), g.GiftTotal)
	uassert.Equal(t, 1, jar.Count())
	uassert.True(t, strings.Contains(jar.Render(""), "Happy birthday\\!"))
	uassert.True(t, strings.Contains(uhodl.Render("json/stats"), `"realmDeposits":1,"realmDeposited":3000000`))
}

func TestNothingToCreditFails(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(saver))
	testing.SetOriginSend(chain.Coins{{"ugnot", 1_000_000}})
	testing.IssueCoins(uAddr, chain.Coins{{"ugnot", 1_000_000}})
	id := uhodl.CreateGoal(cross(cur), "Shoes", 5, 30)

	// Calling DepositSent without sending coins first credits nothing.
	testing.SetRealm(testing.NewCodeRealm("gno.land/r/someone/else"))
	uassert.AbortsContains(t, cur, "send at least 0.1 GNOT", func() { uhodl.DepositSent(cross(cur), id) })
}

func TestGiftValidation(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(friend))
	testing.SetOriginSend(nil)
	uassert.AbortsContains(t, cur, "send some GNOT", func() { jar.Gift(cross(cur), 1, "hi") })
	testing.SetRealm(testing.NewUserRealm(friend))
	testing.SetOriginSend(chain.Coins{{"ugnot", 1_000_000}})
	urequire.True(t, true)
	uassert.AbortsContains(t, cur, "under 80", func() { jar.Gift(cross(cur), 1, strings.Repeat("x", 81)) })
}

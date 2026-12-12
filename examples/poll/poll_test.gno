package poll

import (
	"chain"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"

	uhodl "gno.land/r/uhodl/v0"
)

var hodlAddr = chain.PackageAddress("gno.land/r/uhodl/v0")

func lock(cur realm, who address, gnot int64, days int) uint64 {
	testing.SetRealm(testing.NewUserRealm(who))
	testing.SetOriginSend(chain.Coins{{"ugnot", gnot * 1_000_000}})
	testing.IssueCoins(hodlAddr, chain.Coins{{"ugnot", gnot * 1_000_000}})
	return uhodl.CreateGoal(cross(cur), "vote key", gnot, days)
}

func TestConvictionWeightsAndLiveBreaks(cur realm, t *testing.T) {
	whale := testutils.TestAddress("whale")    // big but short
	steady := testutils.TestAddress("steady")  // small but long
	flipper := testutils.TestAddress("flipper") // will break
	nobody := testutils.TestAddress("nobody")

	lock(cur, whale, 100, 7)   // 700 GNOT-days
	lock(cur, steady, 10, 365) // 3,650 GNOT-days
	fid := lock(cur, flipper, 50, 100) // 5,000 GNOT-days

	testing.SetRealm(testing.NewUserRealm(nobody))
	testing.SetOriginSend(nil)
	id := Create(cross(cur), "Ship the tavern?", "yes | no | later", 14)

	testing.SetRealm(testing.NewUserRealm(nobody))
	testing.SetOriginSend(nil)
	uassert.AbortsContains(t, cur, "no conviction", func() { Vote(cross(cur), id, 1) })
	testing.SetRealm(testing.NewUserRealm(whale))
	testing.SetOriginSend(nil)
	Vote(cross(cur), id, 1)
	testing.SetRealm(testing.NewUserRealm(steady))
	testing.SetOriginSend(nil)
	Vote(cross(cur), id, 2)
	testing.SetRealm(testing.NewUserRealm(flipper))
	testing.SetOriginSend(nil)
	Vote(cross(cur), id, 1)

	w := Tally(id)
	uassert.Equal(t, int64(5_700), w[0])
	uassert.Equal(t, int64(3_650), w[1])

	// The flipper breaks their lock: their weight is gone immediately.
	testing.SetRealm(testing.NewUserRealm(flipper))
	testing.SetOriginSend(nil)
	uhodl.BreakEarly(cross(cur), fid)
	w = Tally(id)
	uassert.Equal(t, int64(700), w[0])
	uassert.Equal(t, int64(3_650), w[1], "a small long lock beats a big short one")

	// Changing a vote does not add a voter.
	testing.SetRealm(testing.NewUserRealm(whale))
	testing.SetOriginSend(nil)
	Vote(cross(cur), id, 3)
	w = Tally(id)
	uassert.Equal(t, int64(0), w[0])
	uassert.Equal(t, int64(700), w[2])

	page := Render("1")
	uassert.True(t, strings.Contains(page, "| later | 700 |"), page)
	uassert.True(t, strings.Contains(page, "3 voters"), page)

	// Close freezes the result once the poll has ended.
	testing.SetRealm(testing.NewUserRealm(nobody))
	testing.SetOriginSend(nil)
	uassert.AbortsContains(t, cur, "still open", func() { Close(cross(cur), id) })
	testing.SkipHeights(15 * 86400 / 5)
	testing.SetRealm(testing.NewUserRealm(nobody))
	testing.SetOriginSend(nil)
	uassert.AbortsContains(t, cur, "has ended", func() { Vote(cross(cur), id, 1) })
	testing.SetRealm(testing.NewUserRealm(nobody))
	testing.SetOriginSend(nil)
	Close(cross(cur), id)
	frozen := Tally(id)
	testing.SkipHeights(400 * 86400 / 5)
	uassert.Equal(t, frozen[1], Tally(id)[1], "a closed poll no longer moves")
	uassert.True(t, frozen[1] > 0)
}

func TestCreateValidation(cur realm, t *testing.T) {
	a := testutils.TestAddress("asker")
	testing.SetRealm(testing.NewUserRealm(a))
	testing.SetOriginSend(nil)
	uassert.AbortsContains(t, cur, "2 to 6 options", func() { Create(cross(cur), "q", "only", 1) })
	testing.SetRealm(testing.NewUserRealm(a))
	testing.SetOriginSend(nil)
	uassert.AbortsContains(t, cur, "1 to 90 days", func() { Create(cross(cur), "q", "a|b", 91) })
	testing.SetRealm(testing.NewUserRealm(a))
	testing.SetOriginSend(nil)
	uassert.AbortsContains(t, cur, "control", func() { Create(cross(cur), "q\tx", "a|b", 1) })
}

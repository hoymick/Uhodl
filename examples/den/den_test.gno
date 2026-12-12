package den

import (
	"chain"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"

	uhodl "gno.land/r/uhodl/v0"
)

var hodlAddr = chain.PackageAddress("gno.land/r/uhodl/v0")

func lock(cur realm, who address, ugnot int64, days int) uint64 {
	testing.SetRealm(testing.NewUserRealm(who))
	testing.SetOriginSend(chain.Coins{{"ugnot", ugnot}})
	testing.IssueCoins(hodlAddr, chain.Coins{{"ugnot", ugnot}})
	return uhodl.CreateGoal(cross(cur), "den key", 100, days)
}

func TestDoorAsksUhodlLive(cur realm, t *testing.T) {
	ana := testutils.TestAddress("ana")
	ben := testutils.TestAddress("ben")

	testing.SetRealm(testing.NewUserRealm(ana))
	testing.SetOriginSend(nil)
	uassert.AbortsContains(t, cur, "the door is shut", func() { Enter(cross(cur), "hi") })

	// Too short a lock does not count.
	lock(cur, ana, 10_000_000, 10)
	testing.SetRealm(testing.NewUserRealm(ana))
	testing.SetOriginSend(nil)
	uassert.AbortsContains(t, cur, "the door is shut", func() { Enter(cross(cur), "hi") })

	id := lock(cur, ana, 5_000_000, 60)
	testing.SetRealm(testing.NewUserRealm(ana))
	testing.SetOriginSend(nil)
	Enter(cross(cur), "diamond hands")
	uassert.True(t, IsSeated(ana))
	uassert.True(t, StillHolding(ana))

	lock(cur, ben, 50_000_000, 365)
	testing.SetRealm(testing.NewUserRealm(ben))
	testing.SetOriginSend(nil)
	Enter(cross(cur), "<b>gm</b>")

	page := Render("")
	uassert.True(t, strings.Contains(page, "2 of 2 seated hodlers"), page)
	uassert.True(t, strings.Contains(page, "🥇 Gold"), page)
	uassert.True(t, strings.Contains(page, `\<b\>gm\</b\>`), page)

	// Ana breaks her lock: the den sees it at once, with no call to the den.
	testing.SetRealm(testing.NewUserRealm(ana))
	testing.SetOriginSend(nil)
	uhodl.BreakEarly(cross(cur), id)
	uassert.False(t, StillHolding(ana))
	page = Render("")
	uassert.True(t, strings.Contains(page, "1 of 2 seated hodlers"), page)
	uassert.True(t, strings.Contains(page, "🚪 left the den"), page)
	uassert.True(t, strings.Contains(page, "| 0 / 1 |"), page)
}

func TestNoteRules(cur realm, t *testing.T) {
	cy := testutils.TestAddress("cy")
	lock(cur, cy, 5_000_000, 31)
	testing.SetRealm(testing.NewUserRealm(cy))
	testing.SetOriginSend(nil)
	uassert.AbortsContains(t, cur, "under 80", func() { Enter(cross(cur), strings.Repeat("x", 81)) })
	testing.SetRealm(testing.NewUserRealm(cy))
	uassert.AbortsContains(t, cur, "control", func() { Enter(cross(cur), "a\nb") })
	testing.SetRealm(testing.NewUserRealm(cy))
	Enter(cross(cur), "first")
	testing.SetRealm(testing.NewUserRealm(cy))
	Enter(cross(cur), "second")
	uassert.Equal(t, 3, len(seats), "updating a note does not take a second seat")
	uassert.Equal(t, "second", seats[seated[cy]].Note)
}

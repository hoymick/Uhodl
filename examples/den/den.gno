// Package den is the Hodlers' Den: a tavern room that only people with a
// Uhodl lock can enter. It is an example of Proof of HODL: the den keeps no
// list of who is allowed in. It asks Uhodl, live, every time.
//
// To enter you need at least 5 GNOT locked in Uhodl for at least 30 more
// days. Your seat on the wall shows your current conviction tier, and the
// moment you break a lock the wall shows it too.
package den

import (
	"chain/runtime"
	"strconv"
	"strings"
	"time"

	"gno.land/p/moul/txlink/v0"

	uhodl "gno.land/r/uhodl/v0"
)

const (
	// MinLock and MinDays are the price of entry.
	MinLock int64 = 5_000_000
	MinDays       = 30
	// MaxSeats keeps the room page small.
	MaxSeats   = 500
	MaxNoteLen = 80
)

type seat struct {
	Who  address
	Note string
	At   time.Time
}

var (
	seats  []seat
	seated = map[address]int{} // address -> index in seats
	self   txlink.Realm
	path   string
)

func init(cur realm) {
	self = txlink.Realm(cur.PkgPath())
	path = strings.TrimPrefix(cur.PkgPath(), runtime.ChainDomain())
}

// Enter takes a seat in the den, or updates your note if you already have
// one. You must hold a qualifying Uhodl lock right now.
func Enter(cur realm, note string) {
	prev := cur.Previous()
	if !prev.IsUserCall() {
		panic("enter from your own wallet")
	}
	who := prev.Address()
	if !uhodl.HasLocked(who, MinLock, MinDays) {
		panic("the door is shut: lock at least 5 GNOT for 30+ days in Uhodl, then come back")
	}
	note = strings.TrimSpace(note)
	if len(note) > MaxNoteLen {
		panic("keep your note under " + strconv.Itoa(MaxNoteLen) + " characters")
	}
	for _, r := range note {
		if r < 32 || r == 127 {
			panic("the note cannot contain control characters")
		}
	}
	if i, ok := seated[who]; ok {
		seats[i].Note = note
		return
	}
	if len(seats) >= MaxSeats {
		panic("the den is full")
	}
	seated[who] = len(seats)
	seats = append(seats, seat{Who: who, Note: note, At: time.Now()})
}

// IsSeated reports whether addr has taken a seat.
func IsSeated(addr address) bool {
	_, ok := seated[addr]
	return ok
}

// StillHolding reports whether addr would be let in right now.
func StillHolding(addr address) bool {
	return uhodl.HasLocked(addr, MinLock, MinDays)
}

// Render shows the den's wall. Every row is checked against Uhodl live.
func Render(_ string) string {
	var b strings.Builder
	b.WriteString("# 🍺 The Hodlers' Den\n\n")
	b.WriteString("A room for people who put their GNOT where their mouth is. ")
	b.WriteString("The den keeps no guest list: at the door, and on every row below, it asks ")
	b.WriteString("[Uhodl](/" + strings.TrimPrefix(uhodlPath(), "gno.land/") + ") whether you still hold a lock of at least **5 GNOT for 30+ days**.\n\n")
	b.WriteString("[🚪 Take a seat](" + self.NewLink("Enter").AddArgs("note", "").URL() + ")\n\n")
	if len(seats) == 0 {
		b.WriteString("*The den is empty. Lock some GNOT and be the first in.*\n")
		return b.String()
	}
	in := 0
	b.WriteString("| Hodler | Note | Tier now | Kept / broken | Status |\n|---|---|---|---|---|\n")
	for i := len(seats) - 1; i >= 0; i-- {
		s := seats[i]
		kept, broken, _, _ := uhodl.Record(s.Who)
		status := "🔒 holding"
		if StillHolding(s.Who) {
			in++
		} else {
			status = "🚪 left the den"
		}
		b.WriteString("| " + short(s.Who) + " | " + escape(s.Note) + " | " + uhodl.TierEmoji(uhodl.Tier(s.Who)) +
			" | " + strconv.Itoa(kept) + " / " + strconv.Itoa(broken) + " | " + status + " |\n")
	}
	b.WriteString("\n" + strconv.Itoa(in) + " of " + strconv.Itoa(len(seats)) + " seated hodlers still hold a qualifying lock.\n")
	return b.String()
}

func uhodlPath() string { return uhodlPkg }

// uhodlPkg is the Uhodl realm this den reads. deploy.sh rewrites it.
const uhodlPkg = "gno.land/r/uhodl/v0"

func short(a address) string {
	s := a.String()
	if len(s) <= 12 {
		return s
	}
	return s[:8] + "…" + s[len(s)-4:]
}

func escape(s string) string {
	var b strings.Builder
	for _, r := range s {
		switch r {
		case '\\', '`', '*', '_', '{', '}', '[', ']', '(', ')', '#', '+', '-', '!', '|', '<', '>', '~':
			b.WriteRune('\\')
		}
		b.WriteRune(r)
	}
	return b.String()
}

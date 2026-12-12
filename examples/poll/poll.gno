// Package poll runs conviction polls: votes weighted by Proof of HODL.
//
// Anyone can ask a question. Anyone holding a Uhodl lock can vote, and a vote
// weighs the voter's conviction in GNOT-days: GNOT locked times days left on
// the lock. 100 GNOT locked for a year outweighs 100 GNOT locked for a week,
// and an address with nothing at stake has no say.
//
// Weights are read live from Uhodl while a poll is open. Breaking a lock
// drops that voter's weight to zero at once, so nobody can lock, vote and
// leave. When a poll ends, anyone can call Close to freeze the result.
package poll

import (
	"chain/runtime"
	"strconv"
	"strings"
	"time"

	"gno.land/p/moul/txlink/v0"
	"gno.land/p/nt/avl/v0"

	uhodl "gno.land/r/uhodl/v0"
)

const (
	MaxQuestionLen = 140
	MaxOptionLen   = 40
	MaxOptions     = 6
	MaxVoters      = 300 // per poll, keeps the live tally cheap
	MaxDays        = 90
)

type Poll struct {
	ID       uint64
	Author   address
	Question string
	Options  []string
	Ends     time.Time
	voters   []address
	choice   map[address]int
	Closed   bool
	Final    []int64 // frozen weights per option, set by Close
}

var (
	polls  = avl.NewTree()
	nextID uint64
	self   txlink.Realm
	path   string
)

func init(cur realm) {
	self = txlink.Realm(cur.PkgPath())
	path = strings.TrimPrefix(cur.PkgPath(), runtime.ChainDomain())
}

// Create opens a poll. options is a list separated by "|", e.g. "yes|no".
func Create(cur realm, question, options string, days int) uint64 {
	who := user(cur)
	question = strings.TrimSpace(question)
	if question == "" || len(question) > MaxQuestionLen {
		panic("the question must be 1 to " + strconv.Itoa(MaxQuestionLen) + " characters")
	}
	checkText(question)
	var opts []string
	for _, o := range strings.Split(options, "|") {
		o = strings.TrimSpace(o)
		if o == "" {
			continue
		}
		if len(o) > MaxOptionLen {
			panic("options must be at most " + strconv.Itoa(MaxOptionLen) + " characters")
		}
		checkText(o)
		opts = append(opts, o)
	}
	if len(opts) < 2 || len(opts) > MaxOptions {
		panic("give 2 to " + strconv.Itoa(MaxOptions) + " options separated by |")
	}
	if days < 1 || days > MaxDays {
		panic("a poll runs 1 to " + strconv.Itoa(MaxDays) + " days")
	}
	nextID++
	p := &Poll{ID: nextID, Author: who, Question: question, Options: opts,
		Ends: time.Now().Add(time.Duration(days) * 24 * time.Hour), choice: map[address]int{}}
	polls.Set(key(p.ID), p)
	return p.ID
}

// Vote picks option (counted from 1). You can change your vote until the end.
func Vote(cur realm, id uint64, option int) {
	who := user(cur)
	p := mustGet(id)
	if !time.Now().Before(p.Ends) {
		panic("this poll has ended")
	}
	if option < 1 || option > len(p.Options) {
		panic("no such option")
	}
	if uhodl.Conviction(who) == 0 {
		panic("you have no conviction yet: lock some GNOT in Uhodl to vote")
	}
	if _, ok := p.choice[who]; !ok {
		if len(p.voters) >= MaxVoters {
			panic("this poll is full")
		}
		p.voters = append(p.voters, who)
	}
	p.choice[who] = option - 1
}

// Close freezes the result of an ended poll. Anyone can call it.
func Close(cur realm, id uint64) {
	user(cur)
	p := mustGet(id)
	if time.Now().Before(p.Ends) {
		panic("this poll is still open")
	}
	if p.Closed {
		panic("already closed")
	}
	p.Final = tally(p)
	p.Closed = true
}

// Tally returns the weight of each option: frozen if closed, live otherwise.
func Tally(id uint64) []int64 {
	p := mustGet(id)
	if p.Closed {
		return append([]int64(nil), p.Final...)
	}
	return tally(p)
}

func tally(p *Poll) []int64 {
	w := make([]int64, len(p.Options))
	for _, v := range p.voters {
		w[p.choice[v]] += uhodl.Conviction(v)
	}
	return w
}

func Render(rpath string) string {
	rpath = strings.Trim(rpath, "/")
	if rpath != "" {
		id, err := strconv.ParseUint(rpath, 10, 64)
		if err != nil {
			return "# Not found"
		}
		v := polls.Get(key(id))
		if v == nil {
			return "# Not found"
		}
		return renderPoll(v.(*Poll))
	}
	var b strings.Builder
	b.WriteString("# 🗳️ Conviction polls\n\n")
	b.WriteString("Votes weighed in **GNOT-days**: GNOT you have locked in Uhodl times the days left on the lock, read live. ")
	b.WriteString("Skin in the game, not sybils.\n\n")
	b.WriteString("[➕ Ask a question](" + self.NewLink("Create").AddArgs("question", "", "options", "yes|no", "days", "7").URL() + ")\n\n")
	if polls.Size() == 0 {
		b.WriteString("*No polls yet.*\n")
		return b.String()
	}
	b.WriteString("| # | Question | Voters | Ends |\n|---|---|---|---|\n")
	polls.ReverseIterate("", "", func(_ string, v any) bool {
		p := v.(*Poll)
		b.WriteString("| " + strconv.FormatUint(p.ID, 10) + " | [" + escape(p.Question) + "](" + path + ":" +
			strconv.FormatUint(p.ID, 10) + ") | " + strconv.Itoa(len(p.voters)) + " | " + p.Ends.UTC().Format("2 Jan 2006") + " |\n")
		return false
	})
	return b.String()
}

func renderPoll(p *Poll) string {
	var b strings.Builder
	b.WriteString("[← Polls](" + path + ")\n\n# " + escape(p.Question) + "\n\n")
	open := time.Now().Before(p.Ends)
	w := Tally(p.ID)
	var total int64
	for _, x := range w {
		total += x
	}
	switch {
	case p.Closed:
		b.WriteString("**Closed.** Final result, frozen at close.\n\n")
	case open:
		b.WriteString("Open until " + p.Ends.UTC().Format("2 Jan 2006 15:04 UTC") + ". Weights are live: they fall as locks near their end.\n\n")
	default:
		b.WriteString("Ended. [Freeze the result](" + self.NewLink("Close").AddArgs("id", strconv.FormatUint(p.ID, 10)).URL() + ")\n\n")
	}
	b.WriteString("| Option | GNOT-days | Share | |\n|---|---|---|---|\n")
	for i, o := range p.Options {
		pct := int64(0)
		if total > 0 {
			pct = w[i] * 100 / total
		}
		vote := ""
		if open {
			vote = "[Vote](" + self.NewLink("Vote").AddArgs("id", strconv.FormatUint(p.ID, 10), "option", strconv.Itoa(i+1)).URL() + ")"
		}
		b.WriteString("| " + escape(o) + " | " + strconv.FormatInt(w[i], 10) + " | " + strings.Repeat("█", int(pct/10)) +
			" " + strconv.FormatInt(pct, 10) + "% | " + vote + " |\n")
	}
	b.WriteString("\n" + strconv.Itoa(len(p.voters)) + " voters.\n")
	return b.String()
}

func user(cur realm) address {
	prev := cur.Previous()
	if !prev.IsUserCall() {
		panic("call from your own wallet")
	}
	return prev.Address()
}

func mustGet(id uint64) *Poll {
	v := polls.Get(key(id))
	if v == nil {
		panic("poll not found")
	}
	return v.(*Poll)
}

func key(id uint64) string {
	s := strconv.FormatUint(id, 10)
	return strings.Repeat("0", 20-len(s)) + s
}

func checkText(s string) {
	for _, r := range s {
		if r < 32 || r == 127 {
			panic("text cannot contain control characters")
		}
	}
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

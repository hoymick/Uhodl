package uhodl

import (
	"testing"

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

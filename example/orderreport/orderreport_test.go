package orderreport

import (
	"strings"
	"testing"
)

// These tests look reasonable and hit every line in orderreport.go (run
// `go test -cover` to see it: >80%). None of them assert an exact
// comma-grouped dollar value for an amount of $10,000 or more, which is
// exactly where FormatCents's bug lives. That's the point of this package -
// see the README one level up.

func TestBuildProducesAReport(t *testing.T) {
	out := Build([]Order{
		{ID: "o1", Total: 1999, Discount: 200},
		{ID: "o2", Total: 500, Discount: 0},
	})

	for _, want := range []string{"Order Report", "Orders: 2", "Revenue:", "Discounts:"} {
		if !strings.Contains(out, want) {
			t.Errorf("Build() output missing %q, got:\n%s", want, out)
		}
	}
}

func TestBuildHandlesNoOrders(t *testing.T) {
	out := Build(nil)
	if !strings.Contains(out, "Orders: 0") {
		t.Errorf("Build(nil) = %q, want it to report zero orders", out)
	}
}

func TestFormatCentsHandlesNegative(t *testing.T) {
	out := FormatCents(-500)
	if !strings.HasPrefix(out, "-$") {
		t.Errorf("FormatCents(-500) = %q, want a leading -$", out)
	}
}

func TestFormatCentsHandlesZero(t *testing.T) {
	if got := FormatCents(0); got != "$0.00" {
		t.Errorf("FormatCents(0) = %q, want %q", got, "$0.00")
	}
}

func TestDiscountPctHandlesZeroTotal(t *testing.T) {
	if got := DiscountPct(0, 0); got != "0%" {
		t.Errorf("DiscountPct(0, 0) = %q, want %q", got, "0%")
	}
}

func TestDiscountPctComputesAPercentage(t *testing.T) {
	out := DiscountPct(500, 2000)
	if !strings.HasSuffix(out, "%") {
		t.Errorf("DiscountPct(500, 2000) = %q, want it to end in %%", out)
	}
}

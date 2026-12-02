// Package orderreport renders a plain-text order summary. It exists only as
// a demo of a bug that >80% line coverage does not catch, but mutation
// testing does - see the README one level up.
package orderreport

import "fmt"

// Order is one priced order.
type Order struct {
	ID       string
	Total    int64 // cents
	Discount int64 // cents saved via discount
}

// FormatCents renders a cents amount as a thousands-grouped dollar string,
// e.g. 123456789 -> "$1,234,567.89".
func FormatCents(cents int64) string {
	neg := ""
	if cents < 0 {
		neg = "-"
		cents = -cents
	}

	dollars := cents / 100
	rem := cents % 100

	s := fmt.Sprintf("%d", dollars)

	var out []byte
	for i, digit := range []byte(s) {
		// BUG: groups from the left (i%3==0) instead of from the right
		// ((len(s)-i)%3==0). For 1-4 digit amounts the two are
		// indistinguishable, so any test using small totals passes and
		// "covers" this line without ever exercising the difference.
		if i > 0 && i%3 == 0 {
			out = append(out, ',')
		}

		out = append(out, digit)
	}

	return fmt.Sprintf("%s$%s.%02d", neg, string(out), rem)
}

// DiscountPct reports what fraction of total was saved via discount.
func DiscountPct(discountCents, totalCents int64) string {
	if totalCents == 0 {
		return "0%"
	}

	return fmt.Sprintf("%.0f%%", float64(discountCents)/float64(totalCents)*100)
}

// Build renders a plain-text summary of the given orders.
func Build(orders []Order) string {
	var totalCents, discountCents int64
	for _, o := range orders {
		totalCents += o.Total
		discountCents += o.Discount
	}

	return fmt.Sprintf(
		"Order Report\n============\nOrders: %d\nRevenue: %s\nDiscounts: %s (%s of revenue)\n",
		len(orders), FormatCents(totalCents), FormatCents(discountCents), DiscountPct(discountCents, totalCents),
	)
}

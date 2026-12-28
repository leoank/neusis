package progress

import (
	"bytes"
	"strings"
	"testing"
	"time"
)

// at runs f with a clock it moves and a terminal of so many columns, 0 for none.
func at(t *testing.T, columns int, f func(tick func(time.Duration), text *bytes.Buffer)) {
	t.Helper()
	wasOut, wasWidth, wasNow := out, width, now
	defer func() { out, width, now = wasOut, wasWidth, wasNow }()
	var text bytes.Buffer
	clock := time.Unix(0, 0)
	out, width, now = &text, func() int { return columns }, func() time.Time { return clock }
	f(func(d time.Duration) { clock = clock.Add(d) }, &text)
}

func last(text *bytes.Buffer) string {
	lines := strings.Split(text.String(), "\r")
	return strings.TrimSuffix(lines[len(lines)-1], "\x1b[K")
}

func TestABarInATerminal(t *testing.T) {
	at(t, 80, func(tick func(time.Duration), text *bytes.Buffer) {
		b := Start("importing", 4, 4e9)
		tick(10 * time.Second)
		b.Add(1e9)
		b.Next()
		tick(time.Second)
		b.Add(0)
		if got := last(text); !strings.Contains(got, "  25%  1 of 4, 1.0 GB of 4.0 GB, 33s left") || !strings.HasPrefix(got, "importing ███") {
			t.Errorf("drew %q", got)
		}
		b.Done()
		if got := last(text); got != "" {
			t.Errorf("left %q", got)
		}
	})
}

func TestItFitsANarrowTerminal(t *testing.T) {
	for columns := 1; columns < 90; columns++ {
		at(t, columns, func(tick func(time.Duration), text *bytes.Buffer) {
			b := Start("comparing the card with the library", 1200, 0)
			tick(time.Minute)
			b.Next()
			if n := len([]rune(last(text))); n >= columns {
				t.Fatalf("%d columns drawn in %d", n, columns)
			}
		})
	}
}

func TestLinesNowAndThenElsewhere(t *testing.T) {
	at(t, 0, func(tick func(time.Duration), text *bytes.Buffer) {
		b := Start("importing", 100, 0)
		for range 25 {
			tick(time.Second)
			b.Next()
		}
		b.Done()
		if got := text.String(); got != "importing: 10 of 100, 1m30s left\nimporting: 20 of 100, 1m20s left\n" {
			t.Errorf("wrote %q", got)
		}
	})
}

func TestNothingToDo(t *testing.T) {
	at(t, 80, func(_ func(time.Duration), text *bytes.Buffer) {
		b := Start("importing", 0, 0)
		b.Done()
		if strings.Contains(text.String(), "NaN") {
			t.Errorf("drew %q", text)
		}
	})
}

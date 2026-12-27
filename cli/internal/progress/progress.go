// Package progress shows how far a slow step is: a bar that is redrawn in a terminal, and a line
// now and then anywhere else. It goes to stderr, so what a command prints stays clean in a pipe.
package progress

import (
	"fmt"
	"io"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/charmbracelet/x/term"
)

// Replaced in tests.
var (
	out   io.Writer = os.Stderr
	width           = func() int {
		if w, _, err := term.GetSize(os.Stderr.Fd()); err == nil {
			return w
		}
		return 0
	}
	now = time.Now
)

// Terminal says whether somebody sees the bars.
func Terminal() bool { return width() > 0 }

// Bar is one step's progress. Its methods may be called from many goroutines.
type Bar struct {
	what         string
	files, of    int
	bytes, total int64
	mu           sync.Mutex
	started      time.Time
	drawn        time.Time
	terminal     bool
}

// Start begins a step of so many files, and bytes when they are what takes the time, else 0.
func Start(what string, files int, bytes int64) *Bar {
	b := &Bar{what: what, of: files, total: bytes, started: now(), drawn: now(), terminal: Terminal()}
	if b.terminal {
		b.draw()
	}
	return b
}

// Next says that one more file is done.
func (b *Bar) Next() { b.move(1, 0) }

// Add says that n more bytes are done.
func (b *Bar) Add(n int64) { b.move(0, n) }

func (b *Bar) move(files int, bytes int64) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.files += files
	b.bytes += bytes
	every := 10 * time.Second
	if b.terminal {
		every = 100 * time.Millisecond
	}
	if now().Sub(b.drawn) >= every {
		b.draw()
	}
}

// Set says how much is done in all.
func (b *Bar) Set(files int, bytes int64) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.files, b.bytes = files, bytes
	if b.terminal {
		b.draw()
	}
}

// Done takes the bar away. What came of the step is the command's to say.
func (b *Bar) Done() {
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.terminal {
		fmt.Fprint(out, "\r\x1b[K")
	}
}

func (b *Bar) draw() {
	b.drawn = now()
	if !b.terminal {
		fmt.Fprintf(out, "%s: %s\n", b.what, b.numbers())
		return
	}
	columns := width()
	text := fmt.Sprintf(" %3.0f%%  %s", 100*b.part(), b.numbers())
	// the last column stays free, or some terminals begin a new line
	room := min(30, columns-1-len([]rune(b.what))-1-len([]rune(text)))
	line := []rune(b.what + text)
	if room >= 5 {
		full := int(b.part() * float64(room))
		line = []rune(b.what + " " + strings.Repeat("█", full) + strings.Repeat("░", room-full) + text)
	}
	fmt.Fprintf(out, "\r%s\x1b[K", string(line[:min(len(line), max(columns-1, 0))]))
}

// part is how much is done, from 0 to 1.
func (b *Bar) part() float64 {
	switch {
	case b.total > 0:
		return min(1, float64(b.bytes)/float64(b.total))
	case b.of > 0:
		return min(1, float64(b.files)/float64(b.of))
	}
	return 0
}

func (b *Bar) numbers() string {
	s := fmt.Sprintf("%d of %d", b.files, b.of)
	if b.total > 0 {
		s += fmt.Sprintf(", %s of %s", Size(b.bytes), Size(b.total))
	}
	gone := now().Sub(b.started)
	if p := b.part(); p > 0 && p < 1 && gone > 2*time.Second {
		s += fmt.Sprintf(", %s left", time.Duration(float64(gone)*(1-p)/p).Round(time.Second))
	}
	return s
}

// Size writes bytes as a person reads them.
func Size(bytes int64) string {
	if bytes < 1e9 {
		return fmt.Sprintf("%.1f MB", float64(bytes)/1e6)
	}
	return fmt.Sprintf("%.1f GB", float64(bytes)/1e9)
}

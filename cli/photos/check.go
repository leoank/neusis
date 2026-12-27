package main

import (
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/leoank/neusis/cli/internal/ingest"
	"github.com/leoank/neusis/cli/internal/progress"
	"github.com/spf13/cobra"
)

var (
	dated    = regexp.MustCompile(`^(\d{8}_\d{6})_.+`)
	kindDirs = map[string]bool{"raw": true, "jpeg": true, "video": true}
)

// finding is something about the library: a problem, against the layout, or a note.
type finding struct {
	where string // the event, or "" for the library's own folder
	what  string
	note  bool
	path  string // relative to where
	more  string
}

type checker struct {
	root     string
	findings []finding
	shots    []filed
}

// filed is a picture or a video in its place in the library.
type filed struct {
	shot
	event, rel string
	day        string // the date its day folder says, "" outside a trip
}

func (c *checker) problem(where, what, path, more string) {
	c.findings = append(c.findings, finding{where, what, false, path, more})
}

func (c *checker) note(where, what, path string) {
	c.findings = append(c.findings, finding{where, what, true, path, ""})
}

// check compares the library with the layout of ADR-0055. It changes nothing.
func check(root string) (*checker, error) {
	c := &checker{root: root}
	entries, err := os.ReadDir(root)
	if err != nil {
		return nil, err
	}
	for _, e := range entries {
		name := e.Name()
		m := eventDir.FindStringSubmatch(name)
		switch {
		case strings.HasPrefix(name, "."), name == "Photo Booth Library", strings.HasSuffix(name, ".photoslibrary"):
		case !e.IsDir(), m == nil:
			c.note("", "in no event, so backup leaves it", name)
		default:
			if m[2] == "" {
				c.note("", "an event named before the tool, without its day", name)
			} else if _, err := time.Parse(time.DateOnly, m[1]+m[2]); err != nil {
				c.problem("", "no such day", name, "")
			}
			if err := c.event(name); err != nil {
				return nil, err
			}
		}
	}
	c.readDates()
	c.dates()
	c.pairs()
	return c, c.twice()
}

// event looks at one event's folders and gathers its shots.
func (c *checker) event(event string) error {
	entries, err := visible(filepath.Join(c.root, event))
	if err != nil {
		return err
	}
	type day struct {
		name  string
		first time.Time
	}
	var days []day
	starts := map[time.Time]int{}
	for _, e := range entries {
		m := dayDir.FindStringSubmatch(e.Name())
		if !e.IsDir() || m == nil {
			continue
		}
		date, err := time.Parse(time.DateOnly, m[2])
		if err != nil {
			c.problem(event, "no such day", e.Name(), "")
			continue
		}
		n, _ := strconv.Atoi(m[1])
		first := date.AddDate(0, 0, 1-n)
		days = append(days, day{e.Name(), first})
		starts[first]++
	}
	// day 1 is what most day folders say it is
	var first time.Time
	for _, d := range days {
		if starts[d.first] > starts[first] {
			first = d.first
		}
	}
	for _, d := range days {
		_, date, _ := strings.Cut(d.name, "_")
		if t, _ := time.Parse(time.DateOnly, date); !d.first.Equal(first) {
			c.problem(event, "a day folder whose number does not fit its date", d.name, "should be "+tripDay(first, t))
		}
		if err := c.folder(event, d.name, date); err != nil {
			return err
		}
	}
	if len(days) == 0 {
		return c.folder(event, "", "")
	}
	return c.beside(event, entries)
}

// beside looks at what a trip has next to its day folders.
func (c *checker) beside(event string, entries []fs.DirEntry) error {
	for _, e := range entries {
		name := e.Name()
		switch {
		case e.IsDir() && dayDir.MatchString(name):
		case !e.IsDir():
			c.problem(event, "a file outside raw, jpeg and video", name, "")
		case kindDirs[strings.ToLower(name)]:
			c.problem(event, "outside the trip's day folders", name, "")
			if err := c.kind(event, name, ""); err != nil {
				return err
			}
		case strings.HasPrefix(strings.ToLower(name), "day"):
			c.problem(event, "a day folder that is not named day-NN_YYYY-MM-DD", name, "")
		default:
			if err := c.own(event, name); err != nil {
				return err
			}
		}
	}
	return nil
}

// folder looks at a folder that has raw, jpeg and video in it: an event or a day of a trip.
func (c *checker) folder(event, dir, day string) error {
	entries, err := visible(filepath.Join(c.root, event, dir))
	if err != nil {
		return err
	}
	if len(entries) == 0 {
		c.note(event, "an empty folder", dir)
	}
	for _, e := range entries {
		rel := filepath.Join(dir, e.Name())
		switch {
		case !e.IsDir():
			c.problem(event, "a file outside raw, jpeg and video", rel, "")
		case kindDirs[strings.ToLower(e.Name())]:
			if err := c.kind(event, rel, day); err != nil {
				return err
			}
		default:
			if err := c.own(event, rel); err != nil {
				return err
			}
		}
	}
	return nil
}

// kind looks at a raw, jpeg or video folder.
func (c *checker) kind(event, dir, day string) error {
	want := filepath.Base(dir)
	if want != strings.ToLower(want) {
		c.problem(event, "a folder's name has capitals", dir, "")
		want = strings.ToLower(want)
	}
	entries, err := visible(filepath.Join(c.root, event, dir))
	if err != nil {
		return err
	}
	if len(entries) == 0 {
		c.note(event, "an empty folder", dir)
	}
	sidecars := map[string]bool{}
	var xmls []string
	for _, e := range entries {
		rel := filepath.Join(dir, e.Name())
		full := filepath.Join(c.root, event, rel)
		ext := strings.ToLower(filepath.Ext(rel))
		if e.IsDir() {
			c.problem(event, "a folder inside "+want, rel, "")
			continue
		}
		if !e.Type().IsRegular() {
			c.problem(event, "a link in place of a file", rel, "")
			continue
		}
		if want == "video" && ext == ".xml" {
			xmls = append(xmls, rel)
			continue
		}
		kind, ok := kinds[ext]
		if !ok && e.Name() == "IDCLabelInfo.xml" {
			continue // Sony's Imaging Edge keeps its labels beside the raws
		}
		if !ok {
			c.problem(event, "a file that is no picture or video", rel, "")
			continue
		}
		if kind != want {
			c.problem(event, "a file in the wrong folder", rel, "belongs in "+kind)
		}
		info, err := e.Info()
		if err != nil {
			return err
		}
		if info.Size() == 0 {
			c.problem(event, "an empty file", rel, "")
			continue
		}
		s := shot{path: full, kind: kind, size: info.Size(), mtime: info.ModTime()}
		if kind == "video" {
			if s.sidecar = sidecar(full); s.sidecar != "" {
				sidecars[strings.ToLower(filepath.Base(s.sidecar))] = true
			}
		}
		c.shots = append(c.shots, filed{s, event, rel, day})
	}
	for _, x := range xmls {
		if !sidecars[strings.ToLower(filepath.Base(x))] {
			c.problem(event, "a video's XML without its video", x, "")
		}
	}
	return nil
}

// own looks at a folder the layout does not know, like `selected`: it is the owner's, and only
// links that lead nowhere are wrong in it.
func (c *checker) own(event, dir string) error {
	files := 0
	root := filepath.Join(c.root, event)
	err := filepath.WalkDir(filepath.Join(root, dir), func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() || strings.HasPrefix(d.Name(), ".") {
			return nil
		}
		files++
		if d.Type()&fs.ModeSymlink != 0 {
			if _, err := os.Stat(path); err != nil {
				rel, _ := filepath.Rel(root, path)
				c.problem(event, "a link that leads nowhere", rel, "")
			}
		}
		return nil
	})
	if files == 0 {
		c.note(event, "an empty folder", dir)
	} else {
		c.note(event, "a folder of your own", dir)
	}
	return err
}

func visible(dir string) ([]fs.DirEntry, error) {
	entries, err := os.ReadDir(dir)
	var out []fs.DirEntry
	for _, e := range entries {
		if !strings.HasPrefix(e.Name(), ".") {
			out = append(out, e)
		}
	}
	return out, err
}

// readDates reads what the camera wrote in each file, several at once.
func (c *checker) readDates() {
	bar := progress.Start("reading dates", len(c.shots), 0)
	defer bar.Done()
	next := make(chan int)
	var wg sync.WaitGroup
	for range min(runtime.NumCPU(), 8) {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for i := range next {
				s := &c.shots[i]
				var ok bool
				if s.taken, ok = taken(s.shot); !ok {
					s.doubt = noDate
				}
				bar.Next()
			}
		}()
	}
	for i := range c.shots {
		next <- i
	}
	close(next)
	wg.Wait()
}

// dates compares each file's date with where the file is.
func (c *checker) dates() {
	plain := map[string][]filed{}
	old := map[string]int{}
	c.unset()
	for _, s := range c.shots {
		m := dated.FindStringSubmatch(s.name())
		if m == nil {
			old[s.event]++
		}
		switch s.doubt {
		case "":
		case noDate:
			c.problem(s.event, s.doubt, s.rel, "")
			continue
		default:
			c.note(s.event, "a date that is "+s.doubt+", from a camera whose clock was not set", s.rel)
			continue
		}
		if m != nil && m[1] != s.taken.Format("20060102_150405") {
			c.problem(s.event, "a name with another time than the file's", s.rel, "taken "+s.taken.Format(time.DateTime))
		}
		if s.day == "" {
			plain[s.event] = append(plain[s.event], s)
		} else if s.shot.day() != s.day {
			c.problem(s.event, "a file in another day's folder", s.rel, "taken "+s.taken.Format(time.DateTime))
		}
	}
	for event, n := range old {
		c.note(event, "files named before the tool, without their time", strconv.Itoa(n))
	}
	for event, shots := range plain {
		c.together(event, shots)
	}
}

// unset marks the dates of a camera whose clock was not set: they say nothing about the folder.
func (c *checker) unset() {
	events := map[string][]int{}
	for i, s := range c.shots {
		if s.doubt == "" {
			events[s.event] = append(events[s.event], i)
		}
	}
	for _, at := range events {
		sort.Slice(at, func(i, j int) bool { return c.shots[at[i]].taken.Before(c.shots[at[j]].taken) })
		shots := make([]shot, len(at))
		for i, j := range at {
			shots[i] = c.shots[j].shot
		}
		doubtful(shots, wall(now()))
		for i, j := range at {
			c.shots[j].doubt = shots[i].doubt
		}
	}
}

// together finds what in an event, not a trip, is of other days than most of it.
func (c *checker) together(event string, shots []filed) {
	sort.Slice(shots, func(i, j int) bool { return shots[i].taken.Before(shots[j].taken) })
	var parts [][]filed
	for i, s := range shots {
		if i == 0 || midnight(s.taken).Sub(midnight(shots[i-1].taken)) > 24*time.Hour {
			parts = append(parts, nil)
		}
		parts[len(parts)-1] = append(parts[len(parts)-1], s)
	}
	most := 0
	for i, p := range parts {
		if len(p) > len(parts[most]) {
			most = i
		}
	}
	main := parts[most]
	span := main[0].shot.day()
	if last := main[len(main)-1].shot.day(); last != span {
		span += " to " + last
	}
	for i, p := range parts {
		if i == most {
			continue
		}
		for _, s := range p {
			c.problem(event, "a file of another day than the event, "+span, s.rel, "taken "+s.taken.Format(time.DateTime))
		}
	}
	m := eventDir.FindStringSubmatch(event)
	if said, is := m[1]+m[2], main[0].shot.day(); !strings.HasPrefix(is, said) {
		c.problem("", "an event of another date than its files", event, "they begin on "+is)
	}
}

// pairs notes a raw without its jpeg and the other way round, in folders that have both.
func (c *checker) pairs() {
	type place struct{ event, dir string }
	have := map[place]map[string]map[string]string{}
	for _, s := range c.shots {
		if s.kind == "video" {
			continue
		}
		p := place{s.event, filepath.Dir(filepath.Dir(s.rel))}
		if have[p] == nil {
			have[p] = map[string]map[string]string{"raw": {}, "jpeg": {}}
		}
		stem := strings.ToLower(strings.TrimSuffix(s.name(), filepath.Ext(s.rel)))
		have[p][s.kind][stem] = s.rel
	}
	for p, kinds := range have {
		for _, k := range [][2]string{{"raw", "jpeg"}, {"jpeg", "raw"}} {
			for stem, rel := range kinds[k[0]] {
				if _, ok := kinds[k[1]][stem]; !ok {
					c.note(p.event, "a "+k[0]+" without its "+k[1], rel)
				}
			}
		}
	}
}

// twice finds files that are in the library more than once, by content. Only those of the same
// size and time are read.
func (c *checker) twice() error {
	same := map[string][]filed{}
	for _, s := range c.shots {
		k := fmt.Sprint(s.kind, s.size, s.taken)
		same[k] = append(same[k], s)
	}
	for _, shots := range same {
		if len(shots) < 2 {
			continue
		}
		first := map[string]filed{}
		for _, s := range shots {
			hash, err := ingest.Hash(s.path)
			if err != nil {
				return err
			}
			if f, ok := first[hash]; ok {
				c.problem(s.event, "a file that is in the library twice", s.rel, "also "+filepath.Join(f.event, f.rel))
			} else {
				first[hash] = s
			}
		}
	}
	return nil
}

// print writes the findings, problems first, with a few examples of each unless all are wanted.
func (c *checker) print(out io.Writer, all bool) (problems int) {
	sort.SliceStable(c.findings, func(i, j int) bool {
		a, b := c.findings[i], c.findings[j]
		switch {
		case a.note != b.note:
			return b.note
		case a.where != b.where:
			return a.where < b.where
		case a.what != b.what:
			return a.what < b.what
		}
		return a.path < b.path
	})
	for i := 0; i < len(c.findings); {
		f := c.findings[i]
		n := i
		for n < len(c.findings) && c.findings[n].note == f.note && c.findings[n].where == f.where && c.findings[n].what == f.what {
			n++
		}
		level := "PROBLEM"
		if f.note {
			level = "note"
		} else {
			problems += n - i
		}
		where := f.where
		if where == "" {
			where = c.root
		}
		fmt.Fprintf(out, "%s  %s: %s (%d)\n", level, where, f.what, n-i)
		for j := i; j < n; j++ {
			if !all && j == i+5 {
				fmt.Fprintf(out, "    … and %d more\n", n-j)
				break
			}
			line := c.findings[j].path
			if more := c.findings[j].more; more != "" {
				line += "  (" + more + ")"
			}
			fmt.Fprintf(out, "    %s\n", line)
		}
		i = n
	}
	return problems
}

func newCheckCmd(o *options) *cobra.Command {
	var all bool
	cmd := &cobra.Command{
		Use:   "check",
		Short: "Whether the library is laid out as import does it",
		Long: `Compare the library with the layout import makes, and change nothing.

A problem is against the layout: a file in the wrong folder or day, one that is there twice, a
link that leads nowhere. A note is allowed, and there to be known: a name from before the tool,
a folder of your own, a raw without its jpeg. It fails when there is a problem.`,
		Args: cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			c, err := check(o.Library)
			if err != nil {
				return err
			}
			out := cmd.OutOrStdout()
			problems := c.print(out, all)
			fmt.Fprintf(out, "%d pictures and videos checked\n", len(c.shots))
			if problems > 0 {
				return fmt.Errorf("%d problems", problems)
			}
			return nil
		},
	}
	cmd.Flags().BoolVar(&all, "all", false, "list every file, not five of each kind")
	return cmd
}

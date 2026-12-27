// Command neusis-photos imports a camera's card into a library of events and keeps a second copy;
// the neusis core runs it as `neusis photos` (ADR-0055).
package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"text/tabwriter"
	"time"

	"github.com/charmbracelet/huh"
	"github.com/leoank/neusis/cli/internal/ingest"
	"github.com/leoank/neusis/cli/internal/progress"
	"github.com/leoank/neusis/cli/internal/run"
	"github.com/spf13/cobra"
)

// version is overridden at build time via -ldflags.
var version = "dev"

// Replaced in tests.
var (
	now     = time.Now
	eject   = ingest.Eject
	askName = askEventName
)

type options struct {
	Library string `json:"library"`
	Backup  string `json:"backup"`
	from    string
}

func newRootCmd() *cobra.Command {
	var o options
	cmd := &cobra.Command{
		Use:         "neusis-photos",
		Annotations: map[string]string{cobra.CommandDisplayNameAnnotation: "neusis photos"},
		Short:       "Import a camera's card into events, with a second copy",
		Long: `Import a camera's card into a library of events, and keep a second copy of them.

It only ever copies from the card, checks each copy, and never replaces a file. What was
imported is remembered, so a picture you threw away does not come back. The card is yours to
format, in the camera, once status says that it is safe.`,
		PersistentPreRunE: func(cmd *cobra.Command, _ []string) error { return o.load(cmd) },
	}
	cmd.PersistentFlags().StringVar(&o.Library, "library", "", "the folder of the events (default: neusis.photos.library)")
	cmd.PersistentFlags().StringVar(&o.Backup, "backup", "", "the folder of the second copies (default: neusis.photos.backup)")
	cmd.PersistentFlags().StringVar(&o.from, "from", "", "the card, or a folder (default: the mounted card with a DCIM folder)")
	cmd.AddCommand(newStatusCmd(&o), newCheckCmd(&o), newImportCmd(&o), newBackupCmd(&o))
	return cmd
}

// load fills what no flag gave from the file the home module writes.
func (o *options) load(cmd *cobra.Command) error {
	dir, err := os.UserHomeDir()
	if err != nil {
		return err
	}
	config := os.Getenv("XDG_CONFIG_HOME")
	if config == "" {
		config = filepath.Join(dir, ".config")
	}
	var file options
	text, err := os.ReadFile(filepath.Join(config, "neusis", "photos.json"))
	if err == nil {
		err = json.Unmarshal(text, &file)
	}
	if err != nil && !errors.Is(err, fs.ErrNotExist) {
		return fmt.Errorf("photos.json: %w", err)
	}
	if o.Library == "" {
		o.Library = file.Library
	}
	if o.Backup == "" {
		o.Backup = file.Backup
	}
	if o.Library == "" {
		o.Library = filepath.Join(dir, "Pictures")
	}
	return nil
}

// card is the folder to import from, "" when there is none.
func (o *options) card() (string, error) {
	if o.from != "" {
		_, err := os.Stat(o.from)
		return o.from, err
	}
	switch found := ingest.Volumes(isCamera); len(found) {
	case 0:
		return "", nil
	case 1:
		return found[0], nil
	default:
		return "", fmt.Errorf("more than one card is mounted: %s; say which with --from", strings.Join(found, ", "))
	}
}

// split parts a card's shots in those to import and those that are known. at has where each
// known one is in the library, "" for one that is not there any more.
func split(l *library, shots []shot) (fresh []shot, at []string, err error) {
	bar := progress.Start("comparing the card with the library", len(shots), 0)
	defer bar.Done()
	for _, s := range shots {
		rel, ok, err := l.known(s)
		bar.Next()
		if err != nil {
			return nil, nil, err
		}
		if ok {
			at = append(at, rel)
		} else {
			fresh = append(fresh, s)
		}
	}
	return fresh, at, nil
}

func newStatusCmd(o *options) *cobra.Command {
	return &cobra.Command{
		Use:   "status",
		Short: "What is new on the card, what has no second copy, and whether the card is safe to format",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			out := cmd.OutOrStdout()
			card, err := o.card()
			if err != nil {
				return err
			}
			l, err := openLibrary(o.Library)
			if err != nil {
				return err
			}
			var b *second
			if o.Backup != "" {
				if b, err = openSecond(o.Backup); err != nil {
					return err
				}
			}
			if card == "" {
				fmt.Fprintln(out, "no camera card is mounted")
			} else if err := cardStatus(cmd.Context(), out, l, b, card); err != nil {
				return err
			}
			fmt.Fprintln(out)
			return libraryStatus(cmd.Context(), out, l, b)
		},
	}
}

func cardStatus(ctx context.Context, out io.Writer, l *library, b *second, card string) error {
	shots, others, err := scan(card, now())
	if err != nil {
		return err
	}
	fresh, at, err := split(l, shots)
	if err != nil {
		return err
	}
	fmt.Fprintf(out, "card %s: %s, %d of them new\n", card, count(shots), len(fresh))
	printDays(out, fresh)
	if len(others) > 0 {
		fmt.Fprintf(out, "%d other files, which import leaves: %s\n", len(others), some(card, others))
	}

	gone := 0
	rels := map[string]bool{}
	for _, rel := range at {
		if rel == "" {
			gone++
		} else {
			rels[rel] = true
		}
	}
	var not []string
	if len(fresh) > 0 {
		not = append(not, fmt.Sprintf("%d files are not imported", len(fresh)))
	}
	if len(others) > 0 {
		not = append(not, fmt.Sprintf("%d other files are only there", len(others)))
	}
	if b == nil {
		not = append(not, "no backup folder is set")
	} else {
		events, err := l.events()
		if err != nil {
			return err
		}
		tallies, err := l.compare(ctx, b, events, rels)
		if err != nil {
			return err
		}
		none, waiting := 0, 0
		for _, t := range tallies {
			none += len(t.missing) + len(t.changed)
			waiting += len(t.waiting)
		}
		if none > 0 {
			not = append(not, fmt.Sprintf("%d files have no second copy (neusis photos backup)", none))
		}
		if waiting > 0 {
			not = append(not, fmt.Sprintf("%d second copies are not uploaded yet", waiting))
		}
	}
	if _, err := os.Stat(filepath.Join(card, musicDir)); err == nil {
		fmt.Fprintln(out, "its Music folder is not looked at: neusis music status")
	}
	if len(not) > 0 {
		fmt.Fprintf(out, "NOT safe to format: %s\n", strings.Join(not, "; "))
		return nil
	}
	fmt.Fprintln(out, "safe to format, in the camera: all of it is imported and has a second copy")
	if gone > 0 {
		fmt.Fprintf(out, "  but for %d files that are not in the library any more; look first if you did not throw them away\n", gone)
	}
	return nil
}

func libraryStatus(ctx context.Context, out io.Writer, l *library, b *second) error {
	events, err := l.events()
	if err != nil {
		return err
	}
	if b == nil {
		fmt.Fprintf(out, "%d events in %s, with no backup folder\n", len(events), l.root)
		return nil
	}
	tallies, err := l.compare(ctx, b, events, nil)
	if err != nil {
		return err
	}
	w := tabwriter.NewWriter(out, 0, 0, 2, ' ', 0)
	fmt.Fprintln(w, "EVENT\tFILES\tBACKED UP\tUPLOADING\tCHANGED\tNO SECOND COPY")
	for _, e := range events {
		t := tallies[e]
		fmt.Fprintf(w, "%s\t%d\t%d\t%d\t%d\t%s\n", e, t.files, t.uploaded, len(t.waiting), len(t.changed), amount(len(t.missing), t.missingBytes))
	}
	return w.Flush()
}

func newImportCmd(o *options) *cobra.Command {
	var event, trip, days, first string
	var dryRun, keep bool
	cmd := &cobra.Command{
		Use:   "import",
		Short: "Copy what is new on the card into events",
		Long: `Copy what is new on the card into events, check it, and eject the card.

Days that follow each other are one event, and you are asked for its name; an empty one leaves
them on the card. --event or --trip puts everything into one, and --days says which days.`,
		Example: `  neusis photos import
  neusis photos import --event "Raksha bandhan" --days 2026-08-28
  neusis photos import --trip "Japan Trip"`,
		Args: cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			out := cmd.OutOrStdout()
			card, err := o.card()
			if err != nil {
				return err
			}
			if card == "" {
				return errors.New("no camera card is mounted; --from takes a folder")
			}
			l, err := openLibrary(o.Library)
			if err != nil {
				return err
			}
			l.dry = dryRun
			shots, _, err := scan(card, now())
			if err != nil {
				return err
			}
			if shots, err = within(shots, days); err != nil {
				return err
			}
			fresh, at, err := split(l, shots)
			if err != nil {
				return err
			}
			fmt.Fprintf(out, "%s: %s, %d new, %d imported before\n", card, count(shots), len(fresh), len(at))

			p := planner{l: l, taken: map[string]bool{}}
			left := 0
			switch {
			case len(fresh) == 0:
			case trip != "":
				err = p.trip(trip, first, fresh)
			case event != "":
				err = p.event(event, fresh)
			default:
				for _, g := range groups(fresh) {
					name, err := askName(g)
					if err != nil {
						return err
					}
					if name == "" {
						left += len(g.shots)
						continue
					}
					if err := p.event(name, g.shots); err != nil {
						return err
					}
				}
			}
			if err != nil {
				return err
			}
			if err := p.room(); err != nil {
				return err
			}
			for _, c := range p.copies {
				if c.shot.doubt != "" {
					fmt.Fprintf(out, "doubtful date, %s: %s, %s\n", c.shot.doubt, c.shot.name(), c.shot.day())
				}
			}
			if dryRun {
				for _, c := range p.copies {
					fmt.Fprintf(out, "%s -> %s\n", c.shot.name(), c.rel)
				}
				fmt.Fprintf(out, "nothing was copied; %d files would be\n", len(p.copies))
				return nil
			}
			if err := p.run(cmd.Context(), out); err != nil {
				return err
			}
			if left > 0 {
				fmt.Fprintf(out, "%d files stay on the card alone\n", left)
			}
			if o.from == "" && !keep {
				if err := eject(cmd.Context(), card); err != nil {
					return err
				}
				fmt.Fprintln(out, "the card is ejected")
			}
			if len(p.copies) > 0 {
				fmt.Fprintln(out, "do not format it yet: `neusis photos backup` makes the second copy, `neusis photos status` says when it is safe")
			}
			return nil
		},
	}
	cmd.Flags().StringVar(&event, "event", "", "the event everything new belongs to")
	cmd.Flags().StringVar(&trip, "trip", "", "the trip everything new belongs to, with a folder a day")
	cmd.Flags().StringVar(&first, "first-day", "", "day 1 of a new trip (default: the first new picture's)")
	cmd.Flags().StringVar(&days, "days", "", "only these days: 2026-08-28, or 2026-08-28..2026-08-30")
	cmd.Flags().BoolVar(&dryRun, "dry-run", false, "say what would be copied where")
	cmd.Flags().BoolVar(&keep, "no-eject", false, "leave the card mounted")
	cmd.MarkFlagsMutuallyExclusive("event", "trip")
	return cmd
}

func askEventName(g group) (string, error) {
	title := g.first().day()
	if last := g.last().day(); last != title {
		title += " to " + last
	}
	title += ": " + count(g.shots)
	if g.doubtful {
		title += ", with a doubtful date (" + g.first().doubt + ")"
	}
	var name string
	err := huh.NewInput().Title(title).Description("The event's name; empty leaves them on the card").
		Validate(validName).Value(&name).Run()
	return strings.TrimSpace(name), err
}

func validName(name string) error {
	if strings.ContainsAny(name, "/:") || strings.HasPrefix(name, ".") {
		return errors.New("a folder's name: no / or :, and no dot first")
	}
	return nil
}

func within(shots []shot, days string) ([]shot, error) {
	if days == "" {
		return shots, nil
	}
	from, to, ranged := strings.Cut(days, "..")
	if !ranged {
		to = from
	}
	for _, d := range []string{from, to} {
		if _, err := time.Parse(time.DateOnly, d); err != nil {
			return nil, fmt.Errorf("--days %s: a day is written 2026-08-28", days)
		}
	}
	var out []shot
	for _, s := range shots {
		if d := s.day(); d >= from && d <= to {
			out = append(out, s)
		}
	}
	return out, nil
}

type planned struct {
	shot shot
	rel  string
}

// planner gives every shot its place, then copies them.
type planner struct {
	l      *library
	copies []planned
	taken  map[string]bool
	bytes  int64
}

func (p *planner) put(s shot, dir string) {
	name := s.taken.Format("20060102_150405_") + s.name()
	full := ingest.Free(filepath.Join(p.l.root, dir, s.kind, name), p.taken)
	p.taken[strings.ToLower(full)] = true
	rel, _ := filepath.Rel(p.l.root, full)
	p.copies = append(p.copies, planned{s, rel})
	p.bytes += s.size
}

// earliest is the first shot whose date is not in doubt, or the first.
func earliest(shots []shot) shot {
	for _, s := range shots {
		if s.doubt == "" {
			return s
		}
	}
	return shots[0]
}

func (p *planner) event(name string, shots []shot) error {
	if err := validName(name); err != nil {
		return fmt.Errorf("%q: %w", name, err)
	}
	dir, err := p.l.eventFor(name, earliest(shots).taken)
	if err != nil {
		return err
	}
	for _, s := range shots {
		p.put(s, dir)
	}
	return nil
}

func (p *planner) trip(name, first string, shots []shot) error {
	if err := validName(name); err != nil {
		return fmt.Errorf("%q: %w", name, err)
	}
	start := midnight(earliest(shots).taken)
	dir, err := p.l.eventFor(name, start)
	if err != nil {
		return err
	}
	if day, ok := p.l.firstDay(dir); ok {
		start = day
	} else if first != "" {
		if start, err = time.Parse(time.DateOnly, first); err != nil {
			return fmt.Errorf("--first-day: %w", err)
		}
	}
	for _, s := range shots {
		switch {
		case s.doubt != "":
			p.put(s, filepath.Join(dir, "undated"))
		case s.taken.Before(start):
			return fmt.Errorf("%s was taken on %s, before the trip's first day, %s; leave it out with --days", s.name(), s.day(), start.Format(time.DateOnly))
		default:
			p.put(s, filepath.Join(dir, tripDay(start, s.taken)))
		}
	}
	return nil
}

// room fails when the disk cannot hold the copies and stay 5 GB from full.
func (p *planner) room() error {
	free, err := ingest.Space(p.l.root)
	if err != nil {
		return err
	}
	if free-p.bytes < 5e9 {
		return fmt.Errorf("%s are to be copied and the disk has %s", size(p.bytes), size(free))
	}
	return nil
}

func (p *planner) run(ctx context.Context, out io.Writer) error {
	var done int64
	started := time.Now()
	bar := progress.Start("importing", len(p.copies), p.bytes)
	defer bar.Done()
	for i, c := range p.copies {
		if err := ctx.Err(); err != nil {
			return err
		}
		full := filepath.Join(p.l.root, c.rel)
		// first, so that a video that is there has its sidecar
		if c.shot.sidecar != "" {
			if err := copySidecar(c.shot, full); err != nil {
				return err
			}
		}
		hash, err := ingest.Copy(c.shot.path, full, bar.Add)
		if err != nil {
			return fmt.Errorf("%w (%d of %d files are imported; run it again for the rest)", err, i, len(p.copies))
		}
		if err := p.l.ledger.Add(entry(c.shot, hash, c.rel)); err != nil {
			return err
		}
		done += c.shot.size
		bar.Next()
	}
	bar.Done()
	fmt.Fprintf(out, "%d files imported and checked, %s in %s\n", len(p.copies), size(done), time.Since(started).Round(time.Second))
	return nil
}

// copySidecar puts a video's XML beside it: 20260828_163646_C0107M01.XML. One left by an import
// that stopped is there already, and is the same.
func copySidecar(s shot, video string) error {
	stem := strings.TrimSuffix(s.name(), filepath.Ext(s.name()))
	end := strings.TrimPrefix(filepath.Base(s.sidecar), stem)
	_, err := ingest.Copy(s.sidecar, strings.TrimSuffix(video, filepath.Ext(video))+end, nil)
	if errors.Is(err, fs.ErrExist) {
		return nil
	}
	return err
}

func newBackupCmd(o *options) *cobra.Command {
	var dryRun bool
	cmd := &cobra.Command{
		Use:   "backup [event]...",
		Short: "Make the second copy of what has none",
		Long: `Copy the events' files that have no second copy into the backup folder; all events, or those
named. Nothing is deleted or replaced there. In a cloud's folder the app uploads them
afterwards: a terminal shows how far it is, which you may leave, and status says it later.`,
		RunE: func(cmd *cobra.Command, args []string) error {
			out := cmd.OutOrStdout()
			if o.Backup == "" {
				return errors.New("no backup folder: set neusis.photos.backup, or give --backup")
			}
			l, err := openLibrary(o.Library)
			if err != nil {
				return err
			}
			events, err := l.events()
			if err != nil {
				return err
			}
			if len(args) > 0 {
				if events, err = pick(events, args); err != nil {
					return err
				}
			}
			b, err := openSecond(o.Backup)
			if err != nil {
				return err
			}
			tallies, err := l.compare(cmd.Context(), b, events, nil)
			if err != nil {
				return err
			}
			var paths []string
			for _, e := range events {
				t := tallies[e]
				if len(t.missing) > 0 {
					fmt.Fprintf(out, "%s: %s to copy\n", e, amount(len(t.missing), t.missingBytes))
				}
				for _, rel := range t.changed {
					fmt.Fprintf(out, "changed since its copy, which is left as it is: %s\n", rel)
				}
				if dryRun {
					continue
				}
				bar := progress.Start("copying "+e, len(t.missing), t.missingBytes)
				defer bar.Done()
				for _, rel := range t.missing {
					if err := cmd.Context().Err(); err != nil {
						return err
					}
					path, _ := b.find(rel, 0)
					if err := b.add(cmd.Context(), filepath.Join(l.root, rel), path, bar.Add); err != nil {
						return err
					}
					paths = append(paths, path)
					bar.Next()
				}
				bar.Done()
			}
			fmt.Fprintf(out, "%d files copied to %s\n", len(paths), o.Backup)
			if progress.Terminal() {
				return watch(cmd.Context(), out, paths)
			}
			return nil
		},
	}
	cmd.Flags().BoolVar(&dryRun, "dry-run", false, "say how much would be copied")
	return cmd
}

// pick finds each name among the events, by the folder's name or without its date.
func pick(events, names []string) ([]string, error) {
	var out []string
	for _, n := range names {
		found := false
		for _, e := range events {
			if strings.EqualFold(e, n) || strings.EqualFold(eventDir.FindStringSubmatch(e)[3], n) {
				out, found = append(out, e), true
			}
		}
		if !found {
			return nil, fmt.Errorf("no event is called %q", n)
		}
	}
	return out, nil
}

func printDays(out io.Writer, shots []shot) {
	for i := 0; i < len(shots); {
		j := i
		for j < len(shots) && shots[j].day() == shots[i].day() && shots[j].doubt == shots[i].doubt {
			j++
		}
		line := fmt.Sprintf("  %s  %s", shots[i].day(), count(shots[i:j]))
		if shots[i].doubt != "" {
			line += "  doubtful date: " + shots[i].doubt
		}
		fmt.Fprintln(out, line)
		i = j
	}
}

func count(shots []shot) string {
	n := map[string]int{}
	var bytes int64
	for _, s := range shots {
		n[s.kind]++
		bytes += s.size
	}
	return fmt.Sprintf("%d raw, %d jpeg, %d video (%s)", n["raw"], n["jpeg"], n["video"], size(bytes))
}

func amount(files int, bytes int64) string {
	if files == 0 {
		return "0"
	}
	return fmt.Sprintf("%d files (%s)", files, size(bytes))
}

func size(n int64) string { return progress.Size(n) }

func some(root string, paths []string) string {
	var names []string
	for i, p := range paths {
		if i == 3 {
			names = append(names, "…")
			break
		}
		rel, _ := filepath.Rel(root, p)
		names = append(names, rel)
	}
	return strings.Join(names, ", ")
}

func main() { run.Main(newRootCmd(), version) }

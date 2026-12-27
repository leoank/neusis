// Command neusis-music looks after a library of songs and a music player's card; the neusis core runs it as
// `neusis music` (ADR-0055).
package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net"
	"os"
	"path/filepath"
	"slices"
	"time"

	"github.com/charmbracelet/huh"
	"github.com/leoank/neusis/cli/internal/progress"
	"github.com/leoank/neusis/cli/internal/run"
	"github.com/spf13/cobra"
)

// version is overridden at build time via -ldflags.
var version = "dev"

// Replaced in tests.
var (
	agreed = askWrite
	open   = newCatalogues
	told   = tellMPD
)

type options struct {
	Library string `json:"library"`
	card    string
}

func newRootCmd() *cobra.Command {
	var o options
	cmd := &cobra.Command{
		Use:         "neusis-music",
		Annotations: map[string]string{cobra.CommandDisplayNameAnnotation: "neusis music"},
		Short:       "A library of songs, and the card of a music player",
		Long: `Look after a library of songs, and copy between it and the card of a music player.

import adds what only the card has, export what only the library has, and nothing is ever deleted.
A song is known by its sound, so one with better tags is the same song: export brings it to the
card in the old one's place.`,
		PersistentPreRunE: func(*cobra.Command, []string) error { return o.load() },
	}
	cmd.PersistentFlags().StringVar(&o.Library, "library", "", "the folder of the songs (default: neusis.music.library)")
	cmd.PersistentFlags().StringVar(&o.card, "card", "", "the player's card, with its songs in Music (default: the mounted card that has some)")
	cmd.AddCommand(newStatusCmd(&o), newImportCmd(&o), newTagCmd(&o), newOrganizeCmd(&o), newExportCmd(&o))
	return cmd
}

// load fills what no flag gave from the file the home module writes.
func (o *options) load() error {
	if o.Library != "" {
		return nil
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return err
	}
	config := os.Getenv("XDG_CONFIG_HOME")
	if config == "" {
		config = filepath.Join(home, ".config")
	}
	text, err := os.ReadFile(filepath.Join(config, "neusis", "music.json"))
	if err == nil {
		err = json.Unmarshal(text, o)
	}
	if err != nil && !errors.Is(err, fs.ErrNotExist) {
		return fmt.Errorf("music.json: %w", err)
	}
	if o.Library == "" {
		o.Library = filepath.Join(home, "Music")
	}
	return nil
}

func newTagCmd(o *options) *cobra.Command {
	var t tagger
	var country string
	var dryRun, yes bool
	cmd := &cobra.Command{
		Use:   "tag [file or folder]...",
		Short: "Fill in missing tags and covers, or refresh them",
		Long: `Fill in the tags and covers that songs do not have, and make covers plain enough for a small
player: a baseline JPEG of at most --cover-size. All of the library, or the files and folders
named. FLAC, Opus and Ogg Vorbis.

A song is found by its ISRC at Deezer, and by title and album at iTunes; only a recording of the
same length counts. --refresh also replaces the artists, the album artist, the genre and the
cover, and takes a song out of a later compilation back to its own album.

You see what would change and are asked before anything is written. Titles, lyrics and tags that
no catalogue has stay, and a file is only replaced once its sound is seen to be the same.`,
		Example: `  neusis music tag --dry-run
  neusis music tag --refresh ~/Music/Rockstar`,
		RunE: func(cmd *cobra.Command, args []string) error {
			if t.size < 100 {
				return errors.New("--cover-size: at least 100")
			}
			if len(args) == 0 {
				args = []string{o.Library}
			}
			cache, err := os.UserCacheDir()
			if err != nil {
				return err
			}
			t.from = open(country, filepath.Join(cache, "neusis", "music"))
			return t.run(cmd.Context(), cmd.OutOrStdout(), args, dryRun, yes)
		},
	}
	cmd.Flags().BoolVar(&t.refresh, "refresh", false, "replace artists, album artist, genre and cover too")
	cmd.Flags().IntVar(&t.size, "cover-size", 1000, "the largest cover, in pixels a side")
	cmd.Flags().StringVar(&country, "country", "IN", "the country whose iTunes catalogue is asked")
	cmd.Flags().BoolVar(&dryRun, "dry-run", false, "say what would change")
	cmd.Flags().BoolVar(&yes, "yes", false, "write without asking")
	return cmd
}

func (t *tagger) run(ctx context.Context, out io.Writer, paths []string, dryRun, yes bool) error {
	files, err := findSongs(paths)
	if err != nil {
		return err
	}
	var changes []change
	var failed []error
	bar := progress.Start("asking the catalogues", len(files), 0)
	defer bar.Done()
	for _, f := range files {
		s, err := readSong(f)
		if err == nil {
			var c change
			if c, err = t.plan(ctx, s); err == nil {
				changes = append(changes, c)
			}
		}
		if ctx.Err() != nil {
			return ctx.Err()
		}
		if err != nil {
			failed = append(failed, fmt.Errorf("%s: %w", filepath.Base(f), err))
		}
		bar.Next()
	}
	bar.Done()
	agree(changes, t.refresh)

	unknown := 0
	for _, c := range changes {
		if c.why != "" {
			unknown++
		}
		if c.empty() && c.why == "" {
			continue
		}
		fmt.Fprintln(out, c.song.path)
		c.print(out)
		if c.why != "" {
			fmt.Fprintf(out, "  %s\n", c.why)
		}
	}
	changes = slices.DeleteFunc(changes, change.empty)
	fmt.Fprintf(out, "%d songs, %d to change, %d that no catalogue has\n", len(files), len(changes), unknown)
	if len(changes) > 0 && !dryRun {
		ok := yes
		if !ok {
			if ok, err = agreed(len(changes)); err != nil {
				return err
			}
		}
		if ok {
			n := 0
			bar := progress.Start("writing tags", len(changes), 0)
			defer bar.Done()
			for _, c := range changes {
				if err := ctx.Err(); err != nil {
					return err
				}
				if err := c.song.write(c.tags, c.cover); err != nil {
					failed = append(failed, err)
					continue
				}
				n++
				bar.Next()
			}
			bar.Done()
			fmt.Fprintf(out, "%d songs are changed\n", n)
			told(ctx)
		}
	}
	return errors.Join(failed...)
}

func askWrite(n int) (bool, error) {
	var ok bool
	err := huh.NewConfirm().Title(fmt.Sprintf("Write this for %d songs?", n)).Value(&ok).Run()
	return ok, err
}

// tellMPD has a music player daemon on this machine read the changed files; there may be none.
func tellMPD(ctx context.Context) {
	d := net.Dialer{Timeout: time.Second}
	conn, err := d.DialContext(ctx, "tcp", "localhost:6600")
	if err != nil {
		return
	}
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(2 * time.Second))
	fmt.Fprint(conn, "update\nclose\n")
	_, _ = io.Copy(io.Discard, conn)
}

func main() { run.Main(newRootCmd(), version) }

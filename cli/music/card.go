package main

import (
	"errors"
	"fmt"
	"io"
	"io/fs"
	"maps"
	"os"
	"path/filepath"
	"slices"
	"strings"

	"github.com/leoank/neusis/cli/internal/ingest"
	"github.com/leoank/neusis/cli/internal/progress"
	"github.com/spf13/cobra"
)

const ledgerName = ".neusis-music.jsonl"

// place is the songs in one place, each by its sound.
type place struct {
	root string
	at   map[string]string // relative to root, by the sound's hash
}

// both are the library and the card.
type both struct {
	library, card place
	// what was ever imported or exported, so that a song removed on one side does not come back
	ledger *ingest.Ledger
}

func isPlayer(root string) bool {
	songs, err := filepath.Glob(filepath.Join(root, "Music", "*"))
	if err != nil {
		return false
	}
	return slices.ContainsFunc(songs, func(path string) bool {
		info, err := os.Stat(path)
		return err == nil && !strings.HasPrefix(info.Name(), ".") && (info.IsDir() || isSong(info.Name()))
	})
}

// cardRoot is the folder of songs on the card.
func (o *options) cardRoot() (string, error) {
	root := o.card
	if root == "" {
		switch found := ingest.Volumes(isPlayer); len(found) {
		case 0:
			return "", errors.New("no card with songs in Music is mounted; say which with --card, as for one just formatted")
		case 1:
			root = found[0]
		default:
			return "", fmt.Errorf("more than one card is mounted: %s; say which with --card", strings.Join(found, ", "))
		}
	}
	_, err := os.Stat(root)
	return filepath.Join(root, "Music"), err
}

func (o *options) both() (*both, error) {
	card, err := o.cardRoot()
	if err != nil {
		return nil, err
	}
	if _, err := os.Stat(o.Library); err != nil {
		return nil, err
	}
	b := &both{}
	if b.ledger, err = ingest.OpenLedger(filepath.Join(o.Library, ledgerName)); err != nil {
		return nil, err
	}
	if b.library, err = listen("library", o.Library, nil); err != nil {
		return nil, err
	}
	b.card, err = listen("card", card, b.ledger)
	return b, err
}

// listen finds the songs under root. A song of the card that the ledger knows is not read again.
func listen(what, root string, known *ingest.Ledger) (place, error) {
	p := place{root: root, at: map[string]string{}}
	// a card just formatted has no folder of songs yet
	if _, err := os.Stat(root); errors.Is(err, fs.ErrNotExist) {
		return p, nil
	}
	files, err := findSongs([]string{root})
	if err != nil {
		return p, err
	}
	bar := progress.Start("reading the "+what, len(files), 0)
	defer bar.Done()
	for _, f := range files {
		rel, err := filepath.Rel(root, f)
		if err != nil {
			return p, err
		}
		info, err := os.Stat(f)
		if err != nil {
			return p, err
		}
		hash := ""
		if known != nil {
			if e, ok := known.Seen(rel, info.Size(), info.ModTime()); ok {
				hash = e.Hash
			}
		}
		if hash == "" {
			if hash, err = audioHash(f); err != nil {
				return p, err
			}
		}
		bar.Next()
		// of two files with one sound the first stands for both
		if _, twice := p.at[hash]; !twice {
			p.at[hash] = rel
		}
	}
	return p, nil
}

func (p place) path(hash string) string { return filepath.Join(p.root, p.at[hash]) }

// toExport are the songs the card lacks, new ones and those it had once. A card without any song
// was formatted, or is another one, and is to have them all.
func (b *both) toExport() (fresh, gone []string) {
	lacks := b.library.lacks(b.card)
	if len(b.card.at) == 0 {
		return lacks, nil
	}
	return b.removed(lacks)
}

// bytes is how large songs of p are together.
func (p place) bytes(hashes []string) int64 {
	var n int64
	for _, h := range hashes {
		// one that is gone is noticed when it is copied
		if info, err := os.Stat(p.path(h)); err == nil {
			n += info.Size()
		}
	}
	return n
}

// lacks are the songs of p that other has not, in the order of their paths.
func (p place) lacks(other place) []string {
	var out []string
	for _, h := range slices.SortedFunc(maps.Keys(p.at), func(a, b string) int { return strings.Compare(p.at[a], p.at[b]) }) {
		if _, ok := other.at[h]; !ok {
			out = append(out, h)
		}
	}
	return out
}

// removed parts songs in those that are new to the other side, and those it had once.
func (b *both) removed(hashes []string) (fresh, gone []string) {
	for _, h := range hashes {
		if _, ok := b.ledger.Has(h); ok {
			gone = append(gone, h)
		} else {
			fresh = append(fresh, h)
		}
	}
	return fresh, gone
}

// retagged are the songs that both sides have, with other tags or another cover.
func (b *both) retagged() ([]string, error) {
	var out []string
	bar := progress.Start("comparing tags", len(b.library.at), 0)
	defer bar.Done()
	for h := range b.library.at {
		bar.Next()
		if _, ok := b.card.at[h]; !ok {
			continue
		}
		mine, err := readSong(b.library.path(h))
		if err != nil {
			return nil, err
		}
		theirs, err := readSong(b.card.path(h))
		if err != nil {
			return nil, err
		}
		if !maps.EqualFunc(mine.tags, theirs.tags, slices.Equal[[]string]) || !slices.Equal(mine.cover, theirs.cover) {
			out = append(out, h)
		}
	}
	slices.SortFunc(out, func(x, y string) int { return strings.Compare(b.library.at[x], b.library.at[y]) })
	return out, nil
}

// remember writes down what the card has at rel, so that it need not be read again.
func (b *both) remember(hash, rel string) error {
	info, err := os.Stat(filepath.Join(b.card.root, rel))
	if err != nil {
		return err
	}
	return b.ledger.Add(ingest.Entry{Hash: hash, Size: info.Size(), Name: rel, ModTime: info.ModTime(), Path: b.library.at[hash]})
}

func list(out io.Writer, title string, p place, hashes []string) {
	if len(hashes) == 0 {
		return
	}
	fmt.Fprintf(out, "%s: %d\n", title, len(hashes))
	for _, h := range hashes {
		fmt.Fprintf(out, "  %s\n", p.at[h])
	}
}

func newStatusCmd(o *options) *cobra.Command {
	return &cobra.Command{
		Use:   "status",
		Short: "What only the card has, what only the library has, and what has other tags",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			out := cmd.OutOrStdout()
			b, err := o.both()
			if err != nil {
				return err
			}
			differ, err := b.retagged()
			if err != nil {
				return err
			}
			fmt.Fprintf(out, "%d songs in %s, %d on the card, %s\n", len(b.library.at), b.library.root, len(b.card.at), b.card.root)
			fresh, gone := b.removed(b.card.lacks(b.library))
			list(out, "only on the card, for import", b.card, fresh)
			list(out, "only on the card, removed from the library", b.card, gone)
			fresh, gone = b.toExport()
			list(out, "only in the library, for export", b.library, fresh)
			list(out, "only in the library, removed from the card", b.library, gone)
			list(out, "with other tags or another cover, for export", b.library, differ)
			return nil
		},
	}
}

func newImportCmd(o *options) *cobra.Command {
	var dryRun bool
	cmd := &cobra.Command{
		Use:   "import",
		Short: "Copy the songs that only the card has into the library",
		Long: `Copy the songs that only the card has into the library, in the folders they are in there, and
check each copy. Nothing is replaced, and the card is not changed. A song that was imported and
then removed from the library does not come back.`,
		Args: cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			out := cmd.OutOrStdout()
			b, err := o.both()
			if err != nil {
				return err
			}
			fresh, _ := b.removed(b.card.lacks(b.library))
			if dryRun {
				list(out, "to import", b.card, fresh)
				return nil
			}
			if err := room(b.library.root, b.card, fresh); err != nil {
				return err
			}
			bar := progress.Start("importing", len(fresh), b.card.bytes(fresh))
			defer bar.Done()
			for _, h := range fresh {
				if err := cmd.Context().Err(); err != nil {
					return err
				}
				dest := ingest.Free(filepath.Join(b.library.root, b.card.at[h]), nil)
				if _, err := ingest.Copy(b.card.path(h), dest, bar.Add); err != nil {
					return err
				}
				if b.library.at[h], err = filepath.Rel(b.library.root, dest); err != nil {
					return err
				}
				bar.Next()
			}
			bar.Done()
			// those that were on both sides before are remembered too
			for h, rel := range b.card.at {
				if _, here := b.library.at[h]; here {
					if info, err := os.Stat(b.card.path(h)); err != nil {
						return err
					} else if _, ok := b.ledger.Seen(rel, info.Size(), info.ModTime()); ok {
						continue
					}
					if err := b.remember(h, rel); err != nil {
						return err
					}
				}
			}
			fmt.Fprintf(out, "%d songs imported and checked, %d were there\n", len(fresh), len(b.card.at)-len(b.card.lacks(b.library))-len(fresh))
			if len(fresh) > 0 {
				told(cmd.Context())
			}
			return nil
		},
	}
	cmd.Flags().BoolVar(&dryRun, "dry-run", false, "say what would be copied")
	return cmd
}

func newExportCmd(o *options) *cobra.Command {
	var dryRun, yes bool
	cmd := &cobra.Command{
		Use:   "export",
		Short: "Copy new and retagged songs to the card",
		Long: `Copy the songs that only the library has to the card, and those whose tags or cover differ in the
place of the card's. You see what would be written and are asked first.

A song on the card is replaced only by one with the same sound, and stays until the new one is
read back and found right. Nothing else on the card is touched, and nothing is deleted.`,
		Args: cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			out := cmd.OutOrStdout()
			b, err := o.both()
			if err != nil {
				return err
			}
			differ, err := b.retagged()
			if err != nil {
				return err
			}
			fresh, _ := b.toExport()
			list(out, "new on the card", b.library, fresh)
			list(out, "in the place of the card's, for its tags or cover", b.card, differ)
			n := len(fresh) + len(differ)
			if n == 0 || dryRun {
				fmt.Fprintf(out, "nothing was written; %d songs are to be\n", n)
				return nil
			}
			if err := room(filepath.Dir(b.card.root), b.library, fresh); err != nil {
				return err
			}
			if !yes {
				if ok, err := agreed(n); err != nil || !ok {
					return err
				}
			}
			all := append(fresh, differ...)
			bar := progress.Start("writing to the card", n, b.library.bytes(all))
			defer bar.Done()
			for i, h := range all {
				if err := cmd.Context().Err(); err != nil {
					return err
				}
				write, rel := ingest.Replace, b.card.at[h]
				if i < len(fresh) {
					write = ingest.Copy
					dest := ingest.Free(filepath.Join(b.card.root, b.library.at[h]), nil)
					if rel, err = filepath.Rel(b.card.root, dest); err != nil {
						return err
					}
				}
				if _, err := write(b.library.path(h), filepath.Join(b.card.root, rel), bar.Add); err != nil {
					return err
				}
				if err := b.remember(h, rel); err != nil {
					return err
				}
				bar.Next()
			}
			bar.Done()
			fmt.Fprintf(out, "%d songs written and checked; eject the card before you take it out\n", n)
			return nil
		},
	}
	cmd.Flags().BoolVar(&dryRun, "dry-run", false, "say what would be written")
	cmd.Flags().BoolVar(&yes, "yes", false, "write without asking")
	return cmd
}

// room fails when the songs do not fit where they go.
func room(to string, from place, hashes []string) error {
	need := from.bytes(hashes)
	free, err := ingest.Space(to)
	// a little over, for a song that is replaced is there twice for a moment
	if err == nil && need+(100<<20) > free {
		return fmt.Errorf("%s has %d MB free, and %d MB are to be copied", to, free/1e6, need/1e6)
	}
	return err
}

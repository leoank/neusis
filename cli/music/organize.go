package main

import (
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"

	"github.com/leoank/neusis/cli/internal/ingest"
	"github.com/spf13/cobra"
)

var (
	soundtrack = regexp.MustCompile(`(?i)\s*[(\[][^)\]]*soundtrack[^)\]]*[)\]]`)
	numbered   = regexp.MustCompile(`-\d+(\.[a-z]+)$`)
	// what a card's file system does not take in a name
	unsafe = strings.NewReplacer("/", "-", ":", " -", "\\", "-", "|", "-", `"`, "'", "<", "", ">", "", "*", "", "?", "")
)

func fileName(s string) string {
	return strings.TrimLeft(strings.Join(strings.Fields(unsafe.Replace(s)), " "), ".")
}

// home is where a song belongs: `Rockstar (2011)/04. Kun Faya Kun.flac`, by album as a film's songs
// have a singer each, and `Singles/Anuv Jain - Inaam.flac` for one that is an album of its own.
// It is "" for a song whose tags do not say.
func home(s song) string {
	title, album := fileName(s.tag("TITLE")), fileName(soundtrack.ReplaceAllString(s.tag("ALBUM"), ""))
	artist, _, _ := strings.Cut(s.tag("ARTIST"), ";")
	artist = fileName(artist)
	ext := strings.ToLower(filepath.Ext(s.path))
	n, of, _ := strings.Cut(s.tag("TRACKNUMBER"), "/")
	switch {
	case title == "" || album == "":
		return ""
	case of == "1":
		if artist == "" {
			return ""
		}
		return filepath.Join("Singles", artist+" - "+title+ext)
	}
	if date := s.tag("DATE"); len(date) >= 4 {
		album += " (" + date[:4] + ")"
	}
	if n != "" {
		title = fmt.Sprintf("%02s. %s", n, title)
	}
	return filepath.Join(album, title+ext)
}

func newOrganizeCmd(o *options) *cobra.Command {
	var dryRun, yes bool
	cmd := &cobra.Command{
		Use:   "organize",
		Short: "Name the library's songs and folders after their tags",
		Long: `Move the library's songs to where their tags say: "Rockstar (2011)/04. Kun Faya Kun.flac", and
"Singles/Anuv Jain - Inaam.flac" for a song that is an album of its own. You see the moves and
are asked first. Nothing is replaced; a folder that is left empty is removed.`,
		Args: cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			out := cmd.OutOrStdout()
			files, err := findSongs([]string{o.Library})
			if err != nil {
				return err
			}
			type move struct{ from, to string }
			var moves []move
			taken := map[string]bool{}
			for _, f := range files {
				s, err := readSong(f)
				if err != nil {
					return err
				}
				rel := home(s)
				if rel == "" {
					fmt.Fprintf(out, "%s stays: its tags do not say where it belongs\n", f)
					continue
				}
				to := filepath.Join(o.Library, rel)
				if to != f {
					to = ingest.Free(to, taken)
					// one that made way for another song before stays where it is
					if numbered.ReplaceAllString(f, "$1") == numbered.ReplaceAllString(to, "$1") {
						to = f
					}
				}
				taken[strings.ToLower(to)] = true
				if to != f {
					moves = append(moves, move{f, to})
					fmt.Fprintf(out, "%s\n  -> %s\n", strings.TrimPrefix(f, o.Library+"/"), strings.TrimPrefix(to, o.Library+"/"))
				}
			}
			fmt.Fprintf(out, "%d songs, %d to move\n", len(files), len(moves))
			if len(moves) == 0 || dryRun {
				return nil
			}
			if !yes {
				if ok, err := agreed(len(moves)); err != nil || !ok {
					return err
				}
			}
			for _, m := range moves {
				if err := os.MkdirAll(filepath.Dir(m.to), 0o755); err != nil {
					return err
				}
				// a link fails when the name is taken, where a rename would replace the file
				if err := os.Link(m.from, m.to); err != nil {
					return err
				}
				if err := os.Remove(m.from); err != nil {
					return err
				}
				// fails unless the folder is empty
				if dir := filepath.Dir(m.from); dir != filepath.Clean(o.Library) {
					_ = os.Remove(dir)
				}
			}
			fmt.Fprintf(out, "%d songs moved\n", len(moves))
			told(cmd.Context())
			return nil
		},
	}
	cmd.Flags().BoolVar(&dryRun, "dry-run", false, "say what would move")
	cmd.Flags().BoolVar(&yes, "yes", false, "move without asking")
	return cmd
}

package main

import (
	"bytes"
	"os"
	"path/filepath"
	"testing"
)

func TestHome(t *testing.T) {
	for _, c := range []struct{ title, album, artist, date, track, want string }{
		{"Mora Piya", "Raajneeti (Original Motion Picture Soundtrack)", "A; B", "2010-05-10", "2/8", "Raajneeti (2010)/02. Mora Piya.flac"},
		{"Sparkle - movie ver.", "Your Name.", "R", "2016", "24/27", "Your Name. (2016)/24. Sparkle - movie ver..flac"},
		{`Queen (From "Lokah: 1")`, "Queen", "Jakes; Zeba", "2025", "1/1", "Singles/Jakes - Queen (From 'Lokah - 1').flac"},
		{"What/Why? | Live", "..Hits", "R", "", "", "Hits/What-Why - Live.flac"},
		{"", "Hits", "R", "2010", "1/2", ""},
		{"Song", "", "R", "2010", "1/2", ""},
	} {
		s := song{path: "x.FLAC", tags: map[string][]string{
			"TITLE": {c.title}, "ALBUM": {c.album}, "ARTIST": {c.artist}, "DATE": {c.date}, "TRACKNUMBER": {c.track},
		}}
		if got := home(s); got != c.want {
			t.Errorf("%s: %q, not %q", c.title, got, c.want)
		}
	}
}

func TestOrganizeMovesAndReplacesNothing(t *testing.T) {
	library := t.TempDir()
	put(t, "song.flac", filepath.Join(library, "Old", "a.flac"))
	put(t, "song.flac", filepath.Join(library, "b.flac"))
	put(t, "progressive.jpg", filepath.Join(library, "Kept", "cover.jpg"))
	put(t, "song.opus", filepath.Join(library, "Kept", "c.opus"))
	must(t, library, library, "3 songs, 3 to move", "organize", "--dry-run")
	if files, _ := findSongs([]string{filepath.Join(library, "Old")}); len(files) != 1 {
		t.Fatal("a dry run moved a song")
	}
	must(t, library, library, "3 songs moved", "organize", "--yes")
	for name, was := range map[string]string{"Dream Song.flac": "song.flac", "Dream Song-2.flac": "song.flac", "Dream Song.opus": "song.opus"} {
		if !bytes.Equal(read(t, filepath.Join(library, "A Film", name)), read(t, filepath.Join("testdata", was))) {
			t.Errorf("%s is another song", name)
		}
	}
	if _, err := os.Stat(filepath.Join(library, "Old")); err == nil {
		t.Error("the empty folder is left")
	}
	if _, err := os.Stat(filepath.Join(library, "Kept", "cover.jpg")); err != nil {
		t.Error("a folder that was not empty is gone")
	}
	must(t, library, library, "3 songs, 0 to move", "organize", "--yes")
}

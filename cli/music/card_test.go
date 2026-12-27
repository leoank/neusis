package main

import (
	"bytes"
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// sides are a library with one song and a card with that one and another, of another sound.
func sides(t *testing.T) (library, card string) {
	t.Helper()
	library, card = t.TempDir(), t.TempDir()
	put(t, "song.flac", filepath.Join(library, "Mine.flac"))
	put(t, "song.flac", filepath.Join(card, "Music", "Same sound.flac"))
	put(t, "song.opus", filepath.Join(card, "Music", "Album", "Other.opus"))
	return library, card
}

func music(t *testing.T, library, card string, args ...string) (string, error) {
	t.Helper()
	was := told
	t.Cleanup(func() { told = was })
	told = func(context.Context) {}
	var out bytes.Buffer
	cmd := newRootCmd()
	cmd.SetOut(&out)
	cmd.SilenceErrors, cmd.SilenceUsage = true, true
	cmd.SetArgs(append(args, "--library", library, "--card", card))
	err := cmd.Execute()
	return out.String(), err
}

func must(t *testing.T, library, card, want string, args ...string) {
	t.Helper()
	out, err := music(t, library, card, args...)
	if err != nil || !strings.Contains(out, want) {
		t.Errorf("%v: lacks %q:\n%s (%v)", args, want, out, err)
	}
}

func retag(t *testing.T, path, genre string) {
	t.Helper()
	s, err := readSong(path)
	if err != nil {
		t.Fatal(err)
	}
	if err := s.write(map[string][]string{"GENRE": {genre}}, nil); err != nil {
		t.Fatal(err)
	}
}

func TestImportCopiesWhatOnlyTheCardHas(t *testing.T) {
	library, card := sides(t)
	must(t, library, card, "only on the card, for import: 1\n  Album/Other.opus", "status")
	must(t, library, card, "to import: 1", "import", "--dry-run")
	if files, _ := findSongs([]string{library}); len(files) != 1 {
		t.Fatalf("a dry run copied: %v", files)
	}
	must(t, library, card, "1 songs imported and checked, 1 were there", "import")
	if !bytes.Equal(read(t, filepath.Join(library, "Album", "Other.opus")), read(t, "testdata/song.opus")) {
		t.Error("the copy is another")
	}
	if files, _ := findSongs([]string{library}); len(files) != 2 {
		t.Errorf("the library has %v", files)
	}
	must(t, library, card, "0 songs imported", "import")
}

func TestARemovedSongDoesNotComeBack(t *testing.T) {
	library, card := sides(t)
	must(t, library, card, "1 songs imported", "import")
	if err := os.Remove(filepath.Join(library, "Album", "Other.opus")); err != nil {
		t.Fatal(err)
	}
	must(t, library, card, "0 songs imported", "import")
	must(t, library, card, "removed from the library: 1", "status")
	if err := os.Remove(filepath.Join(card, "Music", "Same sound.flac")); err != nil {
		t.Fatal(err)
	}
	must(t, library, card, "nothing was written; 0 songs", "export", "--yes")
	must(t, library, card, "removed from the card: 1", "status")
}

func TestExportReplacesOnlyTheSameSong(t *testing.T) {
	library, card := sides(t)
	mine, theirs := filepath.Join(library, "Mine.flac"), filepath.Join(card, "Music", "Same sound.flac")
	other := filepath.Join(card, "Music", "Album", "Other.opus")
	was := read(t, other)
	must(t, library, card, "nothing was written; 0 songs", "export", "--yes")
	retag(t, mine, "Bollywood")
	must(t, library, card, "for its tags or cover: 1\n  Same sound.flac", "export", "--dry-run")
	agreed = func(int) (bool, error) { return false, nil }
	defer func() { agreed = askWrite }()
	if _, err := music(t, library, card, "export"); err != nil {
		t.Error(err)
	}
	if s, _ := readSong(theirs); s.tag("GENRE") != "" {
		t.Fatal("it was written without a yes")
	}
	must(t, library, card, "1 songs written and checked", "export", "--yes")
	if !bytes.Equal(read(t, theirs), read(t, mine)) {
		t.Error("the card's song is not the library's")
	}
	if !bytes.Equal(read(t, other), was) {
		t.Error("another song was changed")
	}
	must(t, library, card, "nothing was written; 0 songs", "export", "--yes")
}

func TestExportAddsANewSongBesideAnotherOfItsName(t *testing.T) {
	library, card := sides(t)
	if err := os.Remove(filepath.Join(card, "Music", "Same sound.flac")); err != nil {
		t.Fatal(err)
	}
	// another sound under the same name
	b := read(t, "testdata/song.flac")
	b[len(b)-20]++
	theirs := filepath.Join(card, "Music", "Mine.flac")
	if err := os.WriteFile(theirs, b, 0o644); err != nil {
		t.Fatal(err)
	}
	must(t, library, card, "1 songs written", "export", "--yes")
	if !bytes.Equal(read(t, theirs), b) {
		t.Error("the other song was replaced")
	}
	if !bytes.Equal(read(t, filepath.Join(card, "Music", "Mine-2.flac")), read(t, "testdata/song.flac")) {
		t.Error("the new song is not beside it")
	}
}

func TestIsPlayer(t *testing.T) {
	_, card := sides(t)
	camera := t.TempDir()
	put(t, "song.flac", filepath.Join(camera, "Music", "._song.flac"))
	if !isPlayer(card) || isPlayer(camera) || isPlayer(t.TempDir()) {
		t.Error("a player's card is not told from another")
	}
}

func TestAFormattedCardGetsAllSongs(t *testing.T) {
	library, card := sides(t)
	must(t, library, card, "1 songs imported", "import")
	if err := os.RemoveAll(filepath.Join(card, "Music")); err != nil {
		t.Fatal(err)
	}
	must(t, library, card, "only in the library, for export: 2", "status")
	must(t, library, card, "2 songs written and checked", "export", "--yes")
	must(t, library, card, "nothing was written; 0 songs", "export", "--yes")
	if files, _ := findSongs([]string{filepath.Join(card, "Music")}); len(files) != 2 {
		t.Errorf("the card has %v", files)
	}
}

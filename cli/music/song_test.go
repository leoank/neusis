package main

import (
	"bytes"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"os"
	"path/filepath"
	"testing"
)

func read(t *testing.T, path string) []byte {
	t.Helper()
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return b
}

// put copies a file of testdata into a folder of the test's own.
func put(t *testing.T, name, dest string) string {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(dest), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(dest, read(t, filepath.Join("testdata", name)), 0o644); err != nil {
		t.Fatal(err)
	}
	return dest
}

func square(t *testing.T, side int) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, side, side))
	for i := range side {
		img.Set(i, i, color.RGBA{R: 200, A: 255})
	}
	var b bytes.Buffer
	if err := jpeg.Encode(&b, img, nil); err != nil {
		t.Fatal(err)
	}
	return b.Bytes()
}

func TestWriteChangesTagsAndCoverButNotTheSound(t *testing.T) {
	for _, name := range []string{"song.flac", "song.opus"} {
		dir := t.TempDir()
		path := put(t, name, filepath.Join(dir, name))
		sound, err := audioHash(path)
		if err != nil {
			t.Fatal(err)
		}
		s, err := readSong(path)
		if err != nil {
			t.Fatal(err)
		}
		if s.tag("TITLE") != "Dream Song" || s.cover != nil {
			t.Fatalf("%s: read %v", name, s.tags)
		}
		// a cover larger than a page of Ogg
		cover := square(t, 1500)
		if err := s.write(map[string][]string{"GENRE": {"Soundtrack"}, "ARTIST": {"Singer"}}, cover); err != nil {
			t.Fatal(err)
		}
		back, err := readSong(path)
		if err != nil {
			t.Fatal(err)
		}
		if back.tag("GENRE") != "Soundtrack" || back.tag("ARTIST") != "Singer" || back.tag("ISRC") != "XXA000000001" {
			t.Errorf("%s: tags are %v", name, back.tags)
		}
		if !bytes.Equal(back.cover, cover) {
			t.Errorf("%s: the cover is not the one written", name)
		}
		if again, err := audioHash(path); err != nil || again != sound {
			t.Errorf("%s: the sound's hash went from %s to %s (%v)", name, sound, again, err)
		}
		if left, _ := os.ReadDir(dir); len(left) != 1 {
			t.Errorf("%s: %d files are left in the folder", name, len(left))
		}
	}
}

func TestAudioHashSeesAnotherSound(t *testing.T) {
	for _, name := range []string{"song.flac", "song.opus"} {
		path := put(t, name, filepath.Join(t.TempDir(), name))
		was, err := audioHash(path)
		if err != nil {
			t.Fatal(err)
		}
		b := read(t, path)
		b[len(b)-20]++
		if err := os.WriteFile(path, b, 0o644); err != nil {
			t.Fatal(err)
		}
		if is, err := audioHash(path); err != nil || is == was {
			t.Errorf("%s: a changed byte of sound was not seen (%v)", name, err)
		}
	}
}

func TestFindSongsLeavesWhatAMacPutsOnACard(t *testing.T) {
	dir := t.TempDir()
	want := put(t, "song.flac", filepath.Join(dir, "Album", "01. Song.FLAC"))
	put(t, "song.flac", filepath.Join(dir, "Album", "._01. Song.FLAC"))
	put(t, "progressive.jpg", filepath.Join(dir, "Album", "cover.jpg"))
	got, err := findSongs([]string{dir, want})
	if err != nil || len(got) != 1 || got[0] != want {
		t.Errorf("found %v (%v)", got, err)
	}
}

func TestACoverIsMadePlain(t *testing.T) {
	var asPNG bytes.Buffer
	if err := png.Encode(&asPNG, image.NewRGBA(image.Rect(0, 0, 30, 20))); err != nil {
		t.Fatal(err)
	}
	for name, c := range map[string]struct {
		cover []byte
		plain bool
		w, h  int
	}{
		"baseline":    {square(t, 40), true, 40, 40},
		"too large":   {square(t, 200), false, 50, 50},
		"progressive": {read(t, "testdata/progressive.jpg"), false, 50, 37},
		"png":         {asPNG.Bytes(), false, 30, 20},
	} {
		if got := plainCover(c.cover, 50); got != c.plain {
			t.Errorf("%s: plain is %v", name, got)
		}
		out, err := makePlain(c.cover, 50)
		if err != nil {
			t.Fatal(name, err)
		}
		size, _, err := image.DecodeConfig(bytes.NewReader(out))
		if err != nil || size.Width != c.w || size.Height != c.h || !plainCover(out, 50) {
			t.Errorf("%s: became %dx%d (%v)", name, size.Width, size.Height, err)
		}
	}
	if plainCover([]byte("no picture"), 50) {
		t.Error("what is no picture is called plain")
	}
}

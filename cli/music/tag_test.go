package main

import (
	"bytes"
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// fake is a Deezer and an iTunes that know what the test says.
type fake struct {
	t             *testing.T
	track, album  string // Deezer's answers
	results       string // iTunes' results
	status, asked int
}

func (f *fake) open(string, string) *catalogues {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		f.asked++
		if f.status != 0 {
			w.WriteHeader(f.status)
			return
		}
		switch p := r.URL.Path; {
		case strings.HasPrefix(p, "/track/isrc:") && f.track == "":
			fmt.Fprint(w, `{"error":{"type":"DataException","message":"no data","code":800}}`)
		case strings.HasPrefix(p, "/track/isrc:"):
			fmt.Fprint(w, f.track)
		case strings.HasPrefix(p, "/album/"):
			fmt.Fprint(w, strings.ReplaceAll(f.album, "HOST", "http://"+r.Host))
		case p == "/search":
			fmt.Fprint(w, strings.ReplaceAll(`{"results":[`+f.results+`]}`, "HOST", "http://"+r.Host))
		case strings.HasPrefix(p, "/cover"):
			_, _ = w.Write(square(f.t, 300))
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	f.t.Cleanup(srv.Close)
	cache := f.t.TempDir()
	return &catalogues{country: "IN", deezer: &source{base: srv.URL, cache: cache}, itunes: &source{base: srv.URL, cache: cache}}
}

// tag runs `neusis music tag` on one song and returns what it printed and the song after it.
func (f *fake) tag(path string, args ...string) (string, song, error) {
	f.t.Helper()
	wasOpen, wasTold, wasAgreed := open, told, agreed
	f.t.Cleanup(func() { open, told, agreed = wasOpen, wasTold, wasAgreed })
	open = f.open
	told = func(context.Context) {}
	var out bytes.Buffer
	cmd := newRootCmd()
	cmd.SetOut(&out)
	cmd.SetArgs(append([]string{"tag", "--library", filepath.Dir(path)}, args...))
	cmd.SilenceErrors, cmd.SilenceUsage = true, true
	err := cmd.Execute()
	s, readErr := readSong(path)
	if readErr != nil {
		f.t.Fatal(readErr)
	}
	return out.String(), s, err
}

const (
	recording   = `{"id":1,"title":"Dream Song","duration":2,"track_position":9,"disk_number":1,"contributors":[{"name":"Singer"}],"album":{"id":7}}`
	compilation = `{"title":"Best of Everything","cover_xl":"HOST/cover/wrong","release_date":"2024-01-01","nb_tracks":50,"artist":{"name":"Various Artists"},"genres":{"data":[{"name":"Films"},{"name":"Film Scores"}]}}`
	original    = `{"title":"A Film","cover_xl":"HOST/cover/right","release_date":"2010-05-10","nb_tracks":8,"artist":{"name":"Composer"},"genres":{"data":[{"name":"Film Scores"}]}}`
	film        = `{"trackName":"Dream Song","collectionName":"A Film (Original Motion Picture Soundtrack)","collectionArtistName":"The Composer","primaryGenreName":"Bollywood","releaseDate":"2010-05-10T07:00:00Z","trackNumber":2,"trackCount":8,"discNumber":1,"discCount":1,"trackTimeMillis":2100,"artworkUrl100":"HOST/cover/100x100bb.jpg"}`
)

func here(t *testing.T) string {
	return put(t, "song.flac", filepath.Join(t.TempDir(), "Album", "song.flac"))
}

func want(t *testing.T, s song, tags map[string]string) {
	t.Helper()
	for k, v := range tags {
		if s.tag(k) != v {
			t.Errorf("%s is %q, not %q", k, s.tag(k), v)
		}
	}
}

func TestTagFillsWhatIsMissingAndLeavesTheRest(t *testing.T) {
	f := &fake{t: t, track: recording, album: compilation, results: film}
	out, s, err := f.tag(here(t), "--yes")
	if err != nil {
		t.Fatal(err, out)
	}
	want(t, s, map[string]string{
		"ALBUM": "A Film", "ARTIST": "Singer; Writer", // it had these
		"ALBUMARTIST": "The Composer", "GENRE": "Bollywood", "DATE": "2010-05-10", "TRACKNUMBER": "2/8", "DISCNUMBER": "",
	})
	if side(s.cover) != 300 {
		t.Errorf("the cover is %s", shape(s.cover))
	}
	asked := f.asked
	if out, _, err := f.tag(s.path, "--yes"); err != nil || !strings.Contains(out, "1 songs, 0 to change") || f.asked != asked {
		t.Errorf("a second run asked %d times and said %s (%v)", f.asked-asked, out, err)
	}
}

func TestTagRefreshReplacesArtistsButNotAnAlbumByACompilation(t *testing.T) {
	path := here(t)
	s, err := readSong(path)
	if err != nil {
		t.Fatal(err)
	}
	if err := s.write(map[string][]string{"DATE": {"2010"}, "GENRE": {"Other"}}, nil); err != nil {
		t.Fatal(err)
	}
	f := &fake{t: t, track: recording, album: compilation}
	_, s, err = f.tag(path, "--yes", "--refresh")
	if err != nil {
		t.Fatal(err)
	}
	want(t, s, map[string]string{"ARTIST": "Singer", "GENRE": "Film Scores", "ALBUM": "A Film", "ALBUMARTIST": "", "DATE": "2010"})
	if s.cover != nil {
		t.Error("it has the compilation's cover")
	}
}

func TestTagRefreshKeepsAnAlbumArtistSpeltAnotherWay(t *testing.T) {
	path := here(t)
	s, _ := readSong(path)
	if err := s.write(map[string][]string{"ALBUMARTIST": {"the-composer"}}, nil); err != nil {
		t.Fatal(err)
	}
	f := &fake{t: t, track: recording, album: original, results: film}
	_, s, err := f.tag(path, "--yes", "--refresh")
	if err != nil {
		t.Fatal(err)
	}
	want(t, s, map[string]string{"ALBUMARTIST": "the-composer"})
}

func TestTagRefreshTakesASongBackToItsOwnAlbum(t *testing.T) {
	path := here(t)
	s, _ := readSong(path)
	if err := s.write(map[string][]string{"ALBUM": {"Hits"}, "DATE": {"2016-07-07"}, "TRACKNUMBER": {"5/14"}}, nil); err != nil {
		t.Fatal(err)
	}
	// iTunes has it on the compilation too
	hits := strings.Replace(film, "A Film (Original Motion Picture Soundtrack)", "Hits", 1)
	f := &fake{t: t, track: recording, album: original, results: hits}
	if _, s, _ = f.tag(path, "--yes"); s.tag("ALBUM") != "Hits" {
		t.Error("without --refresh the album was replaced")
	}
	_, s, err := f.tag(path, "--yes", "--refresh")
	if err != nil {
		t.Fatal(err)
	}
	want(t, s, map[string]string{"ALBUM": "A Film", "DATE": "2010-05-10", "TRACKNUMBER": "9/8", "ALBUMARTIST": "Composer"})
}

func TestTagRefreshTwiceIsTagRefreshOnce(t *testing.T) {
	path := here(t)
	s, _ := readSong(path)
	if err := s.write(map[string][]string{"ALBUM": {"Hits"}, "DATE": {"2016-07-07"}, "TRACKNUMBER": {"5/14"}}, nil); err != nil {
		t.Fatal(err)
	}
	// iTunes has the film as well, with other words
	f := &fake{t: t, track: recording, album: original, results: film}
	_, s, err := f.tag(path, "--yes", "--refresh")
	if err != nil {
		t.Fatal(err)
	}
	want(t, s, map[string]string{"TRACKNUMBER": "2/8", "ALBUMARTIST": "The Composer", "GENRE": "Bollywood"})
	if out, _, err := f.tag(path, "--yes", "--refresh"); err != nil || !strings.Contains(out, "1 songs, 0 to change") {
		t.Errorf("the second time: %s (%v)", out, err)
	}
}

func TestTagTakesNoOtherRecording(t *testing.T) {
	longer := strings.Replace(film, `"trackTimeMillis":2100`, `"trackTimeMillis":9000`, 1)
	f := &fake{t: t, track: strings.Replace(recording, `"duration":2`, `"duration":9`, 1), album: original, results: longer}
	out, s, err := f.tag(here(t), "--yes")
	if err != nil || !strings.Contains(out, "no catalogue has it") || s.tag("GENRE") != "" {
		t.Errorf("%s (%v)", out, err)
	}
}

func TestTagWritesNothingUnlessAgreed(t *testing.T) {
	path := here(t)
	was := read(t, path)
	f := &fake{t: t, track: recording, album: original, results: film}
	out, _, err := f.tag(path, "--dry-run")
	if err != nil || !strings.Contains(out, "none -> Bollywood") {
		t.Errorf("%s (%v)", out, err)
	}
	agreed = func(int) (bool, error) { return false, nil }
	if _, _, err := f.tag(path); err != nil {
		t.Error(err)
	}
	if !bytes.Equal(read(t, path), was) {
		t.Error("the file was changed")
	}
}

func TestTagSaysWhenACatalogueFails(t *testing.T) {
	path := here(t)
	was := read(t, path)
	f := &fake{t: t, status: http.StatusInternalServerError}
	if _, _, err := f.tag(path, "--yes"); err == nil || !strings.Contains(err.Error(), "500") {
		t.Errorf("the error is %v", err)
	}
	if f.asked < 2 || !bytes.Equal(read(t, path), was) {
		t.Errorf("asked %d times", f.asked)
	}
}

func TestAnAlbumHasOneAlbumArtist(t *testing.T) {
	mk := func(album, year, has, gets string) change {
		c := change{song: song{tags: map[string][]string{"ALBUM": {album}, "DATE": {year}}}, tags: map[string][]string{}}
		if has != "" {
			c.song.tags["ALBUMARTIST"] = []string{has}
		}
		c.set("ALBUMARTIST", gets)
		return c
	}
	for _, refresh := range []bool{true, false} {
		c := []change{
			mk("Film", "2001-01-01", "", "Composer"), mk("Film", "2001", "", "Composer"),
			mk("Film", "2001", "Various", ""), mk("Film", "1980", "Another", ""),
		}
		agree(c, refresh)
		if got := c[2].tags["ALBUMARTIST"]; refresh != (len(got) == 1 && got[0] == "Composer") {
			t.Errorf("refresh %v: the third song gets %v", refresh, got)
		}
		if c[3].tags["ALBUMARTIST"] != nil {
			t.Error("another year's album of that name was changed")
		}
	}
}

func TestLibraryComesFromTheHomeModule(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("XDG_CONFIG_HOME", dir)
	if err := os.MkdirAll(filepath.Join(dir, "neusis"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "neusis", "music.json"), []byte(`{"library":"/srv/songs"}`), 0o644); err != nil {
		t.Fatal(err)
	}
	var o options
	if err := o.load(); err != nil || o.Library != "/srv/songs" {
		t.Errorf("%q (%v)", o.Library, err)
	}
}

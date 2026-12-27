package main

import (
	"bytes"
	"context"
	"fmt"
	"image"
	"io"
	"slices"
	"strings"
	"time"
)

// The tags that are written, in the order they are shown.
var written = []string{"TITLE", "ARTIST", "ALBUM", "ALBUMARTIST", "GENRE", "DATE", "TRACKNUMBER", "DISCNUMBER"}

// change is what a song would get. why is empty when a catalogue knows the song.
type change struct {
	song  song
	tags  map[string][]string
	cover []byte
	art   string // what happens to the cover, in words
	why   string
}

func (c change) empty() bool { return len(c.tags) == 0 && c.cover == nil }

func (c change) set(key, value string) {
	if value != "" && value != c.song.tag(key) {
		c.tags[key] = []string{value}
	}
}

// fill sets a tag the file does not have.
func (c change) fill(key, value string) {
	if c.song.tag(key) == "" {
		c.set(key, value)
	}
}

type tagger struct {
	from    *catalogues
	refresh bool
	size    int
}

// near is the difference in length two copies of one recording may have.
const near = 3 * time.Second

// plan asks the catalogues about a song and says what would change.
func (t *tagger) plan(ctx context.Context, s song) (change, error) {
	c := change{song: s, tags: map[string][]string{}}
	var exact *release
	var others []release
	if t.wanted(s) {
		var err error
		if isrc := s.tag("ISRC"); isrc != "" {
			if exact, err = t.from.byISRC(ctx, isrc); err != nil {
				return c, err
			}
			if exact != nil && !t.same(s, *exact) {
				exact = nil
			}
		}
		if s.tag("TITLE") != "" {
			if others, err = t.onAlbums(ctx, s, s.tag("ALBUM")); err != nil {
				return c, err
			}
		}
		if exact == nil && len(others) == 0 {
			c.why = "no catalogue has it"
		}
	}
	album, moved := pick(s, exact, others)
	if moved && t.refresh {
		// iTunes' word on its own album, as the next refresh would have it
		found, err := t.onAlbums(ctx, s, exact.album)
		if err != nil {
			return c, err
		}
		for i := range found {
			if sameName(found[i].album, exact.album) {
				album, others = &found[i], found
				break
			}
		}
	}
	t.tags(c, exact, album, others, moved)
	return c, t.art(ctx, &c, album, moved)
}

// onAlbums is every release iTunes has of a song's recording, asked with an album's name.
func (t *tagger) onAlbums(ctx context.Context, s song, album string) ([]release, error) {
	found, err := t.from.byName(ctx, s.tag("TITLE"), album)
	return slices.DeleteFunc(found, func(r release) bool {
		return !sameName(r.title, s.tag("TITLE")) || !t.same(s, r)
	}), err
}

// wanted says whether a catalogue could add anything.
func (t *tagger) wanted(s song) bool {
	if t.refresh || len(s.cover) == 0 {
		return true
	}
	return slices.ContainsFunc(written, func(k string) bool { return k != "DISCNUMBER" && s.tag(k) == "" })
}

func (t *tagger) same(s song, r release) bool { return (s.length - r.length).Abs() <= near }

// pick chooses the release that is the file's album. A recording is on many, and a catalogue may
// answer with a compilation, so another album than the file's is taken only when the file names
// none or, moved, when it is of an earlier year: then the file's is the compilation.
func pick(s song, exact *release, others []release) (r *release, moved bool) {
	album := s.tag("ALBUM")
	if exact != nil && !sameName(exact.album, album) {
		date := s.tag("DATE")
		if album != "" && len(date) >= 4 && len(exact.date) >= 4 && exact.date[:4] < date[:4] {
			return exact, true
		}
	}
	for i := range others {
		if sameName(others[i].album, album) {
			return &others[i], false
		}
	}
	if exact != nil && (album == "" || sameName(exact.album, album)) {
		return exact, false
	}
	return nil, false
}

func (t *tagger) tags(c change, exact, album *release, others []release, moved bool) {
	put := c.fill
	if t.refresh {
		put = c.set
	}
	if exact != nil {
		c.fill("TITLE", exact.title)
		if !sameNames(exact.artists, c.song.tag("ARTIST")) {
			put("ARTIST", strings.Join(exact.artists, "; "))
		}
	}
	// iTunes' genres are the narrower ones, whichever album they come with
	genre := ""
	for _, r := range []*release{album, first(others), exact} {
		if r != nil && (r != exact || len(others) == 0) && genre == "" {
			genre = r.genre
		}
	}
	put("GENRE", genre)
	if album == nil {
		return
	}
	// A. R. Rahman stays when a catalogue writes A.R. Rahman
	if !sameName(album.albumArtist, c.song.tag("ALBUMARTIST")) {
		put("ALBUMARTIST", album.albumArtist)
	}
	// an album's own name, date and numbers stay as they are: editions differ in them
	if moved {
		if !t.refresh {
			return
		}
		put = c.set
	} else {
		put = c.fill
	}
	put("ALBUM", album.album)
	put("DATE", album.date)
	put("TRACKNUMBER", number(album.track, album.of))
	if album.discs > 1 || album.disc > 1 {
		put("DISCNUMBER", number(album.disc, album.discs))
	}
}

func first(r []release) *release {
	if len(r) == 0 {
		return nil
	}
	return &r[0]
}

func number(n, of int) string {
	switch {
	case n == 0:
		return ""
	case of == 0:
		return fmt.Sprint(n)
	}
	return fmt.Sprintf("%d/%d", n, of)
}

// sameNames says whether a file's artists are those, in whatever order.
func sameNames(names []string, tag string) bool {
	keys := func(names []string) []string {
		var out []string
		for _, n := range names {
			out = append(out, key(n))
		}
		slices.Sort(out)
		return slices.Compact(out)
	}
	return slices.Equal(keys(names), keys(strings.Split(tag, ";")))
}

// art gets a cover that every player shows: the album's when the file has none, or to refresh it,
// and else the file's own made plain.
func (t *tagger) art(ctx context.Context, c *change, album *release, moved bool) error {
	have := c.song.cover
	if album != nil && album.cover != "" && (len(have) == 0 || t.refresh) {
		cover, err := t.from.coverOf(ctx, album, t.size)
		if err != nil {
			return err
		}
		if !plainCover(cover, t.size) {
			if cover, err = makePlain(cover, t.size); err != nil {
				return err
			}
		}
		// never a smaller picture than the file has, unless it is of the wrong album
		if len(have) == 0 || moved || side(cover) >= min(side(have), t.size) {
			if !bytes.Equal(cover, have) {
				c.cover = cover
				c.art = shape(have) + " -> the album's, " + shape(cover)
			}
			return nil
		}
	}
	if len(have) == 0 || plainCover(have, t.size) {
		return nil
	}
	cover, err := makePlain(have, t.size)
	if err != nil {
		return err
	}
	c.cover = cover
	c.art = shape(have) + " -> the same, " + shape(cover)
	return nil
}

func side(cover []byte) int {
	size, _, err := image.DecodeConfig(bytes.NewReader(cover))
	if err != nil {
		return 0
	}
	return max(size.Width, size.Height)
}

func shape(cover []byte) string {
	if len(cover) == 0 {
		return "none"
	}
	size, format, err := image.DecodeConfig(bytes.NewReader(cover))
	if err != nil {
		return "unreadable"
	}
	if format == "jpeg" && progressive(cover) {
		format = "progressive jpeg"
	}
	return fmt.Sprintf("%dx%d %s", size.Width, size.Height, format)
}

// agree gives the songs of an album one album artist, the one most of them would have: a player
// shows an album twice when its songs differ in it. What a file has already changes only to
// refresh it.
func agree(changes []change, refresh bool) {
	albums := map[string][]int{}
	name := func(c change, k string) string {
		if v := c.tags[k]; v != nil {
			return v[0]
		}
		return c.song.tag(k)
	}
	for i, c := range changes {
		if k := key(name(c, "ALBUM")); k != "" {
			// two albums of one name are seldom of one year
			year, _, _ := strings.Cut(name(c, "DATE"), "-")
			albums[k+" "+year] = append(albums[k+" "+year], i)
		}
	}
	for _, songs := range albums {
		votes := map[string]int{}
		best := ""
		for _, i := range songs {
			n := name(changes[i], "ALBUMARTIST")
			votes[n]++
			if n != "" && (best == "" || votes[n] > votes[best]) {
				best = n
			}
		}
		for _, i := range songs {
			if !refresh && changes[i].song.tag("ALBUMARTIST") != "" {
				continue
			}
			delete(changes[i].tags, "ALBUMARTIST")
			changes[i].set("ALBUMARTIST", best)
		}
	}
}

func (c change) print(out io.Writer) {
	for _, k := range written {
		if v := c.tags[k]; v != nil {
			was := c.song.tag(k)
			if was == "" {
				was = "none"
			}
			fmt.Fprintf(out, "  %-12s %s -> %s\n", strings.ToLower(k), was, v[0])
		}
	}
	if c.art != "" {
		fmt.Fprintf(out, "  %-12s %s\n", "cover", c.art)
	}
}

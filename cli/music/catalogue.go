package main

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"time"
	"unicode"
)

// release is a recording as one album has it, by a catalogue.
type release struct {
	title       string
	artists     []string // who performs, as the catalogue lists them; nil when it has them as one text
	album       string
	albumArtist string
	genre       string
	date        string // 2011-09-30
	track, of   int
	disc, discs int
	length      time.Duration
	cover       string // address
}

// catalogues are Deezer, which finds a recording by its ISRC, and iTunes in India, which has the
// films' own albums where Deezer often answers with a compilation (EXP-20261227-af6ekg).
type catalogues struct {
	deezer, itunes *source
	country        string
}

// source is a web service with a pause between requests, and a cache of its answers.
type source struct {
	base  string
	pause time.Duration
	cache string
	mu    sync.Mutex
	next  time.Time
}

func newCatalogues(country, cache string) *catalogues {
	return &catalogues{
		country: country,
		deezer:  &source{base: "https://api.deezer.com", pause: 120 * time.Millisecond, cache: cache},
		itunes:  &source{base: "https://itunes.apple.com", pause: 2 * time.Second, cache: cache},
	}
}

const cacheFor = 30 * 24 * time.Hour

// get returns the body at an address, from the cache when it was asked before.
func (s *source) get(ctx context.Context, address string, cached bool) ([]byte, error) {
	sum := sha256.Sum256([]byte(address))
	file := filepath.Join(s.cache, hex.EncodeToString(sum[:]))
	if cached {
		if info, err := os.Stat(file); err == nil && time.Since(info.ModTime()) < cacheFor {
			return os.ReadFile(file)
		}
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	var err error
	for try := range 4 {
		if err := sleep(ctx, time.Until(s.next)); err != nil {
			return nil, err
		}
		var body []byte
		var again bool
		body, again, err = fetch(ctx, address)
		s.next = time.Now().Add(s.pause)
		if err == nil {
			if cached {
				if err := os.MkdirAll(s.cache, 0o755); err != nil {
					return nil, err
				}
				return body, os.WriteFile(file, body, 0o644)
			}
			return body, nil
		}
		if !again {
			return nil, err
		}
		s.next = time.Now().Add(s.pause * time.Duration(4<<try))
	}
	return nil, err
}

func sleep(ctx context.Context, d time.Duration) error {
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-time.After(d):
		return nil
	}
}

var client = &http.Client{Timeout: 30 * time.Second}

// fetch says with again whether it is worth another try.
func fetch(ctx context.Context, address string) (body []byte, again bool, err error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, address, nil)
	if err != nil {
		return nil, false, err
	}
	req.Header.Set("User-Agent", "neusis-music/"+version)
	resp, err := client.Do(req)
	if err != nil {
		return nil, ctx.Err() == nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		// iTunes says 403 when it is asked too often
		again := resp.StatusCode == http.StatusForbidden || resp.StatusCode == http.StatusTooManyRequests || resp.StatusCode >= 500
		return nil, again, fmt.Errorf("%s: %s", req.URL.Host, resp.Status)
	}
	body, err = io.ReadAll(io.LimitReader(resp.Body, 32<<20))
	return body, err != nil, err
}

func (c *catalogues) deezerJSON(ctx context.Context, path string, into any) error {
	body, err := c.deezer.get(ctx, c.deezer.base+path, true)
	if err != nil {
		return err
	}
	// errors come with status 200; 800 is "no data"
	var failed struct {
		Error struct {
			Code    int
			Message string
		}
	}
	if err := json.Unmarshal(body, &failed); err == nil && failed.Error.Code != 0 {
		if failed.Error.Code == 800 {
			return nil
		}
		return fmt.Errorf("api.deezer.com: %s", failed.Error.Message)
	}
	return json.Unmarshal(body, into)
}

// byISRC is the recording with that code, nil when Deezer has none.
func (c *catalogues) byISRC(ctx context.Context, isrc string) (*release, error) {
	var t struct {
		ID            int
		Title         string
		Duration      int
		TrackPosition int `json:"track_position"`
		DiskNumber    int `json:"disk_number"`
		Contributors  []struct{ Name string }
		Album         struct{ ID int }
	}
	if err := c.deezerJSON(ctx, "/track/isrc:"+url.PathEscape(isrc), &t); err != nil || t.ID == 0 {
		return nil, err
	}
	var a struct {
		Title       string
		CoverXL     string `json:"cover_xl"`
		ReleaseDate string `json:"release_date"`
		NbTracks    int    `json:"nb_tracks"`
		Artist      struct{ Name string }
		Genres      struct{ Data []struct{ Name string } }
	}
	if err := c.deezerJSON(ctx, fmt.Sprintf("/album/%d", t.Album.ID), &a); err != nil {
		return nil, err
	}
	r := &release{
		title: t.Title, album: a.Title, albumArtist: a.Artist.Name, date: a.ReleaseDate, cover: a.CoverXL,
		track: t.TrackPosition, of: a.NbTracks, disc: t.DiskNumber, length: time.Duration(t.Duration) * time.Second,
	}
	for _, p := range t.Contributors {
		r.artists = append(r.artists, p.Name)
	}
	// from the wide to the narrow: Films/Games, Film Scores, Bollywood
	if n := len(a.Genres.Data); n > 0 {
		r.genre = a.Genres.Data[n-1].Name
	}
	return r, nil
}

// byName is every release iTunes has of a song with that title, on whatever album.
func (c *catalogues) byName(ctx context.Context, title, album string) ([]release, error) {
	term := strings.TrimSpace(plainTitle(title) + " " + plainTitle(album))
	q := url.Values{"term": {term}, "country": {c.country}, "entity": {"song"}, "limit": {"25"}}
	body, err := c.itunes.get(ctx, c.itunes.base+"/search?"+q.Encode(), true)
	if err != nil {
		return nil, err
	}
	var found struct {
		Results []struct {
			TrackName, CollectionName, CollectionArtistName, PrimaryGenreName string
			ReleaseDate, ArtworkURL100                                        string
			TrackNumber, TrackCount, DiscNumber, DiscCount, TrackTimeMillis   int
		}
	}
	if err := json.Unmarshal(body, &found); err != nil {
		return nil, fmt.Errorf("itunes.apple.com: %w", err)
	}
	var out []release
	for _, r := range found.Results {
		date, _, _ := strings.Cut(r.ReleaseDate, "T")
		out = append(out, release{
			title: r.TrackName, album: r.CollectionName, albumArtist: r.CollectionArtistName, genre: r.PrimaryGenreName,
			date: date, track: r.TrackNumber, of: r.TrackCount, disc: r.DiscNumber, discs: r.DiscCount,
			length: time.Duration(r.TrackTimeMillis) * time.Millisecond, cover: r.ArtworkURL100,
		})
	}
	return out, nil
}

// coverOf fetches a release's cover, near size where the address can ask for one.
func (c *catalogues) coverOf(ctx context.Context, r *release, size int) ([]byte, error) {
	address := strings.Replace(r.cover, "/100x100bb", fmt.Sprintf("/%dx%dbb", size, size), 1)
	// pictures come from other machines, which have no such limit
	return (&source{cache: c.itunes.cache}).get(ctx, address, true)
}

var (
	bracketed = regexp.MustCompile(`[(\[][^)\]]*[)\]]`)
	asSingle  = regexp.MustCompile(`(?i)\s+-\s+(single|ep)$`)
)

// plainTitle leaves out what is in brackets, and iTunes' " - Single".
func plainTitle(s string) string {
	return strings.TrimSpace(bracketed.ReplaceAllString(asSingle.ReplaceAllString(s, ""), " "))
}

// key is a name as it is compared: its letters and digits.
func key(s string) string {
	return strings.Map(func(r rune) rune {
		if unicode.IsLetter(r) || unicode.IsDigit(r) || unicode.IsMark(r) {
			return unicode.ToLower(r)
		}
		return -1
	}, s)
}

func sameName(a, b string) bool {
	x, y := key(plainTitle(a)), key(plainTitle(b))
	return x == y && x != ""
}

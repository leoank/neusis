package main

import (
	"fmt"
	"io/fs"
	"maps"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"

	"github.com/leoank/neusis/cli/internal/ingest"
	"go.senan.xyz/taglib"
)

type song struct {
	path   string
	tags   map[string][]string
	length time.Duration
	cover  []byte
}

func (s song) tag(key string) string { return strings.Join(s.tags[key], "; ") }

func isSong(name string) bool {
	switch strings.ToLower(filepath.Ext(name)) {
	case ".flac", ".opus", ".ogg":
		// a Mac leaves ._ files on a card
		return !strings.HasPrefix(name, ".")
	}
	return false
}

// findSongs returns the songs among paths and in the folders among them.
func findSongs(paths []string) ([]string, error) {
	seen := map[string]bool{}
	for _, p := range paths {
		err := filepath.WalkDir(p, func(path string, d fs.DirEntry, err error) error {
			if err == nil && d.Type().IsRegular() && isSong(d.Name()) {
				seen[path] = true
			}
			return err
		})
		if err != nil {
			return nil, err
		}
	}
	return slices.Sorted(maps.Keys(seen)), nil
}

func readSong(path string) (song, error) {
	s := song{path: path}
	p, err := taglib.ReadProperties(path)
	if err != nil {
		return s, fmt.Errorf("%s: %w", path, err)
	}
	s.length = p.Length
	if s.tags, err = taglib.ReadTags(path); err != nil {
		return s, fmt.Errorf("%s: %w", path, err)
	}
	if len(p.Images) > 0 {
		if s.cover, err = taglib.ReadImage(path); err != nil {
			return s, fmt.Errorf("%s: %w", path, err)
		}
	}
	return s, nil
}

// write sets tags, and the cover when there is one, in a copy, which takes the file's place once
// its sound is seen to be the same. A tag that is not named stays.
func (s song) write(tags map[string][]string, cover []byte) error {
	before, err := audioHash(s.path)
	if err != nil {
		return err
	}
	dir, err := os.MkdirTemp(filepath.Dir(s.path), ".neusis-*")
	if err != nil {
		return err
	}
	defer os.RemoveAll(dir)
	tmp := filepath.Join(dir, filepath.Base(s.path))
	if _, err := ingest.Copy(s.path, tmp, nil); err != nil {
		return err
	}
	if err := taglib.WriteTags(tmp, tags, 0); err != nil {
		return fmt.Errorf("%s: %w", s.path, err)
	}
	if cover != nil {
		if err := taglib.WriteImage(tmp, cover); err != nil {
			return fmt.Errorf("%s: %w", s.path, err)
		}
	}
	after, err := audioHash(tmp)
	if err != nil {
		return err
	}
	if after != before {
		return fmt.Errorf("%s: its sound would change, so it stays as it was", s.path)
	}
	back, err := readSong(tmp)
	if err != nil {
		return err
	}
	for k, v := range tags {
		if !slices.Equal(back.tags[k], v) {
			return fmt.Errorf("%s: %s was not written, so it stays as it was", s.path, k)
		}
	}
	return os.Rename(tmp, s.path)
}

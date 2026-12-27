package main

import (
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"time"

	"github.com/leoank/neusis/cli/internal/ingest"
)

// The folder of an event a file goes to, by its extension.
var kinds = map[string]string{
	".arw": "raw", ".cr2": "raw", ".cr3": "raw", ".dng": "raw", ".nef": "raw", ".orf": "raw", ".raf": "raw", ".rw2": "raw",
	".jpg": "jpeg", ".jpeg": "jpeg", ".heic": "jpeg", ".heif": "jpeg", ".hif": "jpeg",
	".mp4": "video", ".mov": "video", ".mts": "video", ".m2ts": "video",
}

// What a camera makes for itself beside the pictures: previews and small copies.
var ownDirs = map[string]bool{"THMBNL": true, "SUB": true, "System Volume Information": true}

// Where the songs are on a card that a music player uses too.
const musicDir = "Music"

const noDate = "no date in the file"

// shot is a picture or a video on the card.
type shot struct {
	path    string
	kind    string
	size    int64
	mtime   time.Time
	taken   time.Time // the camera's wall time
	doubt   string    // why the date may be wrong, or ""
	sidecar string    // a video's XML, or ""
}

func (s shot) name() string { return filepath.Base(s.path) }
func (s shot) day() string  { return s.taken.Format(time.DateOnly) }

func isCamera(root string) bool {
	info, err := os.Stat(filepath.Join(root, "DCIM"))
	return err == nil && info.IsDir()
}

// scan finds the shots under root, oldest first, and the files under DCIM that are of no kind it
// knows.
func scan(root string, now time.Time) (shots []shot, others []string, err error) {
	err = filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			// macOS keeps folders on a card that nobody may read
			if d != nil && d.IsDir() && path != root && strings.HasPrefix(d.Name(), ".") {
				return fs.SkipDir
			}
			return err
		}
		if d.IsDir() {
			if path != root && (strings.HasPrefix(d.Name(), ".") || ownDirs[d.Name()]) {
				return fs.SkipDir
			}
			// albums' covers are no pictures of the camera
			if path == filepath.Join(root, musicDir) && isCamera(root) {
				return fs.SkipDir
			}
			return nil
		}
		if strings.HasPrefix(d.Name(), ".") || !d.Type().IsRegular() {
			return nil
		}
		kind, ok := kinds[strings.ToLower(filepath.Ext(path))]
		if !ok {
			if rel, _ := filepath.Rel(root, path); strings.HasPrefix(rel, "DCIM"+string(filepath.Separator)) {
				others = append(others, path)
			}
			return nil
		}
		info, err := d.Info()
		if err != nil {
			return err
		}
		s := shot{path: path, kind: kind, size: info.Size(), mtime: info.ModTime()}
		if kind == "video" {
			s.sidecar = sidecar(path)
		}
		var known bool
		if s.taken, known = taken(s); !known {
			s.taken, s.doubt = wall(info.ModTime()), noDate
		}
		shots = append(shots, s)
		return nil
	})
	sort.Slice(shots, func(i, j int) bool {
		if !shots[i].taken.Equal(shots[j].taken) {
			return shots[i].taken.Before(shots[j].taken)
		}
		return shots[i].path < shots[j].path
	})
	doubtful(shots, wall(now))
	return shots, others, err
}

// wall is a time's local reading, kept as UTC like the camera's.
func wall(t time.Time) time.Time {
	t = t.Local()
	return time.Date(t.Year(), t.Month(), t.Day(), t.Hour(), t.Minute(), t.Second(), 0, time.UTC)
}

// doubtful marks dates a camera with an unset clock writes: far before the rest of the card, or
// in the future.
func doubtful(shots []shot, now time.Time) {
	if len(shots) == 0 {
		return
	}
	middle := shots[len(shots)/2].taken
	for i := range shots {
		switch t := shots[i].taken; {
		case shots[i].doubt != "":
		case t.After(now.AddDate(0, 0, 1)):
			shots[i].doubt = "in the future"
		case t.Before(middle.AddDate(-2, 0, 0)):
			shots[i].doubt = "years before the rest"
		}
	}
}

var creation = regexp.MustCompile(`CreationDate\s+value="(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)`)

func taken(s shot) (time.Time, bool) {
	if s.kind != "video" {
		return ingest.Taken(s.path)
	}
	if s.sidecar == "" {
		return time.Time{}, false
	}
	text, err := os.ReadFile(s.sidecar)
	if err != nil {
		return time.Time{}, false
	}
	m := creation.FindSubmatch(text)
	if m == nil {
		return time.Time{}, false
	}
	t, err := time.Parse("2006-01-02T15:04:05", string(m[1]))
	return t, err == nil
}

// sidecar is the XML a Sony camera writes for a clip: C0107M01.XML for C0107.MP4.
func sidecar(video string) string {
	stem := strings.TrimSuffix(video, filepath.Ext(video))
	for _, end := range []string{"M01.XML", "M01.xml", ".XML", ".xml"} {
		if info, err := os.Stat(stem + end); err == nil && info.Mode().IsRegular() {
			return stem + end
		}
	}
	return ""
}

// group is the shots of days that follow each other.
type group struct {
	shots    []shot
	doubtful bool
}

func (g group) first() shot { return g.shots[0] }
func (g group) last() shot  { return g.shots[len(g.shots)-1] }

// groups splits shots, oldest first, where a day or more has none. Those with a doubtful date
// are apart.
func groups(shots []shot) []group {
	var out []group
	for _, s := range shots {
		doubt := s.doubt != ""
		if n := len(out); n > 0 && out[n-1].doubtful == doubt &&
			midnight(s.taken).Sub(midnight(out[n-1].last().taken)) <= 24*time.Hour {
			out[n-1].shots = append(out[n-1].shots, s)
			continue
		}
		out = append(out, group{[]shot{s}, doubt})
	}
	return out
}

func midnight(t time.Time) time.Time { return t.Truncate(24 * time.Hour) }

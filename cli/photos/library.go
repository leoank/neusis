package main

import (
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"

	"github.com/leoank/neusis/cli/internal/ingest"
)

const ledgerName = ".neusis-photos.jsonl"

var (
	eventDir = regexp.MustCompile(`^(\d{4})(-\d\d-\d\d)? - (.+)$`)
	dayDir   = regexp.MustCompile(`^day-(\d+)_(\d{4}-\d\d-\d\d)$`)
	camera   = regexp.MustCompile(`(?i)([a-z_]*\d{4,})(-\d+)?\.[a-z0-9]+$`)
)

// library is the folder that holds the events.
type library struct {
	root   string
	ledger *ingest.Ledger
	// the events' files, by the camera's name for them
	byName map[string][]string
	// a dry run leaves nothing behind, not even what it found out
	dry bool
}

func openLibrary(root string) (*library, error) {
	if info, err := os.Stat(root); err != nil {
		return nil, err
	} else if !info.IsDir() {
		return nil, fmt.Errorf("%s is not a folder", root)
	}
	ledger, err := ingest.OpenLedger(filepath.Join(root, ledgerName))
	if err != nil {
		return nil, err
	}
	l := &library{root: root, ledger: ledger, byName: map[string][]string{}}
	events, err := l.events()
	if err != nil {
		return nil, err
	}
	for _, e := range events {
		files, err := filesOf(filepath.Join(root, e))
		if err != nil {
			return nil, err
		}
		for _, f := range files {
			key := cameraName(f.rel)
			l.byName[key] = append(l.byName[key], filepath.Join(e, f.rel))
		}
	}
	return l, nil
}

// events are the names of the event folders.
func (l *library) events() ([]string, error) {
	entries, err := os.ReadDir(l.root)
	if err != nil {
		return nil, err
	}
	var out []string
	for _, e := range entries {
		if e.IsDir() && eventDir.MatchString(e.Name()) {
			out = append(out, e.Name())
		}
	}
	return out, nil
}

type file struct {
	rel  string
	size int64
}

// filesOf lists the files under dir; hidden ones and links are not among them.
func filesOf(dir string) ([]file, error) {
	var out []file
	err := filepath.WalkDir(dir, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if path != dir && (strings.HasPrefix(d.Name(), ".") || d.Name() == "__pycache__") {
			if d.IsDir() {
				return fs.SkipDir
			}
			return nil
		}
		if !d.Type().IsRegular() {
			return nil
		}
		info, err := d.Info()
		if err != nil {
			return err
		}
		rel, err := filepath.Rel(dir, path)
		out = append(out, file{rel, info.Size()})
		return err
	})
	return out, err
}

// cameraName is the camera's part of a file's name, with its extension: dsc04167.arw for
// 20260828_130416_DSC04167.ARW too.
func cameraName(path string) string {
	base := filepath.Base(path)
	if m := camera.FindStringSubmatch(base); m != nil {
		return strings.ToLower(m[1] + filepath.Ext(base))
	}
	return strings.ToLower(base)
}

// known says whether a shot was imported, and where it is now, relative to the library: "" when
// it is not there any more. The card's file is read only when the ledger does not know its name,
// size and time; what is found that way is remembered.
func (l *library) known(s shot) (string, bool, error) {
	if e, ok := l.ledger.Seen(s.name(), s.size, s.mtime); ok {
		at, err := l.locate(e)
		return at, true, err
	}
	// without the ledger only a file of the same name and size can be it
	var same []string
	for _, rel := range l.byName[cameraName(s.path)] {
		if info, err := os.Stat(filepath.Join(l.root, rel)); err == nil && info.Size() == s.size {
			same = append(same, rel)
		}
	}
	if len(same) == 0 {
		return "", false, nil
	}
	hash, err := ingest.Hash(s.path)
	if err != nil {
		return "", false, err
	}
	for _, rel := range same {
		h, err := ingest.Hash(filepath.Join(l.root, rel))
		if err != nil {
			return "", false, err
		}
		if h == hash {
			if l.dry {
				return rel, true, nil
			}
			return rel, true, l.ledger.Add(entry(s, hash, rel))
		}
	}
	return "", false, nil
}

func entry(s shot, hash, rel string) ingest.Entry {
	return ingest.Entry{Hash: hash, Size: s.size, Name: s.name(), ModTime: s.mtime, Path: rel}
}

// locate finds an imported file where it was put, or by its content where it was moved to.
func (l *library) locate(e ingest.Entry) (string, error) {
	if info, err := os.Stat(filepath.Join(l.root, e.Path)); err == nil && info.Size() == e.Size {
		return e.Path, nil
	}
	for _, rel := range l.byName[cameraName(e.Path)] {
		full := filepath.Join(l.root, rel)
		if info, err := os.Stat(full); err != nil || info.Size() != e.Size {
			continue
		}
		hash, err := ingest.Hash(full)
		if err != nil {
			return "", err
		}
		if hash == e.Hash {
			return rel, nil
		}
	}
	return "", nil
}

// eventFor is the folder of the event called name with a first picture at t: one there of that
// name and year, or a new one that begins with the day.
func (l *library) eventFor(name string, t time.Time) (string, error) {
	events, err := l.events()
	if err != nil {
		return "", err
	}
	for _, e := range events {
		m := eventDir.FindStringSubmatch(e)
		if strings.EqualFold(m[3], name) && m[1] == t.Format("2006") {
			return e, nil
		}
	}
	return t.Format(time.DateOnly) + " - " + name, nil
}

// firstDay is day 1 of a trip, from a day folder it has.
func (l *library) firstDay(event string) (time.Time, bool) {
	entries, err := os.ReadDir(filepath.Join(l.root, event))
	if err != nil {
		return time.Time{}, false
	}
	for _, e := range entries {
		m := dayDir.FindStringSubmatch(e.Name())
		if m == nil || !e.IsDir() {
			continue
		}
		n, _ := strconv.Atoi(m[1])
		if day, err := time.Parse(time.DateOnly, m[2]); err == nil {
			return day.AddDate(0, 0, 1-n), true
		}
	}
	return time.Time{}, false
}

// tripDay is the folder of a day of a trip.
func tripDay(first, t time.Time) string {
	n := int(midnight(t).Sub(first).Hours()/24) + 1
	return fmt.Sprintf("day-%02d_%s", n, t.Format(time.DateOnly))
}

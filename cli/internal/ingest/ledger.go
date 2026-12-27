package ingest

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"time"
)

// Entry is a file that was imported.
type Entry struct {
	Hash string `json:"hash"`
	Size int64  `json:"size"`
	// as they were on the card
	Name    string    `json:"name"`
	ModTime time.Time `json:"mtime"`
	// where it was put, relative to the library
	Path string `json:"path"`
}

type card struct {
	name string
	size int64
	time int64
}

// Ledger remembers what was imported, a line of JSON each, only ever added to.
type Ledger struct {
	path   string
	byHash map[string]Entry
	byCard map[card]Entry
}

// OpenLedger reads the ledger at path; one that does not exist is empty.
func OpenLedger(path string) (*Ledger, error) {
	l := &Ledger{path: path, byHash: map[string]Entry{}, byCard: map[card]Entry{}}
	f, err := os.Open(path)
	if errors.Is(err, fs.ErrNotExist) {
		return l, nil
	}
	if err != nil {
		return nil, err
	}
	defer f.Close()
	s := bufio.NewScanner(f)
	s.Buffer(nil, 1<<20)
	for n := 1; s.Scan(); n++ {
		var e Entry
		if err := json.Unmarshal(s.Bytes(), &e); err != nil {
			return nil, fmt.Errorf("%s, line %d: %w", path, n, err)
		}
		l.remember(e)
	}
	return l, s.Err()
}

func (l *Ledger) remember(e Entry) {
	l.byHash[e.Hash] = e
	l.byCard[card{e.Name, e.Size, e.ModTime.Unix()}] = e
}

// Seen finds a card's file by its name, size and time, without reading it.
func (l *Ledger) Seen(name string, size int64, mtime time.Time) (Entry, bool) {
	e, ok := l.byCard[card{name, size, mtime.Unix()}]
	return e, ok
}

// Has finds a file by its content.
func (l *Ledger) Has(hash string) (Entry, bool) {
	e, ok := l.byHash[hash]
	return e, ok
}

// Add writes e to the ledger, on the disk when it returns.
func (l *Ledger) Add(e Entry) error {
	line, err := json.Marshal(e)
	if err != nil {
		return err
	}
	f, err := os.OpenFile(l.path, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o644)
	if err != nil {
		return err
	}
	defer f.Close()
	if _, err := f.Write(append(line, '\n')); err != nil {
		return err
	}
	if err := f.Sync(); err != nil {
		return err
	}
	l.remember(e)
	return nil
}

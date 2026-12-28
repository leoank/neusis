package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"time"

	"github.com/leoank/neusis/cli/internal/ingest"
	"github.com/leoank/neusis/cli/internal/progress"
)

// second is the folder of second copies. It is not asked for a file's content, which may be only
// in the cloud: a copy is a file of the same event, path and size.
type second struct {
	root string
	// an event's folder there, by its name without the date
	events map[string]string
	files  map[string]map[string]int64 // by event folder, then path
}

func openSecond(root string) (*second, error) {
	entries, err := os.ReadDir(root)
	if err != nil {
		return nil, fmt.Errorf("the backup folder: %w", err)
	}
	b := &second{root: root, events: map[string]string{}, files: map[string]map[string]int64{}}
	for _, e := range entries {
		if !e.IsDir() || strings.HasPrefix(e.Name(), ".") {
			continue
		}
		b.events[key(e.Name())] = e.Name()
		files, err := filesOf(filepath.Join(root, e.Name()))
		if err != nil {
			return nil, err
		}
		b.files[e.Name()] = map[string]int64{}
		for _, f := range files {
			b.files[e.Name()][f.rel] = f.size
		}
	}
	return b, nil
}

// key is what an event's folders have in common, `Japan Trip` and `2026 - Japan Trip`: its name,
// and its year when it is written.
func key(folder string) string {
	if m := eventDir.FindStringSubmatch(folder); m != nil {
		return strings.ToLower(m[1] + " " + m[3])
	}
	return strings.ToLower(folder)
}

// folder is where the copies of an event are, or will be.
func (b *second) folder(event string) string {
	if f, ok := b.events[key(event)]; ok {
		return f
	}
	// made by hand, without a year
	if m := eventDir.FindStringSubmatch(event); m != nil {
		if f, ok := b.events[strings.ToLower(m[3])]; ok {
			return f
		}
	}
	return event
}

type copyState int

const (
	missing copyState = iota
	changed           // there, with another size
	there
)

// find says whether the library's file rel, of size bytes, has a copy, and the copy's path.
func (b *second) find(rel string, size int64) (string, copyState) {
	event, inside, _ := strings.Cut(rel, string(filepath.Separator))
	folder := b.folder(event)
	path := filepath.Join(b.root, folder, inside)
	switch have, ok := b.files[folder][inside]; {
	case !ok:
		return path, missing
	case have != size:
		return path, changed
	default:
		return path, there
	}
}

// add copies the library's file at src to path, which does not exist.
func (b *second) add(ctx context.Context, src, path string, moved func(int64)) error {
	if _, err := os.Lstat(path); !errors.Is(err, fs.ErrNotExist) {
		return fmt.Errorf("%s: %w", path, fs.ErrExist)
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	if runtime.GOOS == "darwin" {
		// a clone, whole at once and without room of its own, when both are on the same disk
		if exec.CommandContext(ctx, "/bin/cp", "-c", "-p", "-n", src, path).Run() == nil {
			if a, err := os.Stat(src); err == nil {
				if c, err := os.Stat(path); err == nil && a.Size() == c.Size() {
					moved(a.Size())
					return nil
				}
			}
			return fmt.Errorf("the copy at %s has another size", path)
		}
	}
	_, err := ingest.Copy(src, path, moved)
	return err
}

// tally is where the library's files stand with the backup.
type tally struct {
	files, uploaded            int
	missing, changed, waiting  []string // relative to the library
	missingBytes, waitingBytes int64
}

// compare looks for every file of the events in the backup. rels, when not nil, limits it.
func (l *library) compare(ctx context.Context, b *second, events []string, rels map[string]bool) (map[string]*tally, error) {
	out := map[string]*tally{}
	type at struct {
		event, rel string
		size       int64
	}
	copies := map[string]at{}
	var paths []string
	for _, e := range events {
		t := &tally{}
		out[e] = t
		files, err := filesOf(filepath.Join(l.root, e))
		if err != nil {
			return nil, err
		}
		for _, f := range files {
			rel := filepath.Join(e, f.rel)
			if rels != nil && !rels[rel] {
				continue
			}
			t.files++
			switch path, state := b.find(rel, f.size); state {
			case missing:
				t.missing = append(t.missing, rel)
				t.missingBytes += f.size
			case changed:
				t.changed = append(t.changed, rel)
			case there:
				copies[path] = at{e, rel, f.size}
				paths = append(paths, path)
			}
		}
	}
	bar := progress.Start("asking what is uploaded", len(paths), 0)
	defer bar.Done()
	waiting, err := ingest.Waiting(ctx, paths, bar.Next)
	if err != nil {
		return nil, err
	}
	for path, c := range copies {
		if waiting[path] {
			out[c.event].waiting = append(out[c.event].waiting, c.rel)
			out[c.event].waitingBytes += c.size
		} else {
			out[c.event].uploaded++
		}
	}
	return out, nil
}

// watch shows a cloud's app uploading paths, until all of them are up.
func watch(ctx context.Context, out io.Writer, paths []string) error {
	waiting, err := ingest.Waiting(ctx, paths, nil)
	if err != nil || len(waiting) == 0 {
		return err
	}
	sizes := map[string]int64{}
	var total int64
	for _, p := range paths {
		info, err := os.Stat(p)
		if err != nil {
			return err
		}
		sizes[p] = info.Size()
		total += info.Size()
	}
	fmt.Fprintln(out, "the cloud's app uploads them now; Ctrl-C stops watching, not the upload")
	bar := progress.Start("uploading", len(paths), total)
	defer bar.Done()
	for len(waiting) > 0 {
		left := int64(0)
		for p := range waiting {
			left += sizes[p]
		}
		bar.Set(len(paths)-len(waiting), total-left)
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-time.After(3 * time.Second):
		}
		if waiting, err = ingest.Waiting(ctx, paths, nil); err != nil {
			return err
		}
	}
	bar.Done()
	fmt.Fprintf(out, "all %d are uploaded\n", len(paths))
	return nil
}

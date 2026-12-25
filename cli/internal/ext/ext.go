// Package ext finds and runs neusis's extensions: `neusis <name>` is the executable
// neusis-<name> on PATH, whatever it is written in. An extension answers --help: the first line
// of its help describes it in the listing, and its usage lines are what the shell completes.
package ext

import (
	"bytes"
	"context"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"sync"
	"time"
)

const prefix = "neusis-"

// A name is one word. A dash is refused: the listing runs --help on what it finds, and programs
// like the neusis-ts-<profile> of before the extensions act on any call.
var nameRe = regexp.MustCompile(`^[a-z0-9]+$`)

var ansiRe = regexp.MustCompile("\x1b\\[[0-9;?]*[A-Za-z]")

// helpTimeout bounds one extension's --help, so a broken one does not hold the listing.
const helpTimeout = 3 * time.Second

// Extension is one executable neusis-<Name>.
type Extension struct {
	Name, Path, Summary string
}

func executable(path string) bool {
	fi, err := os.Stat(path)
	return err == nil && fi.Mode().IsRegular() && fi.Mode()&0o111 != 0
}

// pathDirs leaves out empty and relative entries: a checkout's directory decides nothing.
func pathDirs() []string {
	var dirs []string
	for _, d := range filepath.SplitList(os.Getenv("PATH")) {
		if filepath.IsAbs(d) {
			dirs = append(dirs, d)
		}
	}
	return dirs
}

// Find returns the path of the extension called name, the first on PATH.
func Find(name string) (string, bool) {
	if !nameRe.MatchString(name) {
		return "", false
	}
	for _, d := range pathDirs() {
		if p := filepath.Join(d, prefix+name); executable(p) {
			return p, true
		}
	}
	return "", false
}

// List returns the extensions on PATH by name, each with the first line of its help.
func List(ctx context.Context) []Extension {
	seen := map[string]bool{}
	var exts []Extension
	for _, d := range pathDirs() {
		entries, err := os.ReadDir(d)
		if err != nil {
			continue
		}
		for _, e := range entries {
			name, ok := strings.CutPrefix(e.Name(), prefix)
			if !ok || !nameRe.MatchString(name) || seen[name] {
				continue
			}
			if p := filepath.Join(d, e.Name()); executable(p) {
				seen[name] = true
				exts = append(exts, Extension{Name: name, Path: p})
			}
		}
	}
	sort.Slice(exts, func(i, j int) bool { return exts[i].Name < exts[j].Name })

	var wg sync.WaitGroup
	for i := range exts {
		wg.Add(1)
		go func() {
			defer wg.Done()
			exts[i].Summary = summary(ctx, exts[i].Path)
		}()
	}
	wg.Wait()
	return exts
}

// help returns an extension's --help, without colours.
func help(ctx context.Context, path string) (string, error) {
	ctx, cancel := context.WithTimeout(ctx, helpTimeout)
	defer cancel()
	cmd := command(ctx, path, "--help")
	var out bytes.Buffer
	cmd.Stdout = &out
	err := cmd.Run()
	return ansiRe.ReplaceAllString(out.String(), ""), err
}

func summary(ctx context.Context, path string) string {
	text, err := help(ctx, path)
	if err != nil {
		return "(does not answer --help)"
	}
	for _, line := range strings.Split(text, "\n") {
		if line = strings.TrimSpace(line); line != "" {
			return line
		}
	}
	return ""
}

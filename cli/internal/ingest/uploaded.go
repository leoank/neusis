package ingest

import (
	"context"
	_ "embed"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"runtime"
	"slices"
	"strings"
)

//go:embed uploaded.js
var uploadedJS string

// Waiting returns which of paths a cloud's app has yet to upload. A file that is in no cloud's
// folder is not waiting. macOS answers from its own database, with no download
// (EXP-20261227-9yt04c); elsewhere no folder is a cloud's. asked, when not nil, is told of each
// path that is done.
func Waiting(ctx context.Context, paths []string, asked func()) (map[string]bool, error) {
	waiting := map[string]bool{}
	if runtime.GOOS != "darwin" || len(paths) == 0 {
		return waiting, nil
	}
	for part := range slices.Chunk(paths, 500) {
		found, err := notUploaded(ctx, part)
		if err != nil {
			return nil, fmt.Errorf("asking macOS what is uploaded: %w", err)
		}
		for _, p := range found {
			waiting[p] = true
		}
		if asked != nil {
			for range part {
				asked()
			}
		}
	}
	return waiting, nil
}

func notUploaded(ctx context.Context, paths []string) (found []string, err error) {
	list, err := os.CreateTemp("", "neusis-*.json")
	if err != nil {
		return nil, err
	}
	defer os.Remove(list.Name())
	defer list.Close()
	if err := json.NewEncoder(list).Encode(paths); err != nil {
		return nil, err
	}
	cmd := exec.CommandContext(ctx, "/usr/bin/osascript", "-l", "JavaScript", "-", list.Name())
	cmd.Stdin = strings.NewReader(uploadedJS)
	out, err := cmd.Output()
	if err != nil {
		return nil, err
	}
	return found, json.Unmarshal(out, &found)
}

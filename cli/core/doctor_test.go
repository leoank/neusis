package main

import (
	"bytes"
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/leoank/neusis/cli/internal/doctor"
)

// runDoctor runs `neusis repo doctor` on dir, with the fleet's findings given.
func runDoctor(t *testing.T, dir, findings string, args ...string) (string, error) {
	t.Helper()
	was := doctor.Evaluate
	t.Cleanup(func() { doctor.Evaluate = was })
	doctor.Evaluate = func(context.Context, string) ([]byte, error) { return []byte(findings), nil }

	root := newRootCmd()
	var out bytes.Buffer
	root.SetOut(&out)
	root.SetErr(&out)
	root.SetArgs(append([]string{"repo", "doctor", dir}, args...))
	err := root.Execute()
	return out.String(), err
}

func TestDoctorExitsByWhatItFinds(t *testing.T) {
	dir := t.TempDir()
	mustWriteFile(t, filepath.Join(dir, "flake.nix"), `{ }`)
	warning := `[{"severity":"warning","where":"users.al","message":"has no home"}]`

	if out, err := runDoctor(t, dir, warning); err != nil || !strings.Contains(out, "has no home") {
		t.Errorf("a warning fails: %v\n%s", err, out)
	}
	if out, err := runDoctor(t, dir, warning, "--strict"); err == nil {
		t.Errorf("a warning passes --strict:\n%s", out)
	}
	if out, err := runDoctor(t, dir, strings.Replace(warning, "warning", "error", 1)); err == nil {
		t.Errorf("an error passes:\n%s", out)
	}
	if out, err := runDoctor(t, t.TempDir(), "[]"); err == nil || !strings.Contains(out, "Missing flake.nix") {
		t.Errorf("no flake: %v\n%s", err, out)
	}
}

func TestDoctorJSON(t *testing.T) {
	dir := t.TempDir()
	mustWriteFile(t, filepath.Join(dir, "flake.nix"), `{ }`)
	out, err := runDoctor(t, dir, "[]", "--json")
	var data map[string]any
	if err != nil || json.Unmarshal([]byte(out), &data) != nil || data["repoRoot"] == nil {
		t.Errorf("%v\n%s", err, out)
	}
}

func mustWriteFile(t *testing.T, path, content string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0755); err != nil {
		t.Fatalf("mkdir failed: %v", err)
	}
	if err := os.WriteFile(path, []byte(strings.TrimSpace(content)), 0644); err != nil {
		t.Fatalf("writeFile failed: %v", err)
	}
}

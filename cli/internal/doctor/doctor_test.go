package doctor

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func write(t *testing.T, path, text string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(text), 0o644); err != nil {
		t.Fatal(err)
	}
}

// diagnose runs doctor on root with the fleet's findings given, and returns its lines as
// "STATUS title: message".
func diagnose(t *testing.T, root, findings string, evalErr error) (*Report, string) {
	t.Helper()
	was := Evaluate
	t.Cleanup(func() { Evaluate = was })
	Evaluate = func(context.Context, string) ([]byte, error) { return []byte(findings), evalErr }
	r, err := Diagnose(context.Background(), root)
	if err != nil {
		t.Fatal(err)
	}
	var out strings.Builder
	for _, c := range r.Categories {
		for _, i := range c.Items {
			fmt.Fprintf(&out, "%s %s: %s\n", i.Status, i.Title, i.Message)
		}
	}
	return r, out.String()
}

func lock(made time.Time) string {
	return fmt.Sprintf(`{"root":"root","nodes":{"root":{"inputs":{"nixpkgs":"nixpkgs_2","other":["neusis","nixpkgs"]}},
"nixpkgs":{"locked":{"lastModified":1}},"nixpkgs_2":{"locked":{"lastModified":%d}}}}`, made.Unix())
}

func TestFindingsKeepTheirSeverity(t *testing.T) {
	dir := t.TempDir()
	write(t, filepath.Join(dir, "flake.nix"), "{}")
	r, out := diagnose(t, dir, `[{"severity":"error","where":"users.al.homes","message":"names the machine x"},
{"severity":"warning","where":"labs.l.signers","message":"nobody"}]`, nil)
	for _, want := range []string{"FAIL flake.neusis.users.al.homes: names the machine x", "WARN flake.neusis.labs.l.signers: nobody"} {
		if !strings.Contains(out, want) {
			t.Errorf("lacks %q:\n%s", want, out)
		}
	}
	if r.FailCount != 1 || r.OK() {
		t.Errorf("fails %d", r.FailCount)
	}
}

func TestASoundFleet(t *testing.T) {
	dir := t.TempDir()
	write(t, filepath.Join(dir, "flake.nix"), "{}")
	write(t, filepath.Join(dir, "flake.lock"), lock(time.Now().Add(-50*time.Hour)))
	r, out := diagnose(t, dir, `[]`, nil)
	if !r.OK() || !strings.Contains(out, "PASS nixpkgs is 2 days old") || !strings.Contains(out, "PASS Labs, machines and users are sound") {
		t.Error(out)
	}
}

func TestAFlakeThatDoesNotEvaluateFails(t *testing.T) {
	dir := t.TempDir()
	write(t, filepath.Join(dir, "flake.nix"), "{")
	if r, out := diagnose(t, dir, "", errors.New("syntax error")); r.OK() || !strings.Contains(out, "FAIL The flake does not evaluate: syntax error") {
		t.Error(out)
	}
	if r, out := diagnose(t, dir, "not json", nil); r.OK() {
		t.Error(out)
	}
}

func TestWithoutNixTheFleetIsNotCalledSound(t *testing.T) {
	dir := t.TempDir()
	write(t, filepath.Join(dir, "flake.nix"), "{}")
	r, out := diagnose(t, dir, "", errNoNix)
	if !r.OK() || !strings.Contains(out, "INFO Not checked") || strings.Contains(out, "sound") {
		t.Error(out)
	}
}

func TestNoFlake(t *testing.T) {
	r, out := diagnose(t, t.TempDir(), "[]", nil)
	if r.OK() || !strings.Contains(out, "FAIL Missing flake.nix") || strings.Contains(out, "sound") {
		t.Error(out)
	}
}

func TestLock(t *testing.T) {
	dir := t.TempDir()
	write(t, filepath.Join(dir, "flake.nix"), "{}")
	if _, out := diagnose(t, dir, "[]", nil); !strings.Contains(out, "WARN Missing flake.lock") {
		t.Error(out)
	}
	write(t, filepath.Join(dir, "flake.lock"), lock(time.Now().Add(-100*24*time.Hour)))
	if _, out := diagnose(t, dir, "[]", nil); !strings.Contains(out, "WARN nixpkgs is 100 days old") {
		t.Error(out)
	}
	write(t, filepath.Join(dir, "flake.lock"), "{")
	if _, out := diagnose(t, dir, "[]", nil); !strings.Contains(out, "WARN flake.lock could not be read") {
		t.Error(out)
	}
}

func TestUntrackedNixFiles(t *testing.T) {
	if _, err := exec.LookPath("git"); err != nil {
		t.Skip("no git")
	}
	dir := t.TempDir()
	write(t, filepath.Join(dir, "flake.nix"), "{}")
	write(t, filepath.Join(dir, "modules/new.nix"), "{}")
	write(t, filepath.Join(dir, "notes.md"), "")
	for _, args := range [][]string{{"init", "-q"}, {"add", "flake.nix"}} {
		cmd := exec.Command("git", args...)
		cmd.Dir = dir
		if err := cmd.Run(); err != nil {
			t.Fatal(err)
		}
	}
	_, out := diagnose(t, dir, "[]", nil)
	if !strings.Contains(out, "WARN 1 .nix file(s) git does not know, which Nix leaves out: modules/new.nix") {
		t.Error(out)
	}
}

func TestRender(t *testing.T) {
	r, _ := diagnose(t, t.TempDir(), "[]", nil)
	var text, js bytes.Buffer
	r.RenderText(&text, true)
	if strings.Contains(text.String(), "\x1b") || !strings.Contains(text.String(), "Result: Issues detected") {
		t.Error(text.String())
	}
	if err := r.RenderJSON(&js); err != nil || !strings.Contains(js.String(), `"failCount": 1`) {
		t.Error(js.String(), err)
	}
}

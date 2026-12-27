package main

import (
	"bytes"
	"context"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/leoank/neusis/cli/internal/ext"
)

// A Mac looks at a new script before it runs it, which takes seconds while other builds run.
func init() { ext.HelpTimeout = time.Minute }

// script writes an executable that answers --help with help and leaves a mark on any other call.
func script(t *testing.T, dir, name, help string) string {
	t.Helper()
	p := filepath.Join(dir, name)
	body := "#!/bin/sh\nif [ \"$1\" = --help ]; then printf '" + help + "'; else : > \"$0.ran\"; fi\n"
	if err := os.WriteFile(p, []byte(body), 0o755); err != nil {
		t.Fatal(err)
	}
	return p
}

func TestExtensionIsTheFirstOnPath(t *testing.T) {
	a, b := t.TempDir(), t.TempDir()
	first := script(t, a, "neusis-ts", "one\\n")
	script(t, b, "neusis-ts", "two\\n")
	t.Setenv("PATH", a+":"+b)

	path, rest, err := extension(newRootCmd(), []string{"ts", "routes", "--apply"})
	if err != nil || path != first || !slices.Equal(rest, []string{"routes", "--apply"}) {
		t.Errorf("got %q %q %v", path, rest, err)
	}
	path, rest, err = extension(newRootCmd(), []string{"help", "ts"})
	if err != nil || path != first || !slices.Equal(rest, []string{"--help"}) {
		t.Errorf("help ts: got %q %q %v", path, rest, err)
	}
}

func TestBuiltInsAndFlagsAreNotExtensions(t *testing.T) {
	dir := t.TempDir()
	script(t, dir, "neusis-repo", "an impostor\\n")
	t.Setenv("PATH", dir)
	for _, args := range [][]string{nil, {"repo", "init"}, {"version"}, {"--help"}, {"help"}, {"help", "repo"}, {"completion", "zsh"}, {"__complete", ""}} {
		if path, _, err := extension(newRootCmd(), args); path != "" || err != nil {
			t.Errorf("%q: got %q %v", args, path, err)
		}
	}
}

func TestUnknownCommandSaysWhatIsMissing(t *testing.T) {
	t.Setenv("PATH", t.TempDir())
	_, _, err := extension(newRootCmd(), []string{"smb"})
	if err == nil || !strings.Contains(err.Error(), "neusis-smb") {
		t.Errorf("got %v", err)
	}
}

// A program whose name has a dash is not an extension: neusis-ts-<profile> of before switched the
// tailnet on any call, --help too.
func TestDashedNamesAreNeverRun(t *testing.T) {
	dir := t.TempDir()
	p := filepath.Join(dir, "neusis-ts-lab")
	if err := os.WriteFile(p, []byte("#!/bin/sh\n: > \"$0.ran\"\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)
	if exts := ext.List(context.Background()); len(exts) != 0 {
		t.Errorf("listed %v", exts)
	}
	if _, _, err := extension(newRootCmd(), []string{"ts-lab"}); err == nil {
		t.Error("ts-lab was found")
	}
	if _, err := os.Stat(p + ".ran"); err == nil {
		t.Error("it ran")
	}
}

func TestListing(t *testing.T) {
	a, b := t.TempDir(), t.TempDir()
	script(t, a, "neusis-ts", "\\n\\033[1mTailnets\\033[0m of this machine\\nmore\\n")
	script(t, b, "neusis-ts", "shadowed\\n")
	broken := filepath.Join(b, "neusis-smb")
	if err := os.WriteFile(broken, []byte("#!/bin/sh\nexit 2\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(b, "neusis-notes"), []byte("not executable"), 0o644); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", a+":"+b)

	var out bytes.Buffer
	root := newRootCmd()
	root.SetOut(&out)
	root.SetArgs([]string{})
	if err := root.Execute(); err != nil {
		t.Fatal(err)
	}
	for _, want := range []string{"neusis repo ", "neusis ts ", "Tailnets of this machine", "neusis smb ", "does not answer --help"} {
		if !strings.Contains(out.String(), want) {
			t.Errorf("lacks %q:\n%s", want, out.String())
		}
	}
	for _, not := range []string{"shadowed", "neusis notes", "\x1b"} {
		if strings.Contains(out.String(), not) {
			t.Errorf("has %q:\n%s", not, out.String())
		}
	}
}

// --help, unlike the listing, is cobra's own, so the extensions are commands of it. One called as
// a built-in is not.
func TestHelpAndCompletionKnowTheExtensions(t *testing.T) {
	dir := t.TempDir()
	script(t, dir, "neusis-ts", "Tailnets of this machine\\n")
	script(t, dir, "neusis-repo", "an impostor\\n")
	t.Setenv("PATH", dir)

	for _, args := range [][]string{{"--help"}, {"help"}, {"__complete", ""}} {
		if !listsCommands(args) {
			t.Errorf("%q is not taken for one that lists the commands", args)
		}
		var out bytes.Buffer
		root := newRootCmd()
		addExtensions(root, ext.List(context.Background()))
		root.SetOut(&out)
		root.SetArgs(args)
		if err := root.Execute(); err != nil {
			t.Fatal(err)
		}
		if !strings.Contains(out.String(), "Tailnets of this machine") || strings.Contains(out.String(), "impostor") {
			t.Errorf("%q:\n%s", args, out.String())
		}
	}
	for _, args := range [][]string{nil, {"repo", "doctor"}, {"version"}, {"--version"}} {
		if listsCommands(args) {
			t.Errorf("%q asks every extension for its help", args)
		}
	}
}

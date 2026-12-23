package main

import (
	"bytes"
	"context"
	"encoding/base64"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const testSeed = `ssh-ng://ank@spirit x86_64-linux /run/agenix/remoteBuildKey 12 10 big-parallel,kvm - -
ssh-ng://nixremote@ghost001 aarch64-linux /run/agenix/remoteBuildKey 2 1 benchmark - -
`

const ghostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMzyOInpVSdaUDB"

// runBuilders runs `neusis builders <args>` on a builders file and seed in a temp dir.
func runBuilders(t *testing.T, dir string, args ...string) (string, error) {
	t.Helper()
	root := newRootCmd()
	var out bytes.Buffer
	root.SetOut(&out)
	root.SetErr(&out)
	root.SetArgs(append([]string{
		"--file", filepath.Join(dir, "builders"),
		"--default-file", filepath.Join(dir, "builders.default")}, args...))
	err := root.Execute()
	return out.String(), err
}

func setup(t *testing.T) string {
	t.Helper()
	dir := t.TempDir()
	writeFile(t, filepath.Join(dir, "builders"), testSeed)
	writeFile(t, filepath.Join(dir, "builders.default"), testSeed)
	return dir
}

func readBuilders(t *testing.T, dir string) string {
	t.Helper()
	b, err := os.ReadFile(filepath.Join(dir, "builders"))
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

func TestBuildersList(t *testing.T) {
	out, err := runBuilders(t, setup(t), "list")
	if err != nil {
		t.Fatal(err)
	}
	for _, want := range []string{"HOST", "spirit", "ank", "x86_64-linux", "big-parallel,kvm", "ghost001", "known_hosts"} {
		if !strings.Contains(out, want) {
			t.Errorf("list lacks %q:\n%s", want, out)
		}
	}
}

func TestBuildersListWithoutFile(t *testing.T) {
	_, err := runBuilders(t, t.TempDir(), "list")
	if err == nil || !strings.Contains(err.Error(), "runtimeFile") {
		t.Fatalf("want a hint about runtimeFile, got %v", err)
	}
}

func TestBuildersAddWithHostKey(t *testing.T) {
	dir := setup(t)
	out, err := runBuilders(t, dir, "add", "ank@oppy", "-s", "x86_64-linux", "--max-jobs", "12",
		"--speed", "10", "--features", "kvm,nixos-test", "--host-key", ghostKey)
	if err != nil {
		t.Fatal(err)
	}
	want := testSeed + "ssh-ng://ank@oppy x86_64-linux /run/agenix/remoteBuildKey 12 10 kvm,nixos-test - " +
		base64.StdEncoding.EncodeToString([]byte(ghostKey)) + "\n"
	if got := readBuilders(t, dir); got != want {
		t.Fatalf("file:\n%s\nwant:\n%s", got, want)
	}
	if !strings.Contains(out, "oppy") || !strings.Contains(out, "ssh-ed25519 (in file)") {
		t.Errorf("output:\n%s", out)
	}
}

func TestBuildersAddScansAndReplaces(t *testing.T) {
	dir := setup(t)
	scanned := ""
	orig := keyscan
	t.Cleanup(func() { keyscan = orig })
	keyscan = func(_ context.Context, host string) (string, error) {
		scanned = host
		return ghostKey, nil
	}
	if _, err := runBuilders(t, dir, "add", "ghost001", "-s", "aarch64-linux", "--ssh-key", "/k"); err != nil {
		t.Fatal(err)
	}
	if scanned != "ghost001" {
		t.Errorf("scanned %q", scanned)
	}
	want := "ssh-ng://ank@spirit x86_64-linux /run/agenix/remoteBuildKey 12 10 big-parallel,kvm - -\n" +
		"ssh-ng://nixremote@ghost001 aarch64-linux /k 2 1 - - " + base64.StdEncoding.EncodeToString([]byte(ghostKey)) + "\n"
	if got := readBuilders(t, dir); got != want {
		t.Fatalf("file:\n%s\nwant:\n%s", got, want)
	}
}

func TestBuildersAddNeedsASystem(t *testing.T) {
	if _, err := runBuilders(t, setup(t), "add", "oppy", "--no-host-key"); err == nil {
		t.Fatal("added a builder with no system")
	}
}

func TestBuildersRmAndReset(t *testing.T) {
	dir := setup(t)
	if _, err := runBuilders(t, dir, "rm", "spirit", "ghost001"); err != nil {
		t.Fatal(err)
	}
	if got := readBuilders(t, dir); got != "" {
		t.Fatalf("left %q", got)
	}
	if _, err := runBuilders(t, dir, "rm", "spirit"); err == nil {
		t.Error("removed a builder that is not there")
	}
	out, err := runBuilders(t, dir, "reset")
	if err != nil {
		t.Fatal(err)
	}
	if got := readBuilders(t, dir); got != testSeed {
		t.Fatalf("reset to %q", got)
	}
	if !strings.Contains(out, "ghost001") {
		t.Errorf("output:\n%s", out)
	}
}

func writeFile(t *testing.T, path, content string) {
	t.Helper()
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
}

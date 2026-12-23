package main

import (
	"bytes"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/leoank/neusis/cli/internal/tmpl"
)

// neusis runs `neusis repo <args>` in dir.
func neusis(t *testing.T, dir string, args ...string) (string, error) {
	t.Helper()
	t.Chdir(dir)
	root := newRootCmd()
	var out bytes.Buffer
	root.SetOut(&out)
	root.SetErr(&out)
	root.SetArgs(append([]string{"repo"}, args...))
	err := root.Execute()
	if err != nil {
		out.WriteString(err.Error())
	}
	return out.String(), err
}

// fleet is a repository `neusis repo init` made, with a lab of each name.
func fleet(t *testing.T, labs ...string) string {
	t.Helper()
	t.Setenv("NEUSIS_OFFLINE", "1")
	t.Setenv("NEUSIS_CACHE_DIR", t.TempDir())
	tmpl.ResetCache()
	dir := filepath.Join(t.TempDir(), "fleet")
	if out, err := neusis(t, t.TempDir(), "init", dir, "--yes", "--lab", labs[0]); err != nil {
		t.Fatal(out)
	}
	for _, lab := range labs[1:] {
		if out, err := neusis(t, dir, "add", "lab", lab, "--yes"); err != nil {
			t.Fatal(out)
		}
	}
	return dir
}

func read(t *testing.T, elem ...string) string {
	t.Helper()
	b, err := os.ReadFile(filepath.Join(elem...))
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

func TestTheOnlyLabIsTheDefault(t *testing.T) {
	dir := fleet(t, "den")
	if out, err := neusis(t, dir, "add", "machine", "box", "--yes", "--system", "x86_64-linux"); err != nil {
		t.Fatal(out)
	}
	if s := read(t, dir, "modules/labs/den/machines/box.nix"); !strings.Contains(s, placeholderKey) {
		t.Errorf("no placeholder for the key:\n%s", s)
	}
	if out, err := neusis(t, dir, "add", "user", "al", "--yes"); err != nil {
		t.Fatal(out)
	}
	if s := read(t, dir, "modules/users/al/al.nix"); !strings.Contains(s, "labs.den.access.bindings") {
		t.Errorf("no role in the lab:\n%s", s)
	}
}

func TestALabHasToBeNamedAndExist(t *testing.T) {
	dir := fleet(t, "one", "two")
	for _, c := range []struct {
		args []string
		want string
	}{
		{[]string{"add", "machine", "box", "--yes", "--system", "x86_64-linux"}, "--lab is needed: one of one, two"},
		{[]string{"add", "user", "al", "--yes", "--lab", "three"}, `no lab "three"; there are: one, two`},
	} {
		if out, err := neusis(t, dir, c.args...); err == nil || !strings.Contains(out, c.want) {
			t.Errorf("%q: %s", c.args, out)
		}
	}
	if out, err := neusis(t, dir, "add", "machine", "box", "--yes", "--lab", "two", "--system", "x86_64-linux"); err != nil {
		t.Error(out)
	}
	read(t, dir, "modules/labs/two/machines/box.nix")
}

func TestUserKey(t *testing.T) {
	dir := fleet(t, "home")
	key := filepath.Join(t.TempDir(), "id")
	mustWriteFile(t, key, "-----BEGIN OPENSSH PRIVATE KEY-----")
	mustWriteFile(t, key+".pub", "ssh-ed25519 AAAA")

	if out, err := neusis(t, dir, "add", "user", "al", "--yes", "--ssh-key", key); err == nil || !strings.Contains(out, "private key") {
		t.Errorf("a private key was taken: %s", out)
	}
	if _, err := os.Stat(filepath.Join(dir, "modules/users/al")); err == nil {
		t.Error("and written")
	}
	if out, err := neusis(t, dir, "add", "user", "al", "--yes", "--ssh-key", key+".pub"); err != nil {
		t.Fatal(out)
	}
	if read(t, dir, "modules/users/al/al.pub") != "ssh-ed25519 AAAA" || !strings.Contains(read(t, dir, "modules/users/al/al.nix"), "sshKeys = [ ./al.pub ];") {
		t.Error("the key is not the user's")
	}
}

func TestAMacWithoutTheDarwinInput(t *testing.T) {
	dir := fleet(t, "home")
	out, err := neusis(t, dir, "add", "machine", "mac", "--yes", "--system", "aarch64-darwin")
	if err != nil || !strings.Contains(out, "no `darwin` flake input") {
		t.Errorf("%v: %s", err, out)
	}
}

func TestSecrets(t *testing.T) {
	dir := fleet(t, "home")
	if out, err := neusis(t, dir, "add", "secrets", "--yes"); err == nil {
		t.Errorf("set up for nobody's key: %s", out)
	}
	out, err := neusis(t, dir, "add", "secrets", "wifi", "--yes", "--master-identity", "/k", "--master-pubkey", "p")
	if err != nil || !strings.Contains(out, "agenix edit secrets/wifi.age") {
		t.Errorf("%v: %s", err, out)
	}
	read(t, dir, "modules/labs/home/secrets.nix")
}

func TestModuleTypeIsKnown(t *testing.T) {
	dir := fleet(t, "home")
	if out, err := neusis(t, dir, "add", "module", "m", "--yes", "--type", "agnostic"); err == nil || !strings.Contains(out, "system, nixos, darwin or home") {
		t.Errorf("%v: %s", err, out)
	}
}

func TestOutsideARepository(t *testing.T) {
	if out, err := neusis(t, t.TempDir(), "add", "lab", "x", "--yes"); err == nil || !strings.Contains(out, "neusis repo init") {
		t.Errorf("%v: %s", err, out)
	}
}

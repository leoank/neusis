package gen_test

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/leoank/neusis/cli/internal/gen"
	"github.com/leoank/neusis/cli/internal/scaffold"
	"github.com/leoank/neusis/cli/internal/tmpl"
)

// That what is written evaluates is .github/scripts/scaffold.sh's; here is where it goes and what
// varies in it.

func writer(t *testing.T) *scaffold.Writer {
	t.Helper()
	t.Setenv("NEUSIS_OFFLINE", "1")
	t.Setenv("NEUSIS_CACHE_DIR", t.TempDir())
	tmpl.ResetCache()
	return scaffold.New(t.TempDir())
}

// file returns what was written at path, and fails the test when nothing was.
func file(t *testing.T, w *scaffold.Writer, path string) string {
	t.Helper()
	b, err := os.ReadFile(filepath.Join(w.Root, path))
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

func has(t *testing.T, text string, wants ...string) {
	t.Helper()
	for _, want := range wants {
		if !strings.Contains(text, want) {
			t.Errorf("lacks %q:\n%s", want, text)
		}
	}
}

func must(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}

func TestRepoStyles(t *testing.T) {
	w := writer(t)
	must(t, gen.Repo(w, tmpl.Repo{Name: `a "fleet"`, Style: "plain", NeusisRef: "github:x/neusis"}))
	flake := file(t, w, "flake.nix")
	has(t, flake, `description = "a \"fleet\"";`, `url = "github:x/neusis";`, "neusis.flakeModules.testing")
	if strings.Contains(flake, "darwin") {
		t.Errorf("a fleet without a Mac has the darwin input:\n%s", flake)
	}
	if w.Exists("modules/dendritic.nix") {
		t.Error("the plain style has a dendritic.nix")
	}

	w = writer(t)
	must(t, gen.Repo(w, tmpl.Repo{Name: "f", Style: "dendritic", IncludeDarwin: true}))
	for _, p := range []string{"flake.nix", "modules/dendritic.nix"} {
		has(t, file(t, w, p), `darwin.follows = "darwin";`)
	}
}

func TestMachine(t *testing.T) {
	w := writer(t)
	must(t, gen.Machine(w, tmpl.Machine{Name: "box", Lab: "home", System: "x86_64-linux", HostPubkey: "k", StateVersion: "26.11"}))
	box := file(t, w, "modules/labs/home/machines/box.nix")
	has(t, box, "flake.neusis.labs.home.machines.box", `system.stateVersion = "26.11";`, "fileSystems")

	must(t, gen.Machine(w, tmpl.Machine{Name: "mac", Lab: "home", System: "aarch64-darwin", PrimaryUser: "al"}))
	mac := file(t, w, "modules/labs/home/machines/mac.nix")
	has(t, mac, `primaryUser = "al";`, "system.stateVersion = 7;")
	if strings.Contains(mac, "fileSystems") {
		t.Errorf("a Mac has file systems:\n%s", mac)
	}
}

func TestUserHasARoleInTheLab(t *testing.T) {
	w := writer(t)
	must(t, gen.User(w, tmpl.User{Name: "al", Username: "al", FullName: "Al", Shell: "bash", Role: "member", Lab: "work"}))
	al := file(t, w, "modules/users/al/al.nix")
	has(t, al, "flake.neusis.users.al", "sshKeys = [ ];", "flake.neusis.labs.work.access.bindings", `role = "member";`)
	if strings.Contains(al, "username") {
		t.Errorf("states the default username:\n%s", al)
	}
}

// Whichever comes first, a lab or the secrets, the lab has them.
func TestEveryLabHasTheSecrets(t *testing.T) {
	w := writer(t)
	must(t, gen.Lab(w, tmpl.Lab{Name: "before", StateVersion: "26.11"}))
	if w.Exists("modules/labs/before/secrets.nix") {
		t.Error("a lab has secrets that nobody set up")
	}
	must(t, gen.Secrets(w, tmpl.MasterIdentity{IdentityPath: "/k", Pubkey: "p"}))
	must(t, gen.Lab(w, tmpl.Lab{Name: "after", StateVersion: "26.11"}))
	for _, lab := range []string{"before", "after"} {
		has(t, file(t, w, "modules/labs/"+lab+"/secrets.nix"), "flake.neusis.labs."+lab+".secrets")
	}
	has(t, file(t, w, "secrets/master-identities.nix"), `identity = "/k";`)
}

func TestModuleTypes(t *testing.T) {
	for typ, wants := range map[string][]string{
		"system": {"modules.nixos.m = module;", "modules.darwin.m = module;"},
		"nixos":  {"flake.neusis.modules.nixos.m ="},
		"darwin": {"flake.neusis.modules.darwin.m ="},
		"home":   {"flake.neusis.modules.home.m ="},
	} {
		w := writer(t)
		must(t, gen.Module(w, tmpl.Module{Name: "m", Type: typ}))
		has(t, file(t, w, "modules/m/m.nix"), append(wants, `mkEnableOption "m"`)...)
		has(t, file(t, w, "modules/m/m.test.nix"), "neusis.m.enable = true;")
	}
}

func TestAnExistingFileIsKept(t *testing.T) {
	w := writer(t)
	must(t, gen.Package(w, tmpl.Package{Name: "p"}))
	path := filepath.Join(w.Root, "modules/packages/p/p.nix")
	must(t, os.WriteFile(path, []byte("mine"), 0o644))
	must(t, gen.Package(w, tmpl.Package{Name: "p"}))
	if got := file(t, w, "modules/packages/p/p.nix"); got != "mine" {
		t.Errorf("overwrote it: %s", got)
	}
	w.Force = true
	must(t, gen.Package(w, tmpl.Package{Name: "p"}))
	has(t, file(t, w, "modules/packages/p/p.nix"), "packages.p")
}

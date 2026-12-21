package builders

import (
	"encoding/base64"
	"reflect"
	"testing"
)

const spiritKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJUYYQCN1rhnyZ8HIIy4SgF3wvoapeqiCJRhfusTDFiK"

// What build-client seeds: no host key column (the keys are in known_hosts).
const seeded = `ssh-ng://ank@spirit x86_64-linux /etc/nix/remote-build-key 12 10 big-parallel,benchmark,kvm,nixos-test - -
ssh-ng://nixremote@ghost001 aarch64-linux /etc/nix/remote-build-key 2 1 benchmark - -
`

func TestParseLine(t *testing.T) {
	m, err := ParseLine("ssh-ng://ank@spirit x86_64-linux,i686-linux /k 12 10 kvm,nixos-test big-parallel " +
		base64.StdEncoding.EncodeToString([]byte(spiritKey)))
	if err != nil {
		t.Fatal(err)
	}
	want := Machine{
		URI:               "ssh-ng://ank@spirit",
		Systems:           []string{"x86_64-linux", "i686-linux"},
		SSHKey:            "/k",
		MaxJobs:           12,
		SpeedFactor:       10,
		SupportedFeatures: []string{"kvm", "nixos-test"},
		MandatoryFeatures: []string{"big-parallel"},
		HostKey:           spiritKey,
	}
	if !reflect.DeepEqual(m, want) {
		t.Fatalf("got %+v\nwant %+v", m, want)
	}
	if m.Host() != "spirit" || m.User() != "ank" {
		t.Errorf("host %q user %q", m.Host(), m.User())
	}
}

func TestParseLineDefaultsMissingColumns(t *testing.T) {
	m, err := ParseLine("ssh://builder")
	if err != nil {
		t.Fatal(err)
	}
	if m.MaxJobs != 1 || m.SpeedFactor != 1 || m.Systems != nil || m.HostKey != "" || m.User() != "" {
		t.Errorf("defaults: %+v", m)
	}
}

func TestParseLineRejects(t *testing.T) {
	for _, l := range []string{
		"ssh://b x86_64-linux - many 1",
		"ssh://b x86_64-linux - 0 1",
		"ssh://b x86_64-linux - 1 1 - - not!base64",
		"ssh://b a b c d e f g h",
	} {
		if _, err := ParseLine(l); err == nil {
			t.Errorf("accepted %q", l)
		}
	}
}

func TestLineRoundTrips(t *testing.T) {
	f, err := Parse(seeded)
	if err != nil {
		t.Fatal(err)
	}
	if got := f.String(); got != seeded {
		t.Fatalf("round trip:\n%s\nwant\n%s", got, seeded)
	}
}

func TestParseKeepsCommentsAndIncludes(t *testing.T) {
	text := "# mine\n\n@/etc/nix/machines\nssh://a x86_64-linux;ssh://b aarch64-linux\n" + seeded
	f, err := Parse(text)
	if err != nil {
		t.Fatal(err)
	}
	if len(f.Machines()) != 2 {
		t.Errorf("machines: %d", len(f.Machines()))
	}
	if f.String() != text {
		t.Errorf("not kept:\n%s", f.String())
	}
}

func TestParseEmpty(t *testing.T) {
	f, err := Parse("")
	if err != nil || f.String() != "" || len(f.Machines()) != 0 {
		t.Fatalf("%v %q", err, f.String())
	}
}

func TestUpsertReplacesInPlaceOrAppends(t *testing.T) {
	f, _ := Parse("# top\n" + seeded)
	oppy := Machine{URI: "ssh-ng://ank@oppy", Systems: []string{"x86_64-linux"}, SSHKey: "/k", MaxJobs: 4, SpeedFactor: 2, HostKey: spiritKey}
	if f.Upsert(oppy) {
		t.Error("oppy reported as replaced")
	}
	spirit := Machine{URI: "ssh-ng://nixremote@spirit", Systems: []string{"x86_64-linux"}, SSHKey: "/k", MaxJobs: 2, SpeedFactor: 1}
	if !f.Upsert(spirit) {
		t.Error("spirit not reported as replaced")
	}
	want := "# top\n" +
		"ssh-ng://nixremote@spirit x86_64-linux /k 2 1 - - -\n" +
		"ssh-ng://nixremote@ghost001 aarch64-linux /etc/nix/remote-build-key 2 1 benchmark - -\n" +
		"ssh-ng://ank@oppy x86_64-linux /k 4 2 - - " + base64.StdEncoding.EncodeToString([]byte(spiritKey)) + "\n"
	if got := f.String(); got != want {
		t.Fatalf("got\n%s\nwant\n%s", got, want)
	}
}

func TestRemove(t *testing.T) {
	f, _ := Parse(seeded + "ssh://root@spirit x86_64-linux\n")
	if n := f.Remove("spirit"); n != 2 {
		t.Errorf("removed %d", n)
	}
	if n := f.Remove("nowhere"); n != 0 {
		t.Errorf("removed %d", n)
	}
	if got := f.String(); got != "ssh-ng://nixremote@ghost001 aarch64-linux /etc/nix/remote-build-key 2 1 benchmark - -\n" {
		t.Errorf("left %q", got)
	}
}

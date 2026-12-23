// Package wizard holds shared defaults, option catalogues, and small
// validation/help helpers used by the interactive forms.
// What an option means comes from the schema itself (internal/schema).
package wizard

import (
	"fmt"
	"regexp"
	"strings"
)

// Default flake refs and versions for a freshly generated repo. Moved with
// neusis's own by .github/scripts/move-pins.sh.
const (
	DefaultNeusisRef  = "github:leoank/neusis"
	DefaultNixpkgsRef = "github:nixos/nixpkgs/nixos-26.11"
	DefaultHMRef      = "github:nix-community/home-manager/release-26.11"
	DefaultDarwinRef  = "github:LnL7/nix-darwin/nix-darwin-26.11"
	DefaultLab        = "home"
	DefaultStyle      = "dendritic"
)

// StateVersion is the release DefaultNixpkgsRef is of: what is scaffolded now is created under it.
func StateVersion() string {
	return DefaultNixpkgsRef[strings.LastIndex(DefaultNixpkgsRef, "-")+1:]
}

// Systems offered in the machine wizard.
var Systems = []struct {
	System, Label string
}{
	{"x86_64-linux", "x86_64-linux — 64-bit Intel/AMD (NixOS)"},
	{"aarch64-linux", "aarch64-linux — 64-bit ARM (NixOS)"},
	{"aarch64-darwin", "aarch64-darwin — Apple Silicon (nix-darwin)"},
}

// Roles are those the scaffold gives a lab.
var Roles = []struct {
	Role, Help string
}{
	{"admin", "may log in and use sudo"},
	{"member", "may log in"},
}

var identRe = regexp.MustCompile(`^[a-zA-Z_][a-zA-Z0-9_-]*$`)

// ValidateIdent checks that s is a safe attribute-name / filename atom.
func ValidateIdent(s string) error {
	if strings.TrimSpace(s) == "" {
		return fmt.Errorf("must not be empty")
	}
	if !identRe.MatchString(s) {
		return fmt.Errorf("must start with a letter/underscore and contain only letters, digits, - or _")
	}
	return nil
}

// ValidateNonEmpty requires a non-blank string.
func ValidateNonEmpty(s string) error {
	if strings.TrimSpace(s) == "" {
		return fmt.Errorf("must not be empty")
	}
	return nil
}

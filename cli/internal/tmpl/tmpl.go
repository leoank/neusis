// Package tmpl holds the embedded scaffolding templates and the data
// models that drive them. Templates render valid Nix; Go's `{{ }}`
// action delimiters never collide with Nix's `${ }` interpolation.
package tmpl

import (
	"embed"
	"strings"
	"sync"
	"text/template"

	"github.com/leoank/neusis/cli/internal/source"
)

// generation names the templates' directory, here, on neusis's main and in the cache. A binary
// takes newer templates from main and fills them with its own data, so when what a template is
// given or where its result goes changes, the directory gets a new name, and a binary of before
// keeps its own templates. v1 (`files`) wrote registries.
const generation = "v2"

//go:embed v2
var files embed.FS

// Repo describes a whole generated fleet repository (used by `init`).
type Repo struct {
	Name          string // flake description / project name
	Style         string // "dendritic" | "plain"
	NeusisRef     string // flake ref for the neusis library input
	NixpkgsRef    string
	HMRef         string
	DarwinRef     string
	IncludeDarwin bool // pull in the nix-darwin input
}

// MasterIdentity is an agenix-rekey operator identity.
type MasterIdentity struct {
	IdentityPath string // string path to the private key (read at rekey time)
	Pubkey       string // its public key
}

// Lab is a lab: its machines and what they share.
type Lab struct {
	Name         string
	StateVersion string // home.stateVersion of its homes, e.g. "26.11"
}

// Machine is one machine of a lab.
type Machine struct {
	Name         string // also its hostname
	System       string // e.g. "x86_64-linux", "aarch64-darwin"
	ComputerName string // darwin only, optional
	HostPubkey   string
	PrimaryUser  string // optional
	Lab          string
	StateVersion string // system.stateVersion on NixOS, e.g. "26.11"
}

// User is one person, and their role in a lab.
type User struct {
	Name     string
	Username string
	FullName string
	Shell    string
	Role     string // a role of the lab
	Lab      string
	KeyFile  string // relative nix path to a copied public key, or "" if none
}

// Module is a module of the fleet's own.
type Module struct {
	Name        string
	Type        string // "system" (NixOS and nix-darwin) | "nixos" | "darwin" | "home"
	Description string
}

// Where says what imports the module.
func (m Module) Where() string {
	return map[string]string{
		"system": "NixOS and nix-darwin machine", "nixos": "NixOS machine",
		"darwin": "nix-darwin machine", "home": "home",
	}[m.Type]
}

// Summary is what mkEnableOption is given.
func (m Module) Summary() string {
	if m.Description != "" {
		return m.Description
	}
	return m.Name
}

// Class is the list in flake.neusis.modules its test takes it from.
func (m Module) Class() string {
	if m.Type == "system" {
		return "nixos"
	}
	return m.Type
}

// Package is a package of the flake.
type Package struct {
	Name        string
	Description string
}

// IsDarwin reports whether the machine is a Mac.
func (m Machine) IsDarwin() bool { return strings.HasSuffix(m.System, "darwin") }

var funcs = template.FuncMap{
	"nixStr": func(s string) string {
		r := strings.NewReplacer(`\`, `\\`, `"`, `\"`, `$`, `\$`)
		return `"` + r.Replace(s) + `"`
	},
}

var (
	parseMu sync.Mutex
	parsed  = map[string]*template.Template{}
)

// Files returns every template key (path relative to the generation's directory).
func Files() []string {
	names, err := allFiles(generation)
	if err != nil {
		return nil
	}
	out := make([]string, 0, len(names))
	for _, n := range names {
		out = append(out, strings.TrimPrefix(n, generation+"/"))
	}
	return out
}

func allFiles(dir string) ([]string, error) {
	var out []string
	entries, err := files.ReadDir(dir)
	if err != nil {
		return nil, err
	}
	for _, e := range entries {
		p := dir + "/" + e.Name()
		if e.IsDir() {
			sub, err := allFiles(p)
			if err != nil {
				return nil, err
			}
			out = append(out, sub...)
			continue
		}
		out = append(out, p)
	}
	return out, nil
}

// Get returns the parsed template for key (path relative to the generation's directory),
// preferring a cached remote copy over the embedded one, or nil if the
// key is unknown. A malformed remote override falls back to embedded.
func Get(key string) *template.Template {
	parseMu.Lock()
	defer parseMu.Unlock()
	if t, ok := parsed[key]; ok {
		return t
	}
	embedded, err := files.ReadFile(generation + "/" + key)
	if err != nil {
		return nil
	}
	b := source.Resolve("tmpl-"+generation, key, embedded)
	t, err := template.New(key).Funcs(funcs).Parse(string(b))
	if err != nil {
		t = template.Must(template.New(key).Funcs(funcs).Parse(string(embedded)))
	}
	parsed[key] = t
	return t
}

// Specs lists the source refresh specs for every template file.
func Specs() []source.Spec {
	keys := Files()
	out := make([]source.Spec, 0, len(keys))
	for _, k := range keys {
		out = append(out, source.Spec{
			Subdir:     "tmpl-" + generation,
			Rel:        k,
			RemotePath: "cli/internal/tmpl/" + generation + "/" + k,
		})
	}
	return out
}

// ResetCache drops the in-memory parsed template cache.
func ResetCache() {
	parseMu.Lock()
	defer parseMu.Unlock()
	parsed = map[string]*template.Template{}
}

// Package gen renders a fleet's repository, or one lab, machine, user, module or package of it,
// into a directory via the scaffold writer.
package gen

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/leoank/neusis/cli/internal/scaffold"
	"github.com/leoank/neusis/cli/internal/tmpl"
)

func render(w *scaffold.Writer, relPath, tmplKey string, data any) error {
	t := tmpl.Get(tmplKey)
	if t == nil {
		return fmt.Errorf("template %q not found", tmplKey)
	}
	return w.Render(relPath, t, data)
}

// Repo writes what every fleet has, before its first lab.
func Repo(w *scaffold.Writer, r tmpl.Repo) error {
	files := [][2]string{
		{"flake.nix", r.Style + "/flake.nix.tmpl"},
		{"modules/systems.nix", "common/systems.nix.tmpl"},
		{"modules/shell.nix", "common/shell.nix.tmpl"},
		{".gitignore", "common/gitignore.tmpl"},
		{"README.md", "common/README.md.tmpl"},
	}
	if r.Style == "dendritic" {
		files = append(files, [2]string{"modules/dendritic.nix", "dendritic/dendritic.nix.tmpl"})
	}
	for _, f := range files {
		if err := render(w, f[0], f[1], r); err != nil {
			return err
		}
	}
	return nil
}

// Labs returns the names of the labs in the repository at root: the directories of modules/labs.
func Labs(root string) []string {
	entries, _ := os.ReadDir(filepath.Join(root, "modules", "labs"))
	var names []string
	for _, e := range entries {
		if e.IsDir() {
			names = append(names, e.Name())
		}
	}
	return names
}

const masterIdentities = "secrets/master-identities.nix"

// HasSecrets reports whether secrets have been set up in the repository at root.
func HasSecrets(root string) bool {
	_, err := os.Stat(filepath.Join(root, filepath.FromSlash(masterIdentities)))
	return err == nil
}

// Where the file that is a lab, a machine, a user, a module or a package is.
func LabPath(name string) string { return "modules/labs/" + name + "/lab.nix" }
func MachinePath(lab, name string) string {
	return "modules/labs/" + lab + "/machines/" + name + ".nix"
}
func UserPath(name string) string    { return "modules/users/" + name + "/" + name + ".nix" }
func ModulePath(name string) string  { return "modules/" + name + "/" + name + ".nix" }
func PackagePath(name string) string { return "modules/packages/" + name + "/" + name + ".nix" }

// Lab writes a lab, and how its secrets are kept if the repository has any.
func Lab(w *scaffold.Writer, l tmpl.Lab) error {
	if err := render(w, LabPath(l.Name), "common/lab.nix.tmpl", l); err != nil {
		return err
	}
	if HasSecrets(w.Root) {
		return labSecrets(w, l.Name)
	}
	return nil
}

func labSecrets(w *scaffold.Writer, lab string) error {
	return render(w, "modules/labs/"+lab+"/secrets.nix", "common/lab-secrets.nix.tmpl", tmpl.Lab{Name: lab})
}

// Secrets sets up agenix-rekey: whose key decrypts the sources, the `agenix` command, and every
// lab's `secrets`.
func Secrets(w *scaffold.Writer, id tmpl.MasterIdentity) error {
	if err := render(w, masterIdentities, "common/master-identities.nix.tmpl", id); err != nil {
		return err
	}
	if err := render(w, "modules/secrets.nix", "common/secrets.nix.tmpl", nil); err != nil {
		return err
	}
	if err := w.WriteFile("secrets/rekeyed/.gitkeep", nil); err != nil {
		return err
	}
	for _, lab := range Labs(w.Root) {
		if err := labSecrets(w, lab); err != nil {
			return err
		}
	}
	return nil
}

// Machine writes a machine of a lab.
func Machine(w *scaffold.Writer, m tmpl.Machine) error {
	return render(w, MachinePath(m.Lab, m.Name), "common/machine.nix.tmpl", m)
}

// User writes a person, and their role in a lab.
func User(w *scaffold.Writer, u tmpl.User) error {
	return render(w, UserPath(u.Name), "common/user.nix.tmpl", u)
}

// Module writes a module of the fleet's own, and its test beside it.
func Module(w *scaffold.Writer, m tmpl.Module) error {
	path := ModulePath(m.Name)
	if err := render(w, path, "common/module.nix.tmpl", m); err != nil {
		return err
	}
	return render(w, strings.TrimSuffix(path, ".nix")+".test.nix", "common/module.test.nix.tmpl", m)
}

// Package writes a package.
func Package(w *scaffold.Writer, p tmpl.Package) error {
	return render(w, PackagePath(p.Name), "common/package.nix.tmpl", p)
}

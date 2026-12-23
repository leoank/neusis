package main

import (
	"bytes"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strings"

	"github.com/charmbracelet/huh"
	"github.com/leoank/neusis/cli/internal/gen"
	"github.com/leoank/neusis/cli/internal/nix"
	"github.com/leoank/neusis/cli/internal/scaffold"
	"github.com/leoank/neusis/cli/internal/schema"
	"github.com/leoank/neusis/cli/internal/source"
	"github.com/leoank/neusis/cli/internal/tmpl"
	"github.com/leoank/neusis/cli/internal/wizard"
	"github.com/spf13/cobra"
)

func newAddCmd() *cobra.Command {
	add := &cobra.Command{
		Use:   "add",
		Short: "Add a machine, user, lab, module, package or secrets to the current repository",
	}
	add.AddCommand(
		newAddMachineCmd(),
		newAddUserCmd(),
		newAddLabCmd(),
		newAddModuleCmd(),
		newAddPackageCmd(),
		newAddSecretsCmd(),
	)
	return add
}

// openRepo finds the enclosing repo and returns a writer rooted there.
// It also kicks off a best-effort, TTL-gated refresh of templates/schema
// from the neusis repo so `add` uses the latest copies when online.
func openRepo(force bool) (*scaffold.Writer, string, error) {
	source.MaybeRefresh(allSpecs())
	cwd, err := os.Getwd()
	if err != nil {
		return nil, "", err
	}
	root, err := findRepoRoot(cwd)
	if err != nil {
		return nil, "", err
	}
	w := scaffold.New(root)
	w.Force = force
	return w, root, nil
}

// isNew fails when what is about to be added is there already: writing nothing is not adding it.
func isNew(w *scaffold.Writer, path, what string) error {
	if w.Force || !w.Exists(path) {
		return nil
	}
	return fmt.Errorf("%s is there already (%s); --force overwrites it", what, path)
}

// labOf is the lab that a machine or user goes into: the one named, or the only one there is.
func labOf(root, named string) (string, error) {
	labs := gen.Labs(root)
	if named == "" && len(labs) == 1 {
		return labs[0], nil
	}
	if slices.Contains(labs, named) {
		return named, nil
	}
	if len(labs) == 0 {
		return "", fmt.Errorf("the repository has no lab (no directory in modules/labs); run `neusis repo add lab <name>`")
	}
	if named == "" {
		return "", fmt.Errorf("--lab is needed: one of %s", strings.Join(labs, ", "))
	}
	return "", fmt.Errorf("no lab %q; there are: %s", named, strings.Join(labs, ", "))
}

func finish(cmd *cobra.Command, w *scaffold.Writer, root string) {
	out := cmd.OutOrStdout()
	reportWritten(out, w)
	if nix.IsRepo(root) {
		_ = nix.GitAdd(cmd.Context(), root, w.Written()...)
	}
}

// ---- add machine ----

func newAddMachineCmd() *cobra.Command {
	var (
		system      string
		pubkey      string
		primaryUser string
		lab         string
		force       bool
		yes         bool
	)
	cmd := &cobra.Command{
		Use:   "machine [name]",
		Short: "Add a machine to a lab",
		Args:  cobra.MaximumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			w, root, err := openRepo(force)
			if err != nil {
				return err
			}
			m := tmpl.Machine{
				System:       system,
				HostPubkey:   pubkey,
				PrimaryUser:  primaryUser,
				StateVersion: wizard.StateVersion(),
			}
			if len(args) == 1 {
				m.Name = args[0]
			}
			if m.Lab, err = labOf(root, lab); err != nil {
				return err
			}
			if !yes && isTTY() {
				if err := runMachineForm(&m); err != nil {
					return err
				}
				if m.Lab, err = labOf(root, m.Lab); err != nil {
					return err
				}
			}
			normalizeMachine(&m)
			if err := validateMachine(m); err != nil {
				return err
			}
			if err := isNew(w, gen.MachinePath(m.Lab, m.Name), "machine "+m.Name); err != nil {
				return err
			}
			if err := gen.Machine(w, m); err != nil {
				return err
			}
			fmt.Fprintf(cmd.OutOrStdout(), "Added machine %q to lab %q:\n", m.Name, m.Lab)
			finish(cmd, w, root)
			if m.IsDarwin() && !hasDarwinInput(root) {
				warnMissingDarwinInput(cmd, root)
			}
			return nil
		},
	}
	f := cmd.Flags()
	f.StringVar(&system, "system", "", "target system (e.g. x86_64-linux, aarch64-darwin)")
	f.StringVar(&pubkey, "host-pubkey", "", "SSH host public key")
	f.StringVar(&primaryUser, "primary-user", "", "primary user (darwin)")
	f.StringVar(&lab, "lab", "", "the lab it belongs to (default: the only one)")
	f.BoolVar(&force, "force", false, "overwrite an existing file")
	f.BoolVar(&yes, "yes", false, "non-interactive: use flags and defaults")
	return cmd
}

// warnMissingDarwinInput tells the user a nix-darwin host won't build
// until the repo declares a `darwin` flake input, with the exact fix
// for its flake style.
func warnMissingDarwinInput(cmd *cobra.Command, root string) {
	err := cmd.ErrOrStderr()
	block := `    darwin = {
      url = "` + wizard.DefaultDarwinRef + `";
      inputs.nixpkgs.follows = "nixpkgs";
    };`
	fmt.Fprintln(err, "\nwarning: this repo has no `darwin` flake input; this host won't build until you add one.")
	if isDendritic(root) {
		fmt.Fprintln(err, "Add it to modules/dendritic.nix under `flake-file.inputs`:")
		fmt.Fprintln(err, block)
		fmt.Fprintln(err, "then: git add . && nix run .#write-flake && nix flake lock")
	} else {
		fmt.Fprintln(err, "Add it to flake.nix under `inputs`:")
		fmt.Fprintln(err, block)
		fmt.Fprintln(err, "then: nix flake lock")
	}
}

func runMachineForm(m *tmpl.Machine) error {
	if m.System == "" {
		m.System = wizard.Systems[0].System
	}
	sysOpts := make([]huh.Option[string], 0, len(wizard.Systems))
	for _, s := range wizard.Systems {
		sysOpts = append(sysOpts, huh.NewOption(s.Label, s.System))
	}
	form := huh.NewForm(
		huh.NewGroup(
			huh.NewInput().
				Title("Machine name").
				Description("Also its hostname (e.g. laptop).").
				Value(&m.Name).
				Validate(wizard.ValidateIdent),
			huh.NewSelect[string]().
				Title("System").
				Description(schema.HelpOr("machine", "system", "Target architecture. Sets nixpkgs.hostPlatform and picks the builder (NixOS vs nix-darwin).")).
				Options(sysOpts...).
				Value(&m.System),
			huh.NewInput().
				Title("Lab").
				Description("The lab it belongs to.").
				Value(&m.Lab).
				Validate(wizard.ValidateIdent),
			huh.NewInput().
				Title("SSH host public key").
				Description(schema.HelpOr("machine", "hostPubkey", "Used by agenix-rekey to encrypt per-host secrets. Leave blank to fill in later.")).
				Value(&m.HostPubkey),
			huh.NewInput().
				Title("Primary user").
				Description(schema.HelpOr("machine", "primaryUser", "On Darwin, wired to system.primaryUser (homebrew, activation). Optional.")).
				Value(&m.PrimaryUser),
		),
	)
	return form.Run()
}

// placeholderKey is well formed, so a fleet evaluates before its machines are there; `neusis repo
// doctor` tells it from a real one.
const placeholderKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"

func normalizeMachine(m *tmpl.Machine) {
	if m.HostPubkey == "" {
		m.HostPubkey = placeholderKey
	}
}

func validateMachine(m tmpl.Machine) error {
	if err := wizard.ValidateIdent(m.Name); err != nil {
		return fmt.Errorf("machine name: %w", err)
	}
	if m.System == "" {
		return fmt.Errorf("system is required (use --system)")
	}
	return nil
}

// ---- add user ----

func newAddUserCmd() *cobra.Command {
	var (
		fullName string
		shell    string
		role     string
		lab      string
		keyPath  string
		force    bool
		yes      bool
	)
	cmd := &cobra.Command{
		Use:   "user [name]",
		Short: "Add a person to the fleet",
		Args:  cobra.MaximumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			w, root, err := openRepo(force)
			if err != nil {
				return err
			}
			u := tmpl.User{
				FullName: fullName,
				Shell:    shell,
				Role:     role,
			}
			if len(args) == 1 {
				u.Name = args[0]
				u.Username = args[0]
			}
			if u.Shell == "" {
				u.Shell = "bash"
			}
			if u.Role == "" {
				u.Role = "admin"
			}
			if u.Lab, err = labOf(root, lab); err != nil {
				return err
			}
			interactive := !yes && isTTY()
			if interactive {
				if keyPath, err = runUserForm(&u, keyPath); err != nil {
					return err
				}
				if u.Lab, err = labOf(root, u.Lab); err != nil {
					return err
				}
			}
			// all that can be wrong is found before anything is written
			normalizeUser(&u)
			if err := wizard.ValidateIdent(u.Name); err != nil {
				return fmt.Errorf("user name: %w", err)
			}
			if err := newUser(cmd.ErrOrStderr(), w, &u); err != nil {
				return err
			}
			if keyPath != "" {
				if err := copyUserKey(w, &u, keyPath); err != nil {
					return err
				}
			}
			if err := gen.User(w, u); err != nil {
				return err
			}
			fmt.Fprintf(cmd.OutOrStdout(), "Added user %q, %s in lab %q:\n", u.Name, u.Role, u.Lab)
			finish(cmd, w, root)
			return nil
		},
	}
	f := cmd.Flags()
	f.StringVar(&fullName, "full-name", "", "human-readable full name")
	f.StringVar(&shell, "shell", "", "login shell (default: bash)")
	f.StringVar(&role, "role", "", "their role in the lab: admin, member, or one you wrote (default: admin)")
	f.StringVar(&lab, "lab", "", "the lab they have the role in (default: the only one)")
	f.StringVar(&keyPath, "ssh-key", "", "path to a public SSH key to copy in")
	f.BoolVar(&force, "force", false, "overwrite an existing file")
	f.BoolVar(&yes, "yes", false, "non-interactive: use flags and defaults")
	return cmd
}

// runUserForm asks for a user, starting from u and the path of their public key, and returns the
// path.
func runUserForm(u *tmpl.User, keyPath string) (string, error) {
	roleOpts := make([]huh.Option[string], 0, len(wizard.Roles))
	for _, r := range wizard.Roles {
		roleOpts = append(roleOpts, huh.NewOption(r.Role+" — "+r.Help, r.Role))
	}
	form := huh.NewForm(
		huh.NewGroup(
			huh.NewInput().
				Title("Username").
				Description(schema.HelpOr("user", "username", "System username and attribute key.")).
				Value(&u.Name).
				Validate(wizard.ValidateIdent),
			huh.NewInput().
				Title("Full name").
				Description(schema.HelpOr("user", "fullName", "Human-readable full name.")).
				Value(&u.FullName),
			huh.NewInput().
				Title("Login shell").
				Description(schema.HelpOr("user", "shell", "e.g. bash, zsh, fish.")).
				Value(&u.Shell),
			huh.NewSelect[string]().
				Title("Role").
				Description("What they may do on the lab's machines (`access.roles`).").
				Options(roleOpts...).
				Value(&u.Role),
			huh.NewInput().
				Title("Lab").
				Description("Where they have the role.").
				Value(&u.Lab).
				Validate(wizard.ValidateIdent),
			huh.NewInput().
				Title("Public SSH key path").
				Description(schema.HelpOr("user", "sshKeys", "Public SSH key files authorized for this user.")+" Copied beside the user's file; blank to add later.").
				Value(&keyPath),
		),
	)
	err := form.Run()
	return keyPath, err
}

func copyUserKey(w *scaffold.Writer, u *tmpl.User, keyPath string) error {
	data, err := os.ReadFile(keyPath)
	if err != nil {
		return fmt.Errorf("read ssh key: %w", err)
	}
	if err := wizard.ValidateIdent(u.Name); err != nil {
		return fmt.Errorf("user name: %w", err)
	}
	if bytes.Contains(data, []byte("PRIVATE KEY")) {
		return fmt.Errorf("%s is a private key; give the public one (%s.pub)", keyPath, keyPath)
	}
	path := strings.TrimSuffix(gen.UserPath(u.Name), ".nix") + ".pub"
	if there, err := os.ReadFile(filepath.Join(w.Root, path)); err == nil && !w.Force && !bytes.Equal(there, data) {
		return fmt.Errorf("%s is there already, and is another key; --force overwrites it", path)
	}
	if err := w.WriteFile(path, data); err != nil {
		return err
	}
	u.KeyFile = "./" + u.Name + ".pub"
	return nil
}

// newUser fails for a user there is, after writing to out what gives them a role in a lab their
// file does not name. Written there and not in the error, whose lines are joined when it is shown.
func newUser(out io.Writer, w *scaffold.Writer, u *tmpl.User) error {
	path := gen.UserPath(u.Name)
	if err := isNew(w, path, "user "+u.Name); err == nil {
		return nil
	}
	b, err := os.ReadFile(filepath.Join(w.Root, path))
	if err == nil && !strings.Contains(string(b), "labs."+u.Lab+".") {
		fmt.Fprintf(out, `For a role in the lab %[1]s, add to %[2]s:

  flake.neusis.labs.%[1]s.access.bindings = [
    {
      users = [ "%[3]s" ];
      role = "%[4]s";
    }
  ];

`, u.Lab, path, u.Name, u.Role)
	}
	return isNew(w, path, "user "+u.Name)
}

func normalizeUser(u *tmpl.User) {
	if u.Username == "" {
		u.Username = u.Name
	}
	if u.FullName == "" {
		u.FullName = u.Name
	}
}

// ---- add lab ----

func newAddLabCmd() *cobra.Command {
	var force, yes bool
	cmd := &cobra.Command{
		Use:   "lab [name]",
		Short: "Add a lab: machines, and what they share",
		Args:  cobra.MaximumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			w, root, err := openRepo(force)
			if err != nil {
				return err
			}
			l := tmpl.Lab{StateVersion: wizard.StateVersion()}
			if len(args) == 1 {
				l.Name = args[0]
			}
			if l.Name == "" && !yes && isTTY() {
				form := huh.NewForm(huh.NewGroup(
					huh.NewInput().
						Title("Lab name").
						Description("e.g. home, work").
						Value(&l.Name).
						Validate(wizard.ValidateIdent),
				))
				if err := form.Run(); err != nil {
					return err
				}
			}
			if err := wizard.ValidateIdent(l.Name); err != nil {
				return fmt.Errorf("lab name: %w", err)
			}
			if err := isNew(w, gen.LabPath(l.Name), "lab "+l.Name); err != nil {
				return err
			}
			if err := gen.Lab(w, l); err != nil {
				return err
			}
			fmt.Fprintf(cmd.OutOrStdout(), "Added lab %q:\n", l.Name)
			finish(cmd, w, root)
			return nil
		},
	}
	cmd.Flags().BoolVar(&force, "force", false, "overwrite an existing file")
	cmd.Flags().BoolVar(&yes, "yes", false, "non-interactive: use flags and defaults")
	return cmd
}

// ---- add secrets ----

func newAddSecretsCmd() *cobra.Command {
	var (
		masterID  string
		masterPub string
		force     bool
		yes       bool
	)
	cmd := &cobra.Command{
		Use:   "secrets [name]",
		Short: "Set up agenix-rekey secrets, or scaffold a named secret",
		Long: `Set up agenix-rekey, once: whose key decrypts the secrets, and where each lab
keeps them. With a name, say how to add a secret of that name.`,
		Args: cobra.MaximumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			w, root, err := openRepo(force)
			if err != nil {
				return err
			}
			out := cmd.OutOrStdout()

			if !gen.HasSecrets(root) {
				id := tmpl.MasterIdentity{IdentityPath: masterID, Pubkey: masterPub}
				if !yes && isTTY() {
					if err := runMasterIdentityForm(&id); err != nil {
						return err
					}
				}
				if id.IdentityPath == "" || id.Pubkey == "" {
					return fmt.Errorf("secrets are not set up yet; provide --master-identity and --master-pubkey (or run interactively)")
				}
				if err := gen.Secrets(w, id); err != nil {
					return err
				}
				fmt.Fprintln(out, "Set up secrets:")
				finish(cmd, w, root)
				fmt.Fprintln(out, "\nEvery lab has them now, and labs added later will. `agenix` is in `nix develop`.")
			} else {
				fmt.Fprintln(out, "Secrets are set up already (secrets/master-identities.nix).")
			}

			if len(args) == 1 {
				printSecretWorkflow(cmd, args[0])
			}
			return nil
		},
	}
	f := cmd.Flags()
	f.StringVar(&masterID, "master-identity", "", "path to your agenix-rekey master private key")
	f.StringVar(&masterPub, "master-pubkey", "", "public key matching --master-identity")
	f.BoolVar(&force, "force", false, "overwrite existing files")
	f.BoolVar(&yes, "yes", false, "non-interactive: use flags, skip prompts")
	return cmd
}

// printSecretWorkflow says how to add one secret. Which machine or home has it is written in that
// machine's or user's own file, so it is not done here.
func printSecretWorkflow(cmd *cobra.Command, name string) {
	fmt.Fprintf(cmd.OutOrStdout(), `
To add the secret %[1]q:
  1. write it:                    agenix edit secrets/%[1]s.age
  2. in a machine's module:       age.secrets.%[1]s.rekeyFile = <path to>/secrets/%[1]s.age;
     the program that needs it reads the file config.age.secrets.%[1]s.path
  3. encrypt it for the machine:  agenix rekey
  4. commit secrets/
`, name)
}

// ---- add module ----

func newAddModuleCmd() *cobra.Command {
	var (
		modType     string
		description string
		force       bool
		yes         bool
	)
	cmd := &cobra.Command{
		Use:   "module [name]",
		Short: "Add a module of the fleet's own, with its test (system, nixos, darwin, home)",
		Args:  cobra.MaximumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			w, root, err := openRepo(force)
			if err != nil {
				return err
			}
			m := tmpl.Module{
				Type:        modType,
				Description: description,
			}
			if len(args) == 1 {
				m.Name = args[0]
			}
			if m.Type == "" {
				m.Type = "system"
			}
			interactive := !yes && isTTY()
			if interactive {
				if err := runModuleForm(&m); err != nil {
					return err
				}
			}
			m.Type = normalizeModuleType(m.Type)
			if err := validateModule(m); err != nil {
				return err
			}
			if err := isNew(w, gen.ModulePath(m.Name), "module "+m.Name); err != nil {
				return err
			}
			if err := gen.Module(w, m); err != nil {
				return err
			}
			fmt.Fprintf(cmd.OutOrStdout(), "Added %s module %q:\n", m.Type, m.Name)
			finish(cmd, w, root)
			return nil
		},
	}
	f := cmd.Flags()
	f.StringVarP(&modType, "type", "t", "system", "module type: system (NixOS and nix-darwin), nixos, darwin, home")
	f.StringVarP(&description, "description", "d", "", "description for options documentation")
	f.BoolVar(&force, "force", false, "overwrite an existing file")
	f.BoolVar(&yes, "yes", false, "non-interactive: use flags and defaults")
	return cmd
}

func runModuleForm(m *tmpl.Module) error {
	typeOpts := []huh.Option[string]{
		huh.NewOption("system — NixOS and nix-darwin alike", "system"),
		huh.NewOption("home — home-manager", "home"),
		huh.NewOption("nixos — NixOS only", "nixos"),
		huh.NewOption("darwin — nix-darwin only", "darwin"),
	}
	form := huh.NewForm(
		huh.NewGroup(
			huh.NewInput().
				Title("Module name").
				Description("Attribute name for the module (e.g. wireguard, backup).").
				Value(&m.Name).
				Validate(wizard.ValidateIdent),
			huh.NewSelect[string]().
				Title("Module type").
				Description("Scope and platform target for this module.").
				Options(typeOpts...).
				Value(&m.Type),
			huh.NewInput().
				Title("Description").
				Description("Short summary for option documentation (optional).").
				Value(&m.Description),
		),
	)
	return form.Run()
}

func normalizeModuleType(t string) string {
	switch strings.ToLower(strings.TrimSpace(t)) {
	case "hm", "home", "homemanager", "home-manager":
		return "home"
	case "nixos":
		return "nixos"
	case "darwin", "nix-darwin":
		return "darwin"
	default:
		return strings.ToLower(strings.TrimSpace(t))
	}
}

func validateModule(m tmpl.Module) error {
	if err := wizard.ValidateIdent(m.Name); err != nil {
		return fmt.Errorf("module name: %w", err)
	}
	switch m.Type {
	case "system", "home", "nixos", "darwin":
		return nil
	default:
		return fmt.Errorf("invalid module type %q; it is system, nixos, darwin or home", m.Type)
	}
}

// ---- add package ----

func newAddPackageCmd() *cobra.Command {
	var (
		description string
		force       bool
		yes         bool
	)
	cmd := &cobra.Command{
		Use:   "package [name]",
		Short: "Add a flake package",
		Args:  cobra.MaximumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			w, root, err := openRepo(force)
			if err != nil {
				return err
			}
			p := tmpl.Package{
				Description: description,
			}
			if len(args) == 1 {
				p.Name = args[0]
			}
			interactive := !yes && isTTY()
			if interactive {
				if err := runPackageForm(&p); err != nil {
					return err
				}
			}
			if err := wizard.ValidateIdent(p.Name); err != nil {
				return fmt.Errorf("package name: %w", err)
			}
			if err := isNew(w, gen.PackagePath(p.Name), "package "+p.Name); err != nil {
				return err
			}
			if err := gen.Package(w, p); err != nil {
				return err
			}
			fmt.Fprintf(cmd.OutOrStdout(), "Added package %q:\n", p.Name)
			finish(cmd, w, root)
			return nil
		},
	}
	f := cmd.Flags()
	f.StringVarP(&description, "description", "d", "", "package description")
	f.BoolVar(&force, "force", false, "overwrite an existing file")
	f.BoolVar(&yes, "yes", false, "non-interactive: use flags and defaults")
	return cmd
}

func runPackageForm(p *tmpl.Package) error {
	form := huh.NewForm(
		huh.NewGroup(
			huh.NewInput().
				Title("Package name").
				Description("Attribute name for the package (e.g. mytool).").
				Value(&p.Name).
				Validate(wizard.ValidateIdent),
			huh.NewInput().
				Title("Description").
				Description("Short summary of what this package does (optional).").
				Value(&p.Description),
		),
	)
	return form.Run()
}

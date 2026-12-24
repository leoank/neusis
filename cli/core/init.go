package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/charmbracelet/huh"
	"github.com/leoank/neusis/cli/internal/gen"
	"github.com/leoank/neusis/cli/internal/nix"
	"github.com/leoank/neusis/cli/internal/scaffold"
	"github.com/leoank/neusis/cli/internal/source"
	"github.com/leoank/neusis/cli/internal/tmpl"
	"github.com/leoank/neusis/cli/internal/wizard"
	"github.com/spf13/cobra"
)

func newInitCmd() *cobra.Command {
	var (
		name        string
		style       string
		lab         string
		withDarwin  bool
		neusisRef   string
		nixpkgsRef  string
		hmRef       string
		darwinRef   string
		secretsFlag bool
		masterID    string
		masterPub   string
		yes         bool
		force       bool
	)

	cmd := &cobra.Command{
		Use:   "init [dir]",
		Short: "Create a new neusis fleet repository",
		Long: `Scaffold a fleet's repository: a flake that imports neusis, with a first lab
under modules/ to add machines and users to.

Run with no flags to be guided interactively, or pass flags (with
--yes) to script it.`,
		Args: cobra.MaximumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			// Best-effort refresh so a new repo uses the latest templates.
			source.MaybeRefresh(allSpecs())

			target := "."
			if len(args) == 1 {
				target = args[0]
			}
			absTarget, err := filepath.Abs(target)
			if err != nil {
				return err
			}
			if name == "" {
				name = filepath.Base(absTarget)
			}
			if style == "" {
				style = wizard.DefaultStyle
			}
			if lab == "" {
				lab = wizard.DefaultLab
			}

			repo := tmpl.Repo{
				Name:          name,
				Style:         style,
				NeusisRef:     neusisRef,
				NixpkgsRef:    nixpkgsRef,
				HMRef:         hmRef,
				DarwinRef:     darwinRef,
				IncludeDarwin: withDarwin,
			}
			id := tmpl.MasterIdentity{IdentityPath: masterID, Pubkey: masterPub}

			var addMachine, addUser bool
			interactive := !yes && isTTY()
			if interactive {
				if err := runInitForm(&repo, &lab, &secretsFlag, &addMachine, &addUser); err != nil {
					return err
				}
				if secretsFlag {
					if err := runMasterIdentityForm(&id); err != nil {
						return err
					}
				}
			}
			if repo.Style != "dendritic" && repo.Style != "plain" {
				return fmt.Errorf("--style is dendritic or plain")
			}
			if err := wizard.ValidateIdent(lab); err != nil {
				return fmt.Errorf("lab name: %w", err)
			}
			if secretsFlag && (id.IdentityPath == "" || id.Pubkey == "") {
				return fmt.Errorf("secrets enabled but master identity is incomplete (need --master-identity and --master-pubkey)")
			}

			if err := os.MkdirAll(absTarget, 0o755); err != nil {
				return err
			}
			w := scaffold.New(absTarget)
			w.Force = force

			if err := gen.Repo(w, repo); err != nil {
				return err
			}
			if err := gen.Lab(w, tmpl.Lab{Name: lab, StateVersion: wizard.StateVersion()}); err != nil {
				return err
			}
			if secretsFlag {
				if err := gen.Secrets(w, id); err != nil {
					return err
				}
			}

			if addMachine {
				m := tmpl.Machine{Lab: lab, StateVersion: wizard.StateVersion()}
				if err := runMachineForm(&m); err != nil {
					return err
				}
				normalizeMachine(&m)
				if err := gen.Machine(w, m); err != nil {
					return err
				}
			}
			if addUser {
				u := tmpl.User{Lab: lab, Shell: "bash", Role: "admin"}
				key, err := runUserForm(&u, "")
				if err != nil {
					return err
				}
				normalizeUser(&u)
				if key != "" {
					if err := copyUserKey(w, &u, key); err != nil {
						return err
					}
				}
				if err := gen.User(w, u); err != nil {
					return err
				}
			}

			out := cmd.OutOrStdout()
			fmt.Fprintf(out, "Scaffolded %s (%s style) in %s:\n", name, repo.Style, absTarget)
			reportWritten(out, w)

			ctx := cmd.Context()
			_ = nix.GitInit(ctx, absTarget)
			if nix.IsRepo(absTarget) {
				_ = nix.GitAdd(ctx, absTarget, w.Written()...)
			}

			printInitNextSteps(cmd, absTarget, repo, interactive)
			return nil
		},
	}

	f := cmd.Flags()
	f.StringVar(&name, "name", "", "project/flake name (default: target dir name)")
	f.StringVar(&style, "style", "", "flake style: dendritic (default) or plain")
	f.StringVar(&lab, "lab", "", "name of the first lab (default: home)")
	f.BoolVar(&withDarwin, "darwin", false, "include the nix-darwin input (for macOS hosts)")
	f.StringVar(&neusisRef, "neusis-ref", wizard.DefaultNeusisRef, "flake ref for the neusis library")
	f.StringVar(&nixpkgsRef, "nixpkgs-ref", wizard.DefaultNixpkgsRef, "flake ref for nixpkgs")
	f.StringVar(&hmRef, "hm-ref", wizard.DefaultHMRef, "flake ref for home-manager")
	f.StringVar(&darwinRef, "darwin-ref", wizard.DefaultDarwinRef, "flake ref for nix-darwin")
	f.BoolVar(&secretsFlag, "secrets", false, "set up agenix-rekey secrets (needs --master-identity/--master-pubkey with --yes)")
	f.StringVar(&masterID, "master-identity", "", "path to your agenix-rekey master private key")
	f.StringVar(&masterPub, "master-pubkey", "", "public key matching --master-identity")
	f.BoolVar(&yes, "yes", false, "non-interactive: use flags and defaults, skip prompts")
	f.BoolVar(&force, "force", false, "overwrite existing files")
	return cmd
}

func runMasterIdentityForm(id *tmpl.MasterIdentity) error {
	form := huh.NewForm(
		huh.NewGroup(
			huh.NewInput().
				Title("Master identity private key path").
				Description("String path to your SSH private key. Read at `agenix rekey` time; never copied into the nix store.").
				Placeholder("/Users/you/.ssh/id_ed25519").
				Value(&id.IdentityPath).
				Validate(wizard.ValidateNonEmpty),
			huh.NewInput().
				Title("Master identity public key").
				Description("The matching public key (ssh-ed25519 …).").
				Value(&id.Pubkey).
				Validate(wizard.ValidateNonEmpty),
		),
	)
	return form.Run()
}

func runInitForm(repo *tmpl.Repo, lab *string, secrets, addMachine, addUser *bool) error {
	form := huh.NewForm(
		huh.NewGroup(
			huh.NewInput().
				Title("Project name").
				Description("Used as the flake description.").
				Value(&repo.Name).
				Validate(wizard.ValidateNonEmpty),
			huh.NewSelect[string]().
				Title("Flake style").
				Description("dendritic mirrors neusis (flake.nix generated by write-flake).\nplain is a static hand-written flake.nix, buildable without nix.").
				Options(
					huh.NewOption("dendritic (recommended)", "dendritic"),
					huh.NewOption("plain", "plain"),
				).
				Value(&repo.Style),
			huh.NewInput().
				Title("First lab").
				Description("A lab owns machines and what they share: who may use them, their secrets, how they update (e.g. home, work).").
				Value(lab).
				Validate(wizard.ValidateIdent),
			huh.NewConfirm().
				Title("Include the nix-darwin input?").
				Description("Enable if any host runs macOS.").
				Value(&repo.IncludeDarwin),
			huh.NewConfirm().
				Title("Set up agenix-rekey secrets?").
				Description("Secrets kept in the repository, encrypted to your key and to each machine's.").
				Value(secrets),
		),
		huh.NewGroup(
			huh.NewConfirm().
				Title("Add a machine now?").
				Value(addMachine),
			huh.NewConfirm().
				Title("Add a user now?").
				Value(addUser),
		),
	)
	return form.Run()
}

func printInitNextSteps(cmd *cobra.Command, dir string, repo tmpl.Repo, interactive bool) {
	out := cmd.OutOrStdout()
	fmt.Fprintln(out, "\nNext steps:")
	if rel, err := filepath.Rel(mustCwd(), dir); err == nil && rel != "." {
		if strings.HasPrefix(rel, "..") {
			rel = dir
		}
		fmt.Fprintf(out, "  cd %s\n", rel)
	}
	fmt.Fprintln(out, "  neusis repo add machine      # add a host")
	fmt.Fprintln(out, "  neusis repo add user         # add a person")
	fmt.Fprintln(out, "  neusis repo doctor           # what is still missing")

	if !nix.HasNix() {
		fmt.Fprintln(out, "\nInstall nix, then run `nix flake lock` to pin inputs.")
		return
	}
	if repo.Style == "dendritic" {
		fmt.Fprintln(out, "\nTo pin inputs and (re)generate flake.nix:")
		fmt.Fprintln(out, "  git add . && nix run .#write-flake && nix flake lock")
	} else {
		fmt.Fprintln(out, "\nTo pin inputs:")
		fmt.Fprintln(out, "  nix flake lock")
	}
}

func mustCwd() string {
	d, err := os.Getwd()
	if err != nil {
		return ""
	}
	return d
}

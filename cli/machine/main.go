// Command neusis-machine provisions NixOS machines; the neusis core runs it as `neusis machine`.
package main

import (
	"github.com/leoank/neusis/cli/internal/run"
	"github.com/spf13/cobra"
)

// version is overridden at build time via -ldflags.
var version = "dev"

func newRootCmd() *cobra.Command {
	root := &cobra.Command{
		Use:         "neusis-machine",
		Annotations: map[string]string{cobra.CommandDisplayNameAnnotation: "neusis machine"},
		Short:       "Install, bootstrap and deploy a fleet's NixOS machines",
		Long: `Install, bootstrap and deploy a fleet's NixOS machines.

  install    put NixOS on a machine reached over SSH, with nixos-anywhere
  decrypt    only assemble the files install would send, to look at them
  bootstrap  turn a fresh cloud instance into its host: push its pre-generated SSH host
             key, verify it, and switch to its configuration
  deploy     switch a host that is already bootstrapped
  diff       what two versions of the fleet build differently: nothing, after a refactor

Run from the fleet's repository. bootstrap and deploy need nix, ssh and nixos-rebuild on PATH;
install and bootstrap also need age and a key that decrypts the files.`,
	}
	root.AddCommand(newInstallCmd(), newDecryptCmd(), newBootstrapCmd(), newDeployCmd(), newDiffCmd())
	return root
}

func main() { run.Main(newRootCmd(), version) }

package main

import "github.com/spf13/cobra"

func newRepoCmd() *cobra.Command {
	cmd := &cobra.Command{
		Use:   "repo",
		Short: "Create, grow and check a fleet's repository",
		Long: `Create, grow and check a fleet's repository.

Run its commands with no arguments to be guided, or pass flags to script them. init and add
only read and write files; they never need Nix, but use nix and git when they are there.`,
	}
	cmd.AddCommand(newInitCmd(), newAddCmd(), newDoctorCmd(), newUpdateCmd())
	return cmd
}

package main

import (
	"fmt"
	"os/exec"

	"github.com/leoank/neusis/cli/internal/ext"
	"github.com/spf13/cobra"
)

// newDiffCmd runs fleet-diff (modules/testing/fleet-diff), which the package puts on PATH.
func newDiffCmd() *cobra.Command {
	return &cobra.Command{
		Use:                "diff A B",
		Short:              "Compare every system, home and package of two versions of the fleet",
		DisableFlagParsing: true,
		RunE: func(_ *cobra.Command, args []string) error {
			path, err := exec.LookPath("fleet-diff")
			if err != nil {
				return fmt.Errorf("fleet-diff is not on PATH; it comes with neusis's package of this command")
			}
			return ext.Exec(path, args)
		},
	}
}

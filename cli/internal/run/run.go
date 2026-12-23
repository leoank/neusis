// Package run starts a neusis program's root command with fang's help and errors.
package run

import (
	"context"
	"os"

	"github.com/charmbracelet/fang"
	"github.com/spf13/cobra"
)

// Main runs root and exits 1 when it fails.
func Main(root *cobra.Command, version string) {
	root.SilenceUsage, root.SilenceErrors = true, true
	if err := fang.Execute(context.Background(), root, fang.WithVersion(version)); err != nil {
		os.Exit(1)
	}
}

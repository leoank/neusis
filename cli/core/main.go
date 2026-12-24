// Command neusis scaffolds and checks a neusis fleet repository, and runs the extensions this
// machine has: `neusis <name>` is the executable neusis-<name> on PATH.
package main

import (
	"fmt"
	"io"
	"os"
	"strings"
	"text/tabwriter"

	"github.com/leoank/neusis/cli/internal/ext"
	"github.com/leoank/neusis/cli/internal/run"
	"github.com/spf13/cobra"
)

// version is overridden at build time via -ldflags.
var version = "dev"

func newRootCmd() *cobra.Command {
	root := &cobra.Command{
		Use:   "neusis",
		Short: "Run neusis's commands: a fleet's repository, and what this machine's capabilities add",
		Long: `Run neusis's commands.

The repo group works on a fleet's repository and needs no Nix. Every other command is an
extension, the executable neusis-<name> on PATH, installed by the capability it belongs to.
Run neusis alone to list the ones here.`,
		Args: cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			list(cmd.OutOrStdout(), cmd.Root(), ext.List(cmd.Context()))
			return nil
		},
	}
	root.AddCommand(newRepoCmd(), newVersionCmd())
	return root
}

func list(out io.Writer, root *cobra.Command, exts []ext.Extension) {
	w := tabwriter.NewWriter(out, 0, 0, 2, ' ', 0)
	fmt.Fprintln(w, "Built in:")
	for _, c := range root.Commands() {
		if c.IsAvailableCommand() && c.Name() != "help" && c.Name() != "completion" {
			fmt.Fprintf(w, "  neusis %s\t%s\n", c.Name(), c.Short)
		}
	}
	if len(exts) > 0 {
		fmt.Fprintln(w, "\nOn this machine:")
		for _, e := range exts {
			fmt.Fprintf(w, "  neusis %s\t%s\n", e.Name, e.Summary)
		}
	}
	w.Flush()
	fmt.Fprintln(out, "\nneusis <command> --help says more.")
}

// extension returns the extension that args ask for, and its arguments. A built-in name is never
// one, so an executable on PATH cannot stand in for `neusis repo`.
func extension(root *cobra.Command, args []string) (path string, rest []string, err error) {
	if len(args) > 1 && args[0] == "help" {
		args = []string{args[1], "--help"}
	}
	if len(args) == 0 || strings.HasPrefix(args[0], "-") || strings.HasPrefix(args[0], "__") {
		return "", nil, nil
	}
	switch args[0] {
	case "help", "completion", "man":
		return "", nil, nil
	}
	for _, c := range root.Commands() {
		if c.Name() == args[0] || c.HasAlias(args[0]) {
			return "", nil, nil
		}
	}
	path, ok := ext.Find(args[0])
	if !ok {
		return "", nil, fmt.Errorf("neusis: no command %q here (no neusis-%s on PATH); run neusis alone for the ones there are", args[0], args[0])
	}
	return path, args[1:], nil
}

func main() {
	root := newRootCmd()
	path, args, err := extension(root, os.Args[1:])
	if err == nil && path != "" {
		err = ext.Exec(path, args)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	run.Main(root, version)
}

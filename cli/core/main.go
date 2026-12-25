// Command neusis scaffolds and checks a neusis fleet repository, and runs the extensions this
// machine has: `neusis <name>` is the executable neusis-<name> on PATH.
package main

import (
	"context"
	"fmt"
	"io"
	"os"
	"slices"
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
extension, the executable neusis-<name> on PATH, installed by the capability it belongs to.`,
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

// listsCommands says whether args ask for help or a completion, which know the extensions too.
func listsCommands(args []string) bool {
	return len(args) > 0 && slices.Contains([]string{
		"-h", "--help", "help", cobra.ShellCompRequestCmd, cobra.ShellCompNoDescRequestCmd,
	}, args[0])
}

// addExtensions makes the extensions commands of root, for its help and its completions. A
// built-in name stays the built-in.
func addExtensions(root *cobra.Command, exts []ext.Extension) {
	root.AddGroup(&cobra.Group{ID: "machine", Title: "On this machine"})
	for _, e := range exts {
		if path, _, _ := extension(root, []string{e.Name}); path == "" {
			continue
		}
		root.AddCommand(&cobra.Command{
			Use:                e.Name,
			Short:              e.Summary,
			GroupID:            "machine",
			DisableFlagParsing: true,
			RunE:               func(_ *cobra.Command, args []string) error { return ext.Exec(e.Path, args) },
			ValidArgsFunction: func(cmd *cobra.Command, args []string, word string) ([]string, cobra.ShellCompDirective) {
				return ext.Complete(cmd.Context(), e, args, word)
			},
		})
	}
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
	if listsCommands(os.Args[1:]) {
		addExtensions(root, ext.List(context.Background()))
	}
	run.Main(root, version)
}

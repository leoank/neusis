// Copied into each Go program of the CLI (default.nix), where it prints the program's command tree
// as JSON instead of running it. render/cli.py turns that into the reference pages.
package main

import (
	"encoding/json"
	"os"

	"github.com/spf13/cobra"
	"github.com/spf13/pflag"
)

type docFlag struct {
	Name      string `json:"name"`
	Shorthand string `json:"shorthand"`
	Type      string `json:"type"`
	Default   string `json:"default"`
	Usage     string `json:"usage"`
}

type docCommand struct {
	Path      string    `json:"path"`
	Use       string    `json:"use"`
	Short     string    `json:"short"`
	Long      string    `json:"long"`
	Example   string    `json:"example"`
	Aliases   []string  `json:"aliases"`
	Runnable  bool      `json:"runnable"`
	Flags     []docFlag    `json:"flags"`
	Inherited []docFlag    `json:"inherited"`
	Commands  []docCommand `json:"commands"`
}

func docFlags(fs *pflag.FlagSet) []docFlag {
	out := []docFlag{}
	fs.VisitAll(func(f *pflag.Flag) {
		if f.Hidden {
			return
		}
		out = append(out, docFlag{f.Name, f.Shorthand, f.Value.Type(), f.DefValue, f.Usage})
	})
	return out
}

func walk(c *cobra.Command) docCommand {
	out := docCommand{
		Path:      c.CommandPath(),
		Use:       c.UseLine(),
		Short:     c.Short,
		Long:      c.Long,
		Example:   c.Example,
		Aliases:   c.Aliases,
		Runnable:  c.Runnable(),
		Flags:     docFlags(c.NonInheritedFlags()),
		Inherited: docFlags(c.InheritedFlags()),
		Commands:  []docCommand{},
	}
	for _, sub := range c.Commands() {
		if sub.IsAvailableCommand() {
			out.Commands = append(out.Commands, walk(sub))
		}
	}
	return out
}

func init() {
	if os.Getenv("NEUSIS_DOCGEN") == "" {
		return
	}
	root := newRootCmd()
	root.InitDefaultHelpFlag()
	enc := json.NewEncoder(os.Stdout)
	enc.SetIndent("", "  ")
	if err := enc.Encode(walk(root)); err != nil {
		os.Exit(1)
	}
	os.Exit(0)
}

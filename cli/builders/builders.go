// Command neusis-builders edits a machine's remote builders; the neusis core runs it as
// `neusis builders`.
package main

import (
	"context"
	"fmt"
	"io"
	"os"
	"strings"
	"text/tabwriter"

	"github.com/leoank/neusis/cli/internal/builders"
	"github.com/leoank/neusis/cli/internal/run"
	"github.com/spf13/cobra"
)

// version is overridden at build time via -ldflags.
var version = "dev"

// keyscan is replaced in tests.
var keyscan = builders.Keyscan

func newRootCmd() *cobra.Command {
	var file, defaultFile string
	cmd := &cobra.Command{
		Use:         "neusis-builders",
		Annotations: map[string]string{cobra.CommandDisplayNameAnnotation: "neusis builders"},
		Short:       "List, add and remove this machine's remote builders at runtime",
		Long: `List, add and remove the remote builders of this machine, without a switch.

With neusis.builds.client.runtimeFile set (/etc/nix/builders, say), Nix reads its builders from that file on every build, so a change
here applies to the next build. The first switch seeds the file from the
lab's builders, kept as /etc/nix/builders.default; reset goes back to it. Writing the
root-owned file asks for sudo.`,
	}
	cmd.PersistentFlags().StringVar(&file, "file", "/etc/nix/builders", "the builders file Nix reads")
	cmd.PersistentFlags().StringVar(&defaultFile, "default-file", "/etc/nix/builders.default", "the seed reset copies")
	cmd.AddCommand(
		newBuildersListCmd(&file),
		newBuildersAddCmd(&file),
		newBuildersRmCmd(&file),
		newBuildersResetCmd(&file, &defaultFile),
	)
	return cmd
}

func printBuilders(out io.Writer, f *builders.File) {
	ms := f.Machines()
	if len(ms) == 0 {
		fmt.Fprintln(out, "no builders: every build runs here")
		return
	}
	w := tabwriter.NewWriter(out, 0, 0, 2, ' ', 0)
	fmt.Fprintln(w, "HOST\tUSER\tSYSTEMS\tJOBS\tSPEED\tFEATURES\tHOST KEY")
	for _, m := range ms {
		key := "known_hosts"
		if m.HostKey != "" {
			key = strings.Fields(m.HostKey)[0] + " (in file)"
		}
		features := strings.Join(m.SupportedFeatures, ",")
		if len(m.MandatoryFeatures) > 0 {
			features += " (requires " + strings.Join(m.MandatoryFeatures, ",") + ")"
		}
		fmt.Fprintf(w, "%s\t%s\t%s\t%d\t%d\t%s\t%s\n", m.Host(), m.User(),
			strings.Join(m.Systems, ","), m.MaxJobs, m.SpeedFactor, features, key)
	}
	w.Flush()
}

func newBuildersListCmd(file *string) *cobra.Command {
	return &cobra.Command{
		Use:   "list",
		Short: "Show the builders Nix uses now",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			if _, err := os.Stat(*file); err != nil {
				return fmt.Errorf("%s: %w (is neusis.builds.client.runtimeFile set on this machine?)", *file, err)
			}
			f, err := builders.Load(*file)
			if err != nil {
				return err
			}
			printBuilders(cmd.OutOrStdout(), f)
			return nil
		},
	}
}

func save(ctx context.Context, out io.Writer, path string, f *builders.File) error {
	if err := builders.Save(ctx, path, f.String()); err != nil {
		return err
	}
	printBuilders(out, f)
	return nil
}

func newBuildersAddCmd(file *string) *cobra.Command {
	var (
		m           builders.Machine
		user        string
		protocol    string
		hostKey     string
		noHostKey   bool
		features    []string
		mandatory   []string
		systems     []string
		maxJobs     int
		speedFactor int
	)
	cmd := &cobra.Command{
		Use:   "add [user@]host",
		Short: "Add a builder, or replace the one on that host",
		Long: `Add a builder, or replace the builders already on that host.

Its host key is written into the file, so root needs no known_hosts entry for it:
--host-key gives it, otherwise ssh-keyscan asks the host (trusting the first answer).
The SSH key defaults to the one the other builders use.`,
		Example: `  neusis builders add spirit --user ank -s x86_64-linux --max-jobs 12 --speed 10 --features big-parallel,kvm,nixos-test
  neusis builders add nixremote@ghost001 -s aarch64-linux`,
		Args: cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			host := args[0]
			if i := strings.LastIndex(host, "@"); i >= 0 {
				user, host = host[:i], host[i+1:]
			}
			if len(systems) == 0 {
				return fmt.Errorf("--system is required (e.g. -s x86_64-linux)")
			}
			f, err := builders.Load(*file)
			if err != nil {
				return err
			}
			m = builders.Machine{
				URI:               fmt.Sprintf("%s://%s@%s", protocol, user, host),
				Systems:           systems,
				SSHKey:            m.SSHKey,
				MaxJobs:           maxJobs,
				SpeedFactor:       speedFactor,
				SupportedFeatures: features,
				MandatoryFeatures: mandatory,
			}
			if m.SSHKey == "" {
				m.SSHKey = builders.DefaultSSHKey
				for _, o := range f.Machines() {
					if o.SSHKey != "" {
						m.SSHKey = o.SSHKey
						break
					}
				}
			}
			switch {
			case noHostKey:
			case hostKey != "":
				m.HostKey = strings.TrimSpace(hostKey)
			default:
				if m.HostKey, err = keyscan(cmd.Context(), host); err != nil {
					return fmt.Errorf("%w; pass --host-key, or --no-host-key to rely on root's known_hosts", err)
				}
				fmt.Fprintf(cmd.ErrOrStderr(), "%s's host key from ssh-keyscan: %s\n", host, m.HostKey)
			}
			if f.Upsert(m) {
				fmt.Fprintf(cmd.ErrOrStderr(), "replaced the builder on %s\n", host)
			}
			return save(cmd.Context(), cmd.OutOrStdout(), *file, f)
		},
	}
	fl := cmd.Flags()
	fl.StringVar(&user, "user", "nixremote", "SSH user on the builder (or give user@host)")
	fl.StringSliceVarP(&systems, "system", "s", nil, "systems it builds for (repeat or comma-separate)")
	fl.IntVar(&maxJobs, "max-jobs", 2, "builds it runs at once")
	fl.IntVar(&speedFactor, "speed", 1, "relative speed; Nix prefers faster builders")
	fl.StringSliceVar(&features, "features", nil, "supported features (big-parallel, kvm, nixos-test, benchmark)")
	fl.StringSliceVar(&mandatory, "mandatory-features", nil, "features a derivation must ask for to use it")
	fl.StringVar(&m.SSHKey, "ssh-key", "", "private key root uses to log in (default: the other builders' key)")
	fl.StringVar(&hostKey, "host-key", "", `the builder's host key, "ssh-ed25519 AAAA…"`)
	fl.BoolVar(&noHostKey, "no-host-key", false, "write no host key; root's known_hosts must have it")
	fl.StringVar(&protocol, "protocol", "ssh-ng", "store protocol (ssh-ng or ssh)")
	return cmd
}

func newBuildersRmCmd(file *string) *cobra.Command {
	return &cobra.Command{
		Use:     "rm host...",
		Aliases: []string{"remove"},
		Short:   "Remove the builders on these hosts",
		Args:    cobra.MinimumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			f, err := builders.Load(*file)
			if err != nil {
				return err
			}
			for _, host := range args {
				if f.Remove(host) == 0 {
					return fmt.Errorf("no builder on %s", host)
				}
			}
			return save(cmd.Context(), cmd.OutOrStdout(), *file, f)
		},
	}
}

func newBuildersResetCmd(file, defaultFile *string) *cobra.Command {
	return &cobra.Command{
		Use:   "reset",
		Short: "Go back to the builders the configuration names",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			b, err := os.ReadFile(*defaultFile)
			if err != nil {
				return err
			}
			f, err := builders.Parse(string(b))
			if err != nil {
				return fmt.Errorf("%s: %w", *defaultFile, err)
			}
			return save(cmd.Context(), cmd.OutOrStdout(), *file, f)
		},
	}
}

func main() { run.Main(newRootCmd(), version) }

package main

import (
	"fmt"

	"github.com/leoank/neusis/cli/internal/doctor"
	"github.com/spf13/cobra"
)

func newDoctorCmd() *cobra.Command {
	var (
		targetDir string
		strict    bool
		jsonOut   bool
		noColor   bool
	)

	cmd := &cobra.Command{
		Use:   "doctor [dir]",
		Short: "Say what is wrong with a fleet repository",
		Long: `Say what is wrong with a fleet repository.

The labs, machines and users are checked by evaluating them (the flake's neusis.doctor):
an error also stops the configurations from being built. Beside that: the tools on this
machine, .nix files git does not know, and the age of the lock. Without Nix only those.`,
		Args: cobra.MaximumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			start := "."
			if len(args) > 0 {
				start = args[0]
			} else if targetDir != "" {
				start = targetDir
			}

			// If no explicit dir was passed, look for enclosing repo root
			var root string
			if len(args) == 0 && targetDir == "" {
				if found, err := findRepoRoot(start); err == nil {
					root = found
				} else {
					root = start
				}
			} else {
				root = start
			}

			report, err := doctor.Diagnose(cmd.Context(), root)
			if err != nil {
				return fmt.Errorf("failed to diagnose repository: %w", err)
			}

			out := cmd.OutOrStdout()
			if jsonOut {
				if err := report.RenderJSON(out); err != nil {
					return err
				}
			} else {
				report.RenderText(out, noColor)
			}

			if !report.OK() {
				return fmt.Errorf("doctor check failed: %d failure(s) found", report.FailCount)
			}
			if strict && !report.StrictOK() {
				return fmt.Errorf("doctor check failed (strict mode): %d warning(s) found", report.WarnCount)
			}

			return nil
		},
	}

	cmd.Flags().StringVarP(&targetDir, "dir", "C", "", "Target repository directory (defaults to current directory or enclosing fleet repo)")
	cmd.Flags().BoolVar(&strict, "strict", false, "Fail if any warnings are detected")
	cmd.Flags().BoolVar(&jsonOut, "json", false, "Output report as JSON")
	cmd.Flags().BoolVar(&noColor, "no-color", false, "Disable colored output")

	return cmd
}

package ext

import (
	"context"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/spf13/cobra"
)

// A Mac looks at a new script before it runs it, which takes seconds while other builds run.
func init() { HelpTimeout = time.Minute }

const tsHelp = `Switch this machine's tailnet, and administer tailnets.

  neusis ts switch <lab|home>
      make it the machine's active tailnet
  neusis ts devices <tailnet> list|prune
      a tailnet's devices
  neusis ts status      where it is
  neusis ts promote --groups FILE [--candidate SHA --gated true|false] [--push]
      move the branches

  gh api something | ssh HOST neusis ts imaginary
`

// extension writes a program that prints help for --help, runs body for any other call, and
// leaves a mark when it does.
func extension(t *testing.T, help, body string) Extension {
	t.Helper()
	p := filepath.Join(t.TempDir(), "neusis-ts")
	text := "#!/bin/sh\nif [ \"$1\" = --help ]; then cat <<'EOF'\n" + help + "EOF\nexit; fi\n: > \"$0.ran\"\n" + body
	if err := os.WriteFile(p, []byte(text), 0o755); err != nil {
		t.Fatal(err)
	}
	return Extension{Name: "ts", Path: p}
}

func TestCompleteFromUsage(t *testing.T) {
	e := extension(t, tsHelp, "")
	for _, c := range []struct {
		args []string
		word string
		want []string
	}{
		{nil, "", []string{
			"switch\tmake it the machine's active tailnet", "devices\ta tailnet's devices",
			"status\twhere it is", "promote\tmove the branches",
		}},
		{nil, "de", []string{"devices\ta tailnet's devices"}},
		{[]string{"switch"}, "", []string{"lab", "home"}},
		{[]string{"switch"}, "h", []string{"home"}},
		{[]string{"switch", "lab"}, "", nil},
		{[]string{"devices"}, "", nil},
		{[]string{"devices", "any"}, "", []string{"list", "prune"}},
		{[]string{"nothing"}, "", nil},
		{[]string{"promote"}, "--", []string{"--groups", "--candidate", "--gated", "--push"}},
		{[]string{"promote", "--groups"}, "", nil},
		{[]string{"promote", "--groups", "f", "--gated"}, "", []string{"true", "false"}},
	} {
		got, directive := Complete(context.Background(), e, c.args, c.word)
		if !slices.Equal(got, c.want) {
			t.Errorf("%q %q: got %q, want %q", c.args, c.word, got, c.want)
		}
		// a place that names a thing may be a file
		if want := cobra.ShellCompDirectiveNoFileComp; c.want != nil && directive != want {
			t.Errorf("%q %q: directive %d", c.args, c.word, directive)
		}
	}
	if _, err := os.Stat(e.Path + ".ran"); err == nil {
		t.Error("a script was run with more than --help")
	}
}

func TestCompleteAsksCobra(t *testing.T) {
	e := extension(t, "Builders.\n  completion [command]  Generate the autocompletion script for the specified shell\n",
		`[ "$1 $2 $3" = "__complete rm h" ] && printf 'host-a\tone\nhost-b\n:4\n'`)
	got, directive := Complete(context.Background(), e, []string{"rm"}, "h")
	if !slices.Equal(got, []string{"host-a\tone", "host-b"}) || directive != cobra.ShellCompDirectiveNoFileComp {
		t.Errorf("got %q %d", got, directive)
	}
}

func TestCompleteOfOneThatDoesNotAnswer(t *testing.T) {
	p := filepath.Join(t.TempDir(), "neusis-ts")
	if err := os.WriteFile(p, []byte("#!/bin/sh\nexit 2\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	if got, directive := Complete(context.Background(), Extension{Name: "ts", Path: p}, nil, ""); got != nil || directive != cobra.ShellCompDirectiveError {
		t.Errorf("got %q %d", got, directive)
	}
}

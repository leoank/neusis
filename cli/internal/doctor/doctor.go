// Package doctor reports what is wrong with a fleet's repository. What can be seen by evaluating
// the fleet is `flake.neusis.doctor`, computed by the library; this adds what Nix cannot know: the
// tools on this machine, the state of git and the age of the lock.
package doctor

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
)

// lockAge is how old the nixpkgs a fleet runs may get before doctor says so.
const lockAge = 60 * 24 * time.Hour

// finding is one entry of `flake.neusis.doctor`.
type finding struct {
	Severity string `json:"severity"`
	Where    string `json:"where"`
	Message  string `json:"message"`
}

// errNoNix is what Evaluate returns on a machine without Nix.
var errNoNix = errors.New("nix is not installed")

// Evaluate returns the JSON of `neusis.doctor` of the flake in root. Replaced in tests.
var Evaluate = func(ctx context.Context, root string) ([]byte, error) {
	if _, err := exec.LookPath("nix"); err != nil {
		return nil, errNoNix
	}
	cmd := exec.CommandContext(ctx, "nix", "--extra-experimental-features", "nix-command flakes",
		"eval", "--json", ".#neusis.doctor")
	cmd.Dir = root
	var out, errOut bytes.Buffer
	cmd.Stdout, cmd.Stderr = &out, &errOut
	if err := cmd.Run(); err != nil {
		return nil, errors.New(strings.TrimSpace(errOut.String()))
	}
	return out.Bytes(), nil
}

// Diagnose checks the fleet repository in root.
func Diagnose(ctx context.Context, root string) (*Report, error) {
	root, err := filepath.Abs(root)
	if err != nil {
		return nil, err
	}
	report := &Report{RepoRoot: root}
	checkTools(report)
	if checkRepository(ctx, root, report) {
		checkFleet(ctx, root, report)
	}
	return report, nil
}

func checkTools(r *Report) {
	const cat = "Tools"
	for _, tool := range []struct{ name, why string }{
		{"git", "a flake in a git repository is read through it"},
		{"nix", "scaffolding needs none, but nothing is evaluated or built without it"},
	} {
		if _, err := exec.LookPath(tool.name); err == nil {
			r.AddItem(cat, Item{Status: StatusPass, Title: tool.name + " is installed"})
		} else {
			r.AddItem(cat, Item{Status: StatusWarn, Title: tool.name + " is not on PATH", Message: tool.why})
		}
	}
}

// checkRepository reports on the files, and whether there is a flake to evaluate.
func checkRepository(ctx context.Context, root string, r *Report) bool {
	const cat = "Repository"
	if _, err := os.Stat(filepath.Join(root, "flake.nix")); err != nil {
		r.AddItem(cat, Item{
			Status: StatusFail,
			Title:  "Missing flake.nix",
			Remedy: "neusis repo init",
		})
		return false
	}
	r.AddItem(cat, Item{Status: StatusPass, Title: "flake.nix is there"})

	switch age, err := nixpkgsAge(root); {
	case errors.Is(err, os.ErrNotExist):
		r.AddItem(cat, Item{
			Status:  StatusWarn,
			Title:   "Missing flake.lock",
			Message: "Every evaluation may pick other versions of the inputs.",
			Remedy:  "nix flake lock",
		})
	case err != nil:
		r.AddItem(cat, Item{Status: StatusWarn, Title: "flake.lock could not be read", Message: err.Error()})
	case age > lockAge:
		r.AddItem(cat, Item{
			Status:  StatusWarn,
			Title:   fmt.Sprintf("nixpkgs is %d days old", int(age.Hours()/24)),
			Message: "Security fixes reach the machines by updating it.",
			Remedy:  "nix flake update",
		})
	case age > 0:
		r.AddItem(cat, Item{Status: StatusPass, Title: fmt.Sprintf("nixpkgs is %d days old", int(age.Hours()/24))})
	default:
		r.AddItem(cat, Item{Status: StatusPass, Title: "flake.lock is there"})
	}

	if untracked, ok := untrackedNix(ctx, root); ok && len(untracked) > 0 {
		r.AddItem(cat, Item{
			Status:  StatusWarn,
			Title:   fmt.Sprintf("%d .nix file(s) git does not know, which Nix leaves out", len(untracked)),
			Message: strings.Join(untracked, "\n"),
			Remedy:  "git add " + strings.Join(untracked, " "),
		})
	} else if ok {
		r.AddItem(cat, Item{Status: StatusPass, Title: "git knows every .nix file"})
	}
	return true
}

// nixpkgsAge is how long ago the locked nixpkgs was made; 0 when the flake has no such input.
func nixpkgsAge(root string) (time.Duration, error) {
	b, err := os.ReadFile(filepath.Join(root, "flake.lock"))
	if err != nil {
		return 0, err
	}
	var lock struct {
		Root  string `json:"root"`
		Nodes map[string]struct {
			Inputs map[string]json.RawMessage `json:"inputs"`
			Locked struct {
				LastModified int64 `json:"lastModified"`
			} `json:"locked"`
		} `json:"nodes"`
	}
	if err := json.Unmarshal(b, &lock); err != nil {
		return 0, err
	}
	// an input that follows another is a path, not a name
	var node string
	if json.Unmarshal(lock.Nodes[lock.Root].Inputs["nixpkgs"], &node) != nil {
		return 0, nil
	}
	made := lock.Nodes[node].Locked.LastModified
	if made == 0 {
		return 0, nil
	}
	return time.Since(time.Unix(made, 0)), nil
}

// untrackedNix lists the .nix files git neither tracks nor ignores; false outside a repository.
func untrackedNix(ctx context.Context, root string) ([]string, bool) {
	cmd := exec.CommandContext(ctx, "git", "ls-files", "--others", "--exclude-standard", "-z", "--", "*.nix")
	cmd.Dir = root
	out, err := cmd.Output()
	if err != nil {
		return nil, false
	}
	return strings.FieldsFunc(string(out), func(c rune) bool { return c == 0 }), true
}

func checkFleet(ctx context.Context, root string, r *Report) {
	const cat = "Fleet"
	out, err := Evaluate(ctx, root)
	if errors.Is(err, errNoNix) {
		r.AddItem(cat, Item{
			Status:  StatusInfo,
			Title:   "Not checked: Nix is not installed",
			Message: "Labs, machines and users are checked by evaluating them.",
		})
		return
	}
	var findings []finding
	if err == nil {
		err = json.Unmarshal(out, &findings)
	}
	if err != nil {
		r.AddItem(cat, Item{Status: StatusFail, Title: "The flake does not evaluate", Message: err.Error()})
		return
	}
	for _, f := range findings {
		status := StatusWarn
		if f.Severity == "error" {
			status = StatusFail
		}
		r.AddItem(cat, Item{Status: status, Title: "flake.neusis." + f.Where, Message: f.Message})
	}
	if len(findings) == 0 {
		r.AddItem(cat, Item{Status: StatusPass, Title: "Labs, machines and users are sound"})
	}
}

// RenderText writes the report for a person.
func (r *Report) RenderText(w io.Writer, noColor bool) {
	out := bufio.NewWriter(w)
	defer out.Flush()

	useColor := !noColor && os.Getenv("NO_COLOR") == ""
	var (
		cGreen  = ""
		cYellow = ""
		cRed    = ""
		cCyan   = ""
		cBold   = ""
		cReset  = ""
	)
	if useColor {
		cGreen = "\033[32m"
		cYellow = "\033[33m"
		cRed = "\033[31m"
		cCyan = "\033[36m"
		cBold = "\033[1m"
		cReset = "\033[0m"
	}

	fmt.Fprintln(out, cBold+"Neusis Fleet Doctor"+cReset)
	fmt.Fprintln(out, "===================")
	fmt.Fprintf(out, "Repository: %s\n\n", r.RepoRoot)

	for _, cat := range r.Categories {
		fmt.Fprintf(out, "%s%s%s\n", cBold, cat.Name, cReset)
		fmt.Fprintf(out, "%s\n", strings.Repeat("-", len(cat.Name)))

		for _, item := range cat.Items {
			symbol := "[✓]"
			switch item.Status {
			case StatusPass:
				symbol = cGreen + "[✓]" + cReset
			case StatusInfo:
				symbol = cCyan + "[i]" + cReset
			case StatusWarn:
				symbol = cYellow + "[!]" + cReset
			case StatusFail:
				symbol = cRed + "[✗]" + cReset
			}

			fmt.Fprintf(out, "  %s %s\n", symbol, item.Title)
			if item.Message != "" {
				lines := strings.Split(item.Message, "\n")
				for _, line := range lines {
					fmt.Fprintf(out, "      %s\n", line)
				}
			}
			if item.Remedy != "" {
				fmt.Fprintln(out, "      Suggested fix:")
				lines := strings.Split(item.Remedy, "\n")
				for _, line := range lines {
					fmt.Fprintf(out, "        %s\n", line)
				}
			}
		}
		fmt.Fprintln(out)
	}

	fmt.Fprintln(out, cBold+"Summary:"+cReset)
	fmt.Fprintf(out, "  %s%d passed%s, %s%d info%s, %s%d warning(s)%s, %s%d failure(s)%s\n",
		cGreen, r.PassCount, cReset,
		cCyan, r.InfoCount, cReset,
		cYellow, r.WarnCount, cReset,
		cRed, r.FailCount, cReset)

	if r.OK() {
		fmt.Fprintf(out, "\n%s%sResult: Nothing is wrong.%s\n", cBold, cGreen, cReset)
	} else {
		fmt.Fprintf(out, "\n%s%sResult: Issues detected. Please review failures and warnings above.%s\n", cBold, cRed, cReset)
	}
}

func (r *Report) RenderJSON(w io.Writer) error {
	enc := json.NewEncoder(w)
	enc.SetIndent("", "  ")
	return enc.Encode(r)
}

package ext

import (
	"bytes"
	"context"
	"regexp"
	"slices"
	"strconv"
	"strings"

	"github.com/spf13/cobra"
)

// What only the help of a cobra program says, which answers __complete. Nothing else is asked:
// a script may act on any call but --help.
const cobraHelp = "Generate the autocompletion script"

var (
	wordRe = regexp.MustCompile(`^[a-z0-9][a-z0-9._-]*$`)
	gapRe  = regexp.MustCompile(`\s{2,}`)
)

// Complete returns what can stand for word in `neusis <name> args… word`, each with its
// description after a tab. A cobra program is asked; of any other, the usage lines of its help
// say it: those that begin with `neusis <name> `, with the description after two spaces or on
// the next line.
func Complete(ctx context.Context, e Extension, args []string, word string) ([]string, cobra.ShellCompDirective) {
	text, err := help(ctx, e.Path)
	if err != nil {
		return nil, cobra.ShellCompDirectiveError
	}
	if strings.Contains(text, cobraHelp) {
		return ask(ctx, e.Path, args, word)
	}
	if found := fromUsage(e.Name, text, args, word); len(found) > 0 {
		return found, cobra.ShellCompDirectiveNoFileComp
	}
	return nil, cobra.ShellCompDirectiveDefault
}

// ask runs a cobra program's __complete: a candidate a line, then `:<directive>`.
func ask(ctx context.Context, path string, args []string, word string) ([]string, cobra.ShellCompDirective) {
	ctx, cancel := context.WithTimeout(ctx, helpTimeout)
	defer cancel()
	cmd := command(ctx, path, slices.Concat([]string{cobra.ShellCompRequestCmd}, args, []string{word})...)
	var out bytes.Buffer
	cmd.Stdout = &out
	if err := cmd.Run(); err != nil {
		return nil, cobra.ShellCompDirectiveError
	}
	lines := strings.Split(strings.TrimRight(out.String(), "\n"), "\n")
	last := len(lines) - 1
	directive, err := strconv.Atoi(strings.TrimPrefix(lines[last], ":"))
	if err != nil {
		return nil, cobra.ShellCompDirectiveError
	}
	return lines[:last], cobra.ShellCompDirective(directive)
}

func fromUsage(name, text string, args []string, word string) []string {
	var found []string
	lines := strings.Split(text, "\n")
	for i, line := range lines {
		line = strings.TrimPrefix(strings.TrimSpace(line), "usage: ")
		line, ok := strings.CutPrefix(line, "neusis "+name+" ")
		if !ok {
			continue
		}
		parts := gapRe.Split(line, 2)
		about := ""
		if len(parts) == 2 {
			about = parts[1]
		} else if i+1 < len(lines) && !strings.Contains(lines[i+1], "neusis "+name) {
			about = strings.TrimSpace(lines[i+1])
		}
		flag := strings.HasPrefix(word, "-")
		words := parse(parts[0]).next(args, flag)
		for _, w := range words {
			if !strings.HasPrefix(w, word) || slices.ContainsFunc(found, func(f string) bool { return f == w || strings.HasPrefix(f, w+"\t") }) {
				continue
			}
			if len(words) == 1 && !flag && about != "" {
				w += "\t" + about
			}
			found = append(found, w)
		}
	}
	return found
}

// usage is one line of help: what stands at each place, and the flags, each with what its value
// is ("" for none).
type usage struct {
	places []string
	flags  []string
	values map[string]string
}

func parse(line string) usage {
	u := usage{values: map[string]string{}}
	fields := strings.Fields(line)
	for i := 0; i < len(fields); i++ {
		flag := strings.TrimPrefix(fields[i], "[")
		if !strings.HasPrefix(flag, "-") {
			u.places = append(u.places, fields[i])
			continue
		}
		name := strings.TrimSuffix(flag, "]")
		u.flags = append(u.flags, name)
		if name == flag && i+1 < len(fields) && !strings.HasPrefix(strings.TrimPrefix(fields[i+1], "["), "-") {
			i++
			u.values[name] = fields[i]
		}
	}
	return u
}

// next returns the words that can follow args on this line, none when args are not of it.
func (u usage) next(args []string, flag bool) []string {
	place := 0
	for i := 0; i < len(args); i++ {
		if strings.HasPrefix(args[i], "-") {
			if value, ok := u.values[args[i]]; ok {
				if i++; i == len(args) {
					return choices(value)
				}
			}
			continue
		}
		if place == len(u.places) {
			return nil
		}
		if c := choices(u.places[place]); c != nil && !slices.Contains(c, args[i]) {
			return nil
		}
		place++
	}
	if flag {
		return u.flags
	}
	if place == len(u.places) {
		return nil
	}
	return choices(u.places[place])
}

// choices returns the words a place in a usage line names: `status`, `<list|prune>`. A name for
// something (`<tailnet>`, `FILE`) has none.
func choices(place string) []string {
	bare := strings.Trim(place, "<>[]…")
	if bare != strings.TrimSuffix(place, "…") && !strings.Contains(bare, "|") {
		return nil
	}
	words := strings.Split(bare, "|")
	for _, w := range words {
		if !wordRe.MatchString(w) {
			return nil
		}
	}
	return words
}

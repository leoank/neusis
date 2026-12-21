// Package builders reads and edits a Nix machines file (the `builders = @<file>` format) for
// `neusis builders`: one builder per line,
//
//	URI systems sshKey maxJobs speedFactor supportedFeatures mandatoryFeatures publicHostKey
//
// with `-` for an empty column, lists comma-separated and the host key base64-encoded.
// Comments, blank lines and lines it does not parse as one builder (`@file` includes, `;`
// lists) are kept as they are.
package builders

import (
	"encoding/base64"
	"fmt"
	"strconv"
	"strings"
)

// Machine is one builder line.
type Machine struct {
	URI               string // ssh-ng://user@host
	Systems           []string
	SSHKey            string
	MaxJobs           int
	SpeedFactor       int
	SupportedFeatures []string
	MandatoryFeatures []string
	HostKey           string // the host's public key ("ssh-ed25519 AAAA…"), "" to use known_hosts
}

// Host is the URI's host, without scheme, user or query.
func (m Machine) Host() string {
	h := m.URI
	if i := strings.Index(h, "://"); i >= 0 {
		h = h[i+3:]
	}
	if i := strings.LastIndex(h, "@"); i >= 0 {
		h = h[i+1:]
	}
	if i := strings.IndexAny(h, "?/"); i >= 0 {
		h = h[:i]
	}
	return h
}

// User is the URI's user, "" when it names none.
func (m Machine) User() string {
	u := m.URI
	if i := strings.Index(u, "://"); i >= 0 {
		u = u[i+3:]
	}
	if i := strings.LastIndex(u, "@"); i >= 0 {
		return u[:i]
	}
	return ""
}

func list(l []string) string {
	if len(l) == 0 {
		return "-"
	}
	return strings.Join(l, ",")
}

func unlist(s string) []string {
	if s == "-" || s == "" {
		return nil
	}
	return strings.Split(s, ",")
}

func orDash(s string) string {
	if s == "" {
		return "-"
	}
	return s
}

// Line renders m in the machines format.
func (m Machine) Line() string {
	hostKey := "-"
	if m.HostKey != "" {
		hostKey = base64.StdEncoding.EncodeToString([]byte(m.HostKey))
	}
	return strings.Join([]string{
		m.URI,
		list(m.Systems),
		orDash(m.SSHKey),
		strconv.Itoa(m.MaxJobs),
		strconv.Itoa(m.SpeedFactor),
		list(m.SupportedFeatures),
		list(m.MandatoryFeatures),
		hostKey,
	}, " ")
}

// ParseLine reads one builder line; missing trailing columns take Nix's defaults.
func ParseLine(line string) (Machine, error) {
	f := strings.Fields(line)
	if len(f) == 0 {
		return Machine{}, fmt.Errorf("empty line")
	}
	if len(f) > 8 {
		return Machine{}, fmt.Errorf("%d columns, at most 8: %q", len(f), line)
	}
	col := func(i int) string {
		if i < len(f) && f[i] != "-" {
			return f[i]
		}
		return ""
	}
	num := func(i int) (int, error) {
		if col(i) == "" {
			return 1, nil
		}
		n, err := strconv.Atoi(col(i))
		if err != nil || n < 1 {
			return 0, fmt.Errorf("column %d is not a positive number: %q", i+1, line)
		}
		return n, nil
	}
	m := Machine{URI: f[0], Systems: unlist(col(1)), SSHKey: col(2)}
	var err error
	if m.MaxJobs, err = num(3); err != nil {
		return Machine{}, err
	}
	if m.SpeedFactor, err = num(4); err != nil {
		return Machine{}, err
	}
	m.SupportedFeatures = unlist(col(5))
	m.MandatoryFeatures = unlist(col(6))
	if k := col(7); k != "" {
		raw, err := base64.StdEncoding.DecodeString(k)
		if err != nil {
			return Machine{}, fmt.Errorf("host key is not base64: %q", line)
		}
		m.HostKey = strings.TrimSpace(string(raw))
	}
	return m, nil
}

type entry struct {
	raw     string
	machine *Machine
}

// File is a machines file, line by line.
type File struct {
	entries []entry
}

// Parse reads a machines file.
func Parse(text string) (*File, error) {
	f := &File{}
	if strings.TrimSpace(text) == "" {
		return f, nil
	}
	for i, line := range strings.Split(strings.TrimRight(text, "\n"), "\n") {
		t := strings.TrimSpace(line)
		if t == "" || strings.HasPrefix(t, "#") || strings.HasPrefix(t, "@") || strings.Contains(t, ";") {
			f.entries = append(f.entries, entry{raw: line})
			continue
		}
		m, err := ParseLine(t)
		if err != nil {
			return nil, fmt.Errorf("line %d: %w", i+1, err)
		}
		f.entries = append(f.entries, entry{machine: &m})
	}
	return f, nil
}

// Machines lists the builders in file order.
func (f *File) Machines() []Machine {
	var out []Machine
	for _, e := range f.entries {
		if e.machine != nil {
			out = append(out, *e.machine)
		}
	}
	return out
}

// Upsert replaces the builders on m's host with m, in the first one's place, or appends it.
// It reports whether one was replaced.
func (f *File) Upsert(m Machine) bool {
	replaced := false
	var kept []entry
	for _, e := range f.entries {
		if e.machine != nil && e.machine.Host() == m.Host() {
			if !replaced {
				kept = append(kept, entry{machine: &m})
				replaced = true
			}
			continue
		}
		kept = append(kept, e)
	}
	if !replaced {
		kept = append(kept, entry{machine: &m})
	}
	f.entries = kept
	return replaced
}

// Remove drops every builder on host and returns how many it dropped.
func (f *File) Remove(host string) int {
	n := 0
	var kept []entry
	for _, e := range f.entries {
		if e.machine != nil && e.machine.Host() == host {
			n++
			continue
		}
		kept = append(kept, e)
	}
	f.entries = kept
	return n
}

// String renders the file, one line per entry, ending in a newline.
func (f *File) String() string {
	var b strings.Builder
	for _, e := range f.entries {
		if e.machine != nil {
			b.WriteString(e.machine.Line())
		} else {
			b.WriteString(e.raw)
		}
		b.WriteByte('\n')
	}
	return b.String()
}

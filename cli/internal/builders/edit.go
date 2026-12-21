package builders

import (
	"context"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

// DefaultSSHKey is build-client's default key path, used when no builder names one.
const DefaultSSHKey = "/etc/nix/remote-build-key"

// Load reads the machines file at path; a missing file is an empty one.
func Load(path string) (*File, error) {
	b, err := os.ReadFile(path)
	if errors.Is(err, fs.ErrNotExist) {
		return &File{}, nil
	}
	if err != nil {
		return nil, err
	}
	return Parse(string(b))
}

// Save writes text to path (mode 0644) by renaming a temporary file over it. When the
// directory is not writable (the root-owned /etc/nix) and we are not root, it installs the
// file with sudo instead.
func Save(ctx context.Context, path, text string) error {
	err := writeAtomic(path, text)
	if err == nil || !errors.Is(err, fs.ErrPermission) || os.Geteuid() == 0 {
		return err
	}
	tmp, err := os.CreateTemp("", "neusis-builders-*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if _, err := tmp.WriteString(text); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	cmd := exec.CommandContext(ctx, "sudo", "install", "-m", "0644", tmp.Name(), path)
	cmd.Stdin, cmd.Stdout, cmd.Stderr = os.Stdin, os.Stderr, os.Stderr
	if err := cmd.Run(); err != nil {
		return fmt.Errorf("sudo install %s: %w", path, err)
	}
	return nil
}

func writeAtomic(path, text string) error {
	tmp, err := os.CreateTemp(filepath.Dir(path), ".builders-*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if _, err := tmp.WriteString(text); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Chmod(0o644); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmp.Name(), path)
}

// Keyscan asks host for its ed25519 host key with ssh-keyscan and returns it as
// "ssh-ed25519 AAAA…". It trusts the first answer, like a first ssh connection would.
func Keyscan(ctx context.Context, host string) (string, error) {
	out, err := exec.CommandContext(ctx, "ssh-keyscan", "-T", "5", "-t", "ed25519", host).Output()
	if err != nil {
		return "", fmt.Errorf("ssh-keyscan %s: %w", host, err)
	}
	for _, line := range strings.Split(string(out), "\n") {
		f := strings.Fields(line)
		if len(f) >= 3 && !strings.HasPrefix(f[0], "#") {
			return f[1] + " " + f[2], nil
		}
	}
	return "", fmt.Errorf("ssh-keyscan %s: no ed25519 host key (is the host reachable?)", host)
}

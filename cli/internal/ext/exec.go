package ext

import (
	"context"
	"os"
	"os/exec"
	"syscall"
	"time"
)

// command is a call whose children cannot hold its output open past the timeout.
func command(ctx context.Context, path string, args ...string) *exec.Cmd {
	cmd := exec.CommandContext(ctx, path, args...)
	cmd.WaitDelay = 200 * time.Millisecond
	return cmd
}

// Exec replaces this process with the extension, so its exit status, signals and terminal are
// its own.
func Exec(path string, args []string) error {
	return syscall.Exec(path, append([]string{path}, args...), os.Environ())
}

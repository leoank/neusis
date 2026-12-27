package ingest

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"syscall"
)

// Volumes returns the mounted removable volumes that is says yes to.
func Volumes(is func(root string) bool) []string {
	patterns := []string{"/Volumes/*"}
	if runtime.GOOS == "linux" {
		user := os.Getenv("USER")
		patterns = []string{"/run/media/" + user + "/*", "/media/" + user + "/*"}
	}
	var found []string
	for _, p := range patterns {
		roots, _ := filepath.Glob(p)
		for _, root := range roots {
			// the Mac's own disk is a link to /
			if info, err := os.Lstat(root); err == nil && info.IsDir() && is(root) {
				found = append(found, root)
			}
		}
	}
	return found
}

// Eject unmounts a volume so that the card can be taken out.
func Eject(ctx context.Context, root string) error {
	cmd := exec.CommandContext(ctx, "umount", root)
	if runtime.GOOS == "darwin" {
		cmd = exec.CommandContext(ctx, "/usr/sbin/diskutil", "eject", root)
	}
	if out, err := cmd.CombinedOutput(); err != nil {
		return fmt.Errorf("eject %s: %w: %s", root, err, out)
	}
	return nil
}

// Space is how many bytes can be written where path is.
func Space(path string) (int64, error) {
	var s syscall.Statfs_t
	if err := syscall.Statfs(path, &s); err != nil {
		return 0, err
	}
	return int64(s.Bavail) * int64(s.Bsize), nil
}

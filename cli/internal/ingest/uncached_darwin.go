package ingest

import (
	"os"
	"syscall"
)

// uncached makes reads come from the disk, not from the memory the write left.
func uncached(f *os.File) {
	syscall.Syscall(syscall.SYS_FCNTL, f.Fd(), syscall.F_NOCACHE, 1)
}

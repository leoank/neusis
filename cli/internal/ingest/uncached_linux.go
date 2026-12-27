package ingest

import (
	"os"
	"syscall"
)

const fadvDontNeed = 4

// uncached makes reads come from the disk, not from the memory the write left.
func uncached(f *os.File) {
	syscall.Syscall6(syscall.SYS_FADVISE64, f.Fd(), 0, 0, fadvDontNeed, 0, 0)
}

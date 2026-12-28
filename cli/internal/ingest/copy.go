// Package ingest copies files from a card into a library: checked, never over another file, and
// remembered by content (ADR-0055).
package ingest

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
)

const bufferSize = 4 << 20

// Hash is the SHA-256 of a file.
func Hash(path string) (string, error) {
	f, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer f.Close()
	return hashOf(f)
}

func hashOf(r io.Reader) (string, error) {
	h := sha256.New()
	if _, err := io.CopyBuffer(h, onlyReader{r}, make([]byte, bufferSize)); err != nil {
		return "", err
	}
	return hex.EncodeToString(h.Sum(nil)), nil
}

// onlyReader hides an *os.File's WriterTo, which would ignore the buffer.
type onlyReader struct{ io.Reader }

// Copy copies src to dest and returns the content's hash. The copy is read back from the disk and
// compared before it gets its name; dest must not exist, and is never replaced. It keeps src's
// modification time. moved, when not nil, hears how many more of its bytes are done.
func Copy(src, dest string, moved func(int64)) (hash string, err error) {
	return copyAs(src, dest, moved, func(tmp string) error {
		// a link fails when the name is taken, where a rename would replace the file
		err := os.Link(tmp, dest)
		if err == nil || errors.Is(err, fs.ErrExist) {
			return err
		}
		// a card's file system has no links
		if _, err := os.Lstat(dest); !errors.Is(err, fs.ErrNotExist) {
			return fmt.Errorf("%s: %w", dest, fs.ErrExist)
		}
		return os.Rename(tmp, dest)
	})
}

// Replace is Copy over a file that may be there: it stays whole until the copy is checked.
func Replace(src, dest string, moved func(int64)) (hash string, err error) {
	return copyAs(src, dest, moved, func(tmp string) error { return os.Rename(tmp, dest) })
}

func copyAs(src, dest string, moved func(int64), place func(tmp string) error) (hash string, err error) {
	in, err := os.Open(src)
	if err != nil {
		return "", err
	}
	defer in.Close()
	info, err := in.Stat()
	if err != nil {
		return "", err
	}
	if err := os.MkdirAll(filepath.Dir(dest), 0o755); err != nil {
		return "", err
	}
	tmp, err := os.CreateTemp(filepath.Dir(dest), ".neusis-*.part")
	if err != nil {
		return "", err
	}
	defer os.Remove(tmp.Name())
	defer tmp.Close()

	halves := &half{moved: moved}
	h := sha256.New()
	if _, err := io.CopyBuffer(io.MultiWriter(onlyWriter{tmp}, h, halves), onlyReader{in}, make([]byte, bufferSize)); err != nil {
		return "", fmt.Errorf("copy %s: %w", src, err)
	}
	if err := tmp.Sync(); err != nil {
		return "", err
	}
	hash = hex.EncodeToString(h.Sum(nil))

	back, err := os.Open(tmp.Name())
	if err != nil {
		return "", err
	}
	defer back.Close()
	uncached(back)
	written, err := hashOf(io.TeeReader(back, halves))
	if err != nil {
		return "", err
	}
	if written != hash {
		return "", fmt.Errorf("the copy of %s is not what was read from it", src)
	}
	if err := os.Chmod(tmp.Name(), 0o644); err != nil {
		return "", err
	}
	if err := os.Chtimes(tmp.Name(), info.ModTime(), info.ModTime()); err != nil {
		return "", err
	}
	return hash, place(tmp.Name())
}

type onlyWriter struct{ io.Writer }

// half hears a file's bytes twice, as they are written and as they are read back, and tells of
// each once.
type half struct {
	moved      func(int64)
	seen, told int64
}

func (h *half) Write(p []byte) (int, error) {
	h.seen += int64(len(p))
	if n := h.seen/2 - h.told; n > 0 && h.moved != nil {
		h.told += n
		h.moved(n)
	}
	return len(p), nil
}

// Free returns path, or path with -2, -3 … before its extension, whichever does not exist and
// is not in taken, whose paths are in lower case, as a Mac's disk does not tell cases apart.
func Free(path string, taken map[string]bool) string {
	ext := filepath.Ext(path)
	try := path
	for n := 2; ; n++ {
		if _, err := os.Lstat(try); errors.Is(err, fs.ErrNotExist) && !taken[strings.ToLower(try)] {
			return try
		}
		try = fmt.Sprintf("%s-%d%s", strings.TrimSuffix(path, ext), n, ext)
	}
}

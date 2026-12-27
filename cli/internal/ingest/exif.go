package ingest

import (
	"bytes"
	"encoding/binary"
	"io"
	"os"
	"strings"
	"time"
)

const (
	tagExif     = 0x8769
	tagOriginal = 0x9003
	tagDateTime = 0x0132
)

// Taken is when the camera's clock says a JPEG or a TIFF-like raw file (ARW, NEF, CR2, DNG) was
// taken, as the wall time it wrote; false when the file does not say.
func Taken(path string) (time.Time, bool) {
	f, err := os.Open(path)
	if err != nil {
		return time.Time{}, false
	}
	defer f.Close()
	info, err := f.Stat()
	if err != nil {
		return time.Time{}, false
	}
	head := make([]byte, 2)
	if _, err := f.ReadAt(head, 0); err != nil {
		return time.Time{}, false
	}
	if head[0] != 0xFF || head[1] != 0xD8 {
		return tiffTime(io.NewSectionReader(f, 0, info.Size()))
	}
	// a JPEG: segments up to the one that holds the Exif TIFF
	for at := int64(2); ; {
		h := make([]byte, 10)
		if _, err := f.ReadAt(h, at); err != nil || h[0] != 0xFF || h[1] == 0xDA || h[1] == 0xD9 {
			return time.Time{}, false
		}
		size := int64(binary.BigEndian.Uint16(h[2:]))
		if h[1] == 0xE1 && bytes.Equal(h[4:], []byte("Exif\x00\x00")) {
			return tiffTime(io.NewSectionReader(f, at+10, size-8))
		}
		at += 2 + size
	}
}

func tiffTime(r io.ReaderAt) (time.Time, bool) {
	h := make([]byte, 8)
	if _, err := r.ReadAt(h, 0); err != nil {
		return time.Time{}, false
	}
	var order binary.ByteOrder
	switch string(h[:2]) {
	case "II":
		order = binary.LittleEndian
	case "MM":
		order = binary.BigEndian
	default:
		return time.Time{}, false
	}
	first := directory(r, order, order.Uint32(h[4:]))
	if e, ok := first[tagExif]; ok {
		if t, ok := asciiTime(r, order, directory(r, order, order.Uint32(e[8:]))[tagOriginal]); ok {
			return t, true
		}
	}
	return asciiTime(r, order, first[tagDateTime])
}

// directory reads a TIFF directory: its 12-byte entries by tag.
func directory(r io.ReaderAt, order binary.ByteOrder, at uint32) map[uint16][]byte {
	n := make([]byte, 2)
	if _, err := r.ReadAt(n, int64(at)); err != nil {
		return nil
	}
	all := make([]byte, 12*int(order.Uint16(n)))
	if _, err := r.ReadAt(all, int64(at)+2); err != nil {
		return nil
	}
	entries := map[uint16][]byte{}
	for i := 0; i < len(all); i += 12 {
		entries[order.Uint16(all[i:])] = all[i : i+12]
	}
	return entries
}

func asciiTime(r io.ReaderAt, order binary.ByteOrder, entry []byte) (time.Time, bool) {
	const layout = "2006:01:02 15:04:05"
	if entry == nil || order.Uint32(entry[4:]) < uint32(len(layout)) {
		return time.Time{}, false
	}
	text := make([]byte, len(layout))
	if _, err := r.ReadAt(text, int64(order.Uint32(entry[8:]))); err != nil {
		return time.Time{}, false
	}
	t, err := time.Parse(layout, strings.TrimSpace(string(text)))
	return t, err == nil
}

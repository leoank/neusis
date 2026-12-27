package main

import (
	"bufio"
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"os"
)

// audioHash is the SHA-256 of a FLAC or Ogg file's sound as it is encoded, without tags and
// covers: two files with the same one are the same track, whatever their tags say.
func audioHash(path string) (string, error) {
	f, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer f.Close()
	r := bufio.NewReaderSize(f, 1<<20)
	magic, err := r.Peek(4)
	if err != nil {
		return "", fmt.Errorf("%s: %w", path, err)
	}
	h := sha256.New()
	switch string(magic) {
	case "fLaC":
		err = flacAudio(h, r)
	case "OggS":
		err = oggAudio(h, r)
	default:
		err = errors.New("neither FLAC nor Ogg")
	}
	if err != nil {
		return "", fmt.Errorf("%s: %w", path, err)
	}
	return hex.EncodeToString(h.Sum(nil)), nil
}

// flacAudio writes what follows the metadata blocks.
func flacAudio(w io.Writer, r *bufio.Reader) error {
	if _, err := r.Discard(4); err != nil {
		return err
	}
	for last := false; !last; {
		var head [4]byte
		if _, err := io.ReadFull(r, head[:]); err != nil {
			return err
		}
		last = head[0]&0x80 != 0
		if _, err := r.Discard(int(head[1])<<16 | int(head[2])<<8 | int(head[3])); err != nil {
			return err
		}
	}
	n, err := io.Copy(w, r)
	if err == nil && n == 0 {
		err = errors.New("no sound in it")
	}
	return err
}

// oggAudio writes the packets that hold sound. Pages are numbered anew when the tags grow, so
// their headers are left out. The tags are the second packet, and sound starts on a new page after
// the headers: two packets for Opus (RFC 7845), three for Vorbis.
func oggAudio(w io.Writer, r *bufio.Reader) error {
	headers, packets, sound := 0, 0, false
	for page := 0; ; page++ {
		var head [27]byte
		if _, err := io.ReadFull(r, head[:]); err == io.EOF && sound {
			return nil
		} else if err != nil {
			return err
		}
		if string(head[:4]) != "OggS" {
			return errors.New("a damaged page")
		}
		sizes := make([]byte, head[26])
		if _, err := io.ReadFull(r, sizes); err != nil {
			return err
		}
		size := 0
		for _, s := range sizes {
			size += int(s)
		}
		body := make([]byte, size)
		if _, err := io.ReadFull(r, body); err != nil {
			return err
		}
		if page == 0 {
			switch {
			case bytes.HasPrefix(body, []byte("OpusHead")):
				headers = 2
			case bytes.HasPrefix(body, []byte("\x01vorbis")):
				headers = 3
			default:
				return errors.New("neither Opus nor Vorbis")
			}
		}
		if packets >= headers {
			sound = true
			// the sizes say where packets end
			if _, err := w.Write(append(sizes, body...)); err != nil {
				return err
			}
			continue
		}
		for _, s := range sizes {
			if s < 255 {
				packets++
			}
		}
	}
}

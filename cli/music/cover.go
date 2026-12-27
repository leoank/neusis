package main

import (
	"bytes"
	"fmt"
	"image"
	"image/draw"
	"image/jpeg"
	_ "image/png"

	xdraw "golang.org/x/image/draw"
)

// plainCover says whether every player can show a cover: a baseline JPEG, no larger than size.
// Small players show neither a progressive JPEG nor, some of them, a PNG.
func plainCover(cover []byte, size int) bool {
	c, format, err := image.DecodeConfig(bytes.NewReader(cover))
	return err == nil && format == "jpeg" && c.Width <= size && c.Height <= size && !progressive(cover)
}

// progressive looks for the frame's marker, which says how a JPEG is encoded.
func progressive(b []byte) bool {
	for i := 2; i+4 <= len(b) && b[i] == 0xFF; {
		switch m := b[i+1]; {
		case m == 0xFF: // a fill byte
			i++
			continue
		case m == 0xC2:
			return true
		case m == 0xC0 || m == 0xC1 || m == 0xDA:
			return false
		}
		i += 2 + int(b[i+2])<<8 + int(b[i+3])
	}
	return false
}

// makePlain encodes a cover as a baseline JPEG, scaled down to size when it is larger.
func makePlain(cover []byte, size int) ([]byte, error) {
	img, _, err := image.Decode(bytes.NewReader(cover))
	if err != nil {
		return nil, fmt.Errorf("the cover: %w", err)
	}
	b := img.Bounds()
	w, h := b.Dx(), b.Dy()
	if long := max(w, h); long > size {
		w, h = max(1, w*size/long), max(1, h*size/long)
	}
	out := image.NewRGBA(image.Rect(0, 0, w, h))
	// what a PNG leaves transparent is white, not black
	draw.Draw(out, out.Bounds(), image.White, image.Point{}, draw.Src)
	xdraw.CatmullRom.Scale(out, out.Bounds(), img, b, xdraw.Over, nil)
	var buf bytes.Buffer
	err = jpeg.Encode(&buf, out, &jpeg.Options{Quality: 92}) // image/jpeg writes baseline only
	return buf.Bytes(), err
}

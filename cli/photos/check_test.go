package main

import (
	"encoding/binary"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// raw and jpg put a picture straight into the library.
func (w world) raw(rel, taken string) {
	w.write(filepath.Join(w.library, rel), tiff(taken, binary.LittleEndian)+rel)
}

func (w world) jpg(rel, taken string) {
	w.write(filepath.Join(w.library, rel), jpeg(taken, rel, binary.BigEndian))
}

func (w world) link(to, rel string) {
	w.t.Helper()
	path := filepath.Join(w.library, rel)
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		w.t.Fatal(err)
	}
	if err := os.Symlink(to, path); err != nil {
		w.t.Fatal(err)
	}
}

func TestWhatImportMakesPassesTheCheck(t *testing.T) {
	w := newWorld(t)
	w.shoot(1, "2026:08:28 13:04:16")
	w.film("C0001", "2026-08-28T13:10:00")
	w.run("import", "--event", "Raksha bandhan")
	w.run("import", "--trip", "Japan Trip") // nothing new
	w.shoot(2, "2026:09:01 10:00:00")
	w.shoot(3, "2026:09:03 10:00:00")
	w.run("import", "--trip", "Pune Trip")
	out := w.run("check")
	if strings.Contains(out, "PROBLEM") || strings.Contains(out, "note") {
		t.Errorf("found something in what import made:\n%s", out)
	}
	has(t, out, "7 pictures and videos checked")
}

func TestOldNamesAndOwnFoldersAreOnlyNotes(t *testing.T) {
	w := newWorld(t)
	w.raw("2026 - Teez/raw/DSC00001.ARW", "2026:09:14 18:00:00")
	w.jpg("2026 - Teez/jpeg/DSC00001.JPG", "2026:09:14 18:00:00")
	w.jpg("2026 - Teez/jpeg/DSC00002.JPG", "2018:01:01 04:17:58")
	w.jpg("2026 - Teez/jpeg/DSC00003.JPG", "2026:09:15 00:10:00")
	w.raw("2026 - Teez/raw/DSC00002.ARW", "2018:01:01 04:17:58")
	w.write(filepath.Join(w.library, "2026 - Teez/raw/IDCLabelInfo.xml"), "x")
	w.link("../jpeg/DSC00001.JPG", "2026 - Teez/selected/DSC00001.JPG")
	w.write(filepath.Join(w.library, "Screenshot.png"), "x")
	w.write(filepath.Join(w.library, "Photos Library.photoslibrary", "a.jpg"), "x")
	out := w.run("check")
	has(t, out,
		"an event named before the tool, without its day (1)",
		"files named before the tool, without their time (1)",
		"a folder of your own (1)\n    selected",
		"a date that is years before the rest, from a camera whose clock was not set (2)\n    jpeg/DSC00002.JPG\n    raw/DSC00002.ARW",
		"a jpeg without its raw (1)\n    jpeg/DSC00003.JPG",
		"in no event, so backup leaves it (1)\n    Screenshot.png")
	if strings.Contains(out, "PROBLEM") {
		t.Errorf("a problem:\n%s", out)
	}
}

func TestEachBreakOfTheLayoutIsAProblem(t *testing.T) {
	w := newWorld(t)
	noon := "2026:05:05 12:00:00"
	e := "2026-05-05 - Party/"
	w.raw(e+"raw/20260505_120000_DSC00001.ARW", noon)
	w.raw(e+"raw/20260505_130000_DSC00002.ARW", noon)
	w.raw(e+"jpeg/20260505_120000_DSC00003.ARW", noon)
	w.raw(e+"raw/DSC00004.ARW", "2026:05:20 00:00:00")
	w.raw(e+"DSC00005.ARW", noon)
	w.write(filepath.Join(w.library, e, "raw/DSC00006.ARW"), "")
	w.write(filepath.Join(w.library, e, "raw/DSC00007.ARW"), "no picture")
	w.write(filepath.Join(w.library, e, "raw/notes.xmp"), "x")
	w.write(filepath.Join(w.library, e, "video/C0001M01.XML"), "x")
	w.link("../raw/gone.ARW", e+"selected/gone.ARW")

	trip := "2026 - Trip/"
	w.raw(trip+"day-01_2026-06-01/raw/DSC00001.ARW", "2026:06:01 12:00:00")
	w.raw(trip+"day-02_2026-06-02/raw/DSC00002.ARW", "2026:06:03 00:30:00")
	w.raw(trip+"day-04_2026-06-03/raw/DSC00003.ARW", "2026:06:03 12:00:00")
	w.raw(trip+"raw/DSC00004.ARW", "2026:06:03 12:00:00")
	w.raw(trip+"Day 5/raw/DSC00005.ARW", "2026:06:05 12:00:00")

	w.raw("2026-07-02 - Late/raw/DSC00001.ARW", "2026:07:01 12:00:00")

	// the same picture under another name, in another event
	twin := filepath.Join(w.library, trip, "day-01_2026-06-01/raw/DSC00009.ARW")
	text, _ := os.ReadFile(filepath.Join(w.library, "2026-07-02 - Late/raw/DSC00001.ARW"))
	w.write(twin, string(text))

	out, err := w.try("check", "--all")
	if err == nil {
		t.Errorf("no failure:\n%s", out)
	}
	has(t, out,
		"a name with another time than the file's (1)\n    raw/20260505_130000_DSC00002.ARW  (taken 2026-05-05 12:00:00)",
		"a file in the wrong folder (1)\n    jpeg/20260505_120000_DSC00003.ARW  (belongs in raw)",
		"a file of another day than the event, 2026-05-05 (1)\n    raw/DSC00004.ARW",
		"a file outside raw, jpeg and video (1)\n    DSC00005.ARW",
		"an empty file (1)\n    raw/DSC00006.ARW",
		"no date in the file (1)\n    raw/DSC00007.ARW",
		"a file that is no picture or video (1)\n    raw/notes.xmp",
		"a video's XML without its video (1)\n    video/C0001M01.XML",
		"a link that leads nowhere (1)\n    selected/gone.ARW",
		"a file in another day's folder (2)",
		"day-02_2026-06-02/raw/DSC00002.ARW  (taken 2026-06-03 00:30:00)",
		"a day folder whose number does not fit its date (1)\n    day-04_2026-06-03  (should be day-03_2026-06-03)",
		"outside the trip's day folders (1)\n    raw",
		"a day folder that is not named day-NN_YYYY-MM-DD (1)\n    Day 5",
		"an event of another date than its files (1)\n    2026-07-02 - Late  (they begin on 2026-07-01)",
		"a file that is in the library twice (1)",
	)
}

func TestTheCheckChangesNothing(t *testing.T) {
	w := newWorld(t)
	w.raw("2026 - Teez/raw/DSC00001.ARW", "2026:09:14 18:00:00")
	w.run("check")
	entries, _ := os.ReadDir(w.library)
	if len(entries) != 1 {
		t.Errorf("the check left something: %v", entries)
	}
}

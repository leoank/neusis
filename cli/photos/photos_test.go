package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"
)

// jpeg is a JPEG with an Exif date and no picture; order says which end numbers begin with.
func jpeg(taken, body string, order binary.ByteOrder) string {
	return "\xff\xd8\xff\xe1" + be16(len(tiff(taken, order))+8) + "Exif\x00\x00" + tiff(taken, order) + "\xff\xda" + body
}

func be16(n int) string { return string([]byte{byte(n >> 8), byte(n)}) }

// tiff is what an ARW begins with: a directory that points to the Exif one, with the date.
func tiff(taken string, order binary.ByteOrder) string {
	var b bytes.Buffer
	mark := "II"
	if order == binary.BigEndian {
		mark = "MM"
	}
	b.WriteString(mark)
	w := func(v any) { binary.Write(&b, order, v) }
	w(uint16(42))
	w(uint32(8))
	w(uint16(1)) // one entry: the Exif directory, at 26
	w(uint16(0x8769))
	w(uint16(4))
	w(uint32(1))
	w(uint32(26))
	w(uint32(0))
	w(uint16(1)) // one entry: DateTimeOriginal, at 44
	w(uint16(0x9003))
	w(uint16(2))
	w(uint32(20))
	w(uint32(44))
	w(uint32(0))
	b.WriteString(taken + "\x00")
	return b.String()
}

type world struct {
	t                     *testing.T
	card, library, backup string
}

func newWorld(t *testing.T) world {
	dir := t.TempDir()
	t.Setenv("XDG_CONFIG_HOME", filepath.Join(dir, "config"))
	w := world{t, filepath.Join(dir, "card"), filepath.Join(dir, "library"), filepath.Join(dir, "backup")}
	for _, d := range []string{filepath.Join(w.card, "DCIM", "100MSDCF"), w.library, w.backup} {
		if err := os.MkdirAll(d, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	now = func() time.Time { return time.Date(2026, 12, 27, 12, 0, 0, 0, time.UTC) }
	askName = func(group) (string, error) { t.Fatal("asked for a name"); return "", nil }
	return w
}

func (w world) write(path, text string) {
	w.t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		w.t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(text), 0o644); err != nil {
		w.t.Fatal(err)
	}
}

// shoot puts a raw and a jpeg on the card.
func (w world) shoot(number int, taken string) {
	name := filepath.Join(w.card, "DCIM", "100MSDCF", fmt.Sprintf("DSC%05d", number))
	w.write(name+".ARW", tiff(taken, binary.LittleEndian)+"raw "+taken)
	w.write(name+".JPG", jpeg(taken, "jpeg "+taken, binary.BigEndian))
}

func (w world) film(name, taken string) {
	clip := filepath.Join(w.card, "PRIVATE", "M4ROOT", "CLIP", name)
	w.write(clip+".MP4", "film "+taken)
	w.write(clip+"M01.XML", `<CreationDate value="`+taken+`+05:30"/>`)
	w.write(filepath.Join(w.card, "PRIVATE", "M4ROOT", "THMBNL", name+"T01.JPG"), "preview")
}

func (w world) run(args ...string) string {
	w.t.Helper()
	out, err := w.try(args...)
	if err != nil {
		w.t.Fatalf("neusis photos %s: %v\n%s", strings.Join(args, " "), err, out)
	}
	return out
}

func (w world) try(args ...string) (string, error) {
	cmd := newRootCmd()
	var out bytes.Buffer
	cmd.SetOut(&out)
	cmd.SetErr(&out)
	cmd.SilenceUsage, cmd.SilenceErrors = true, true
	cmd.SetArgs(append(args, "--from", w.card, "--library", w.library, "--backup", w.backup))
	err := cmd.ExecuteContext(context.Background())
	return out.String(), err
}

func (w world) files(root string) []string {
	files, err := filesOf(root)
	if err != nil {
		w.t.Fatal(err)
	}
	var out []string
	for _, f := range files {
		out = append(out, f.rel)
	}
	slices.Sort(out)
	return out
}

func (w world) expect(root string, want ...string) {
	w.t.Helper()
	slices.Sort(want)
	if got := w.files(root); !slices.Equal(got, want) {
		w.t.Errorf("files:\n  %s\nwant:\n  %s", strings.Join(got, "\n  "), strings.Join(want, "\n  "))
	}
}

func has(t *testing.T, out string, want ...string) {
	t.Helper()
	for _, s := range want {
		if !strings.Contains(out, s) {
			t.Errorf("no %q in:\n%s", s, out)
		}
	}
}

func TestACardFromImportToSafe(t *testing.T) {
	w := newWorld(t)
	w.shoot(4167, "2026:08:28 13:04:16")
	w.shoot(4168, "2026:08:29 00:10:00")
	w.film("C0107", "2026-08-28T16:36:46")
	event := "2026-08-28 - Raksha bandhan"
	want := []string{
		event + "/raw/20260828_130416_DSC04167.ARW", event + "/jpeg/20260828_130416_DSC04167.JPG",
		event + "/raw/20260829_001000_DSC04168.ARW", event + "/jpeg/20260829_001000_DSC04168.JPG",
		event + "/video/20260828_163646_C0107.MP4", event + "/video/20260828_163646_C0107M01.XML",
	}
	has(t, w.run("status"), "5 of them new", "NOT safe to format: 5 files are not imported")
	w.run("import", "--event", "Raksha bandhan", "--dry-run")
	w.expect(w.library)
	w.run("import", "--event", "Raksha bandhan")
	w.expect(w.library, want...)
	has(t, w.run("status"), "0 of them new", "NOT safe to format: 5 files have no second copy")
	w.run("backup")
	w.expect(w.backup, want...)
	has(t, w.run("status"), "safe to format, in the camera")
	has(t, w.run("import", "--event", "Raksha bandhan"), "0 new, 5 imported before")
	w.expect(w.library, want...)
	if got := w.files(w.card); len(got) != 7 {
		t.Errorf("the card has changed: %v", got)
	}
}

func TestAPictureThrownAwayStaysAway(t *testing.T) {
	w := newWorld(t)
	w.shoot(1, "2026:08:28 13:04:16")
	w.run("import", "--event", "Teez")
	w.run("backup")
	if err := os.Remove(filepath.Join(w.library, "2026-08-28 - Teez/raw/20260828_130416_DSC00001.ARW")); err != nil {
		t.Fatal(err)
	}
	w.run("import", "--event", "Teez")
	w.expect(w.library, "2026-08-28 - Teez/jpeg/20260828_130416_DSC00001.JPG")
	has(t, w.run("status"), "safe to format", "but for 1 files that are not in the library")
}

// The camera's counter starts again, so another picture has the name.
func TestTheSameNameIsAnotherPicture(t *testing.T) {
	w := newWorld(t)
	old := filepath.Join(w.library, "2026 - Teez", "raw", "DSC00001.ARW")
	w.write(old, tiff("2026:04:29 22:52:50", binary.LittleEndian)+"raw 2026:04:29 22:52:50")
	w.shoot(1, "2026:09:14 18:40:48")
	w.run("import", "--event", "Teez")
	w.expect(w.library, "2026 - Teez/raw/DSC00001.ARW",
		"2026 - Teez/raw/20260914_184048_DSC00001.ARW", "2026 - Teez/jpeg/20260914_184048_DSC00001.JPG")
}

// What was imported by hand, before the tool, is known by its content, wherever it is.
func TestAnOldImportIsKnown(t *testing.T) {
	w := newWorld(t)
	w.shoot(1, "2026:09:14 18:40:48")
	text, _ := os.ReadFile(filepath.Join(w.card, "DCIM/100MSDCF/DSC00001.ARW"))
	w.write(filepath.Join(w.library, "2026 - Teez/raw/DSC00001.ARW"), string(text))
	w.run("import", "--event", "Other", "--dry-run")
	if _, err := os.Stat(filepath.Join(w.library, ledgerName)); !os.IsNotExist(err) {
		t.Errorf("a dry run left its ledger: %v", err)
	}
	has(t, w.run("import", "--event", "Other"), "1 new, 1 imported before")
	w.expect(w.library, "2026 - Teez/raw/DSC00001.ARW", "2026-09-14 - Other/jpeg/20260914_184048_DSC00001.JPG")
}

// An event whose folder got another name is not one that was thrown away.
func TestARenamedEventStillNeedsItsCopy(t *testing.T) {
	w := newWorld(t)
	w.shoot(1, "2026:09:14 18:40:48")
	w.run("import", "--event", "Teez")
	if err := os.Rename(filepath.Join(w.library, "2026-09-14 - Teez"), filepath.Join(w.library, "2026-09-14 - Teej")); err != nil {
		t.Fatal(err)
	}
	has(t, w.run("status"), "NOT safe to format: 2 files have no second copy")
}

func TestATripGoesOnWithItsDays(t *testing.T) {
	w := newWorld(t)
	if err := os.MkdirAll(filepath.Join(w.library, "2026 - Japan Trip/day-03_2026-04-30/raw"), 0o755); err != nil {
		t.Fatal(err)
	}
	w.shoot(1, "2026:05:04 10:00:00")
	w.shoot(2, "2018:01:01 04:20:04")
	w.shoot(3, "2026:05:05 09:00:00")
	w.shoot(4, "2026:05:06 09:00:00")
	has(t, w.run("import", "--trip", "japan trip", "--days", "2018-01-01..2026-05-05"),
		"doubtful date, years before the rest: DSC00002.ARW")
	w.expect(w.library,
		"2026 - Japan Trip/day-07_2026-05-04/raw/20260504_100000_DSC00001.ARW",
		"2026 - Japan Trip/day-07_2026-05-04/jpeg/20260504_100000_DSC00001.JPG",
		"2026 - Japan Trip/undated/raw/20180101_042004_DSC00002.ARW",
		"2026 - Japan Trip/undated/jpeg/20180101_042004_DSC00002.JPG",
		"2026 - Japan Trip/day-08_2026-05-05/raw/20260505_090000_DSC00003.ARW",
		"2026 - Japan Trip/day-08_2026-05-05/jpeg/20260505_090000_DSC00003.JPG")
	has(t, w.run("status"), "2 files are not imported")
}

func TestEachGroupOfDaysIsAskedFor(t *testing.T) {
	w := newWorld(t)
	w.shoot(1, "2026:08:28 23:00:00")
	w.shoot(2, "2026:08:29 08:00:00")
	w.shoot(3, "2026:09:14 18:00:00")
	w.shoot(4, "2018:01:01 00:00:00")
	var asked []string
	askName = func(g group) (string, error) {
		asked = append(asked, fmt.Sprint(g.first().day(), " ", g.last().day(), " ", g.doubtful))
		return map[string]string{"2026-08-28": "Raksha bandhan"}[g.first().day()], nil
	}
	has(t, w.run("import"), "4 files imported", "4 files stay on the card alone")
	want := []string{"2018-01-01 2018-01-01 true", "2026-08-28 2026-08-29 false", "2026-09-14 2026-09-14 false"}
	if !slices.Equal(asked, want) {
		t.Errorf("asked %q, want %q", asked, want)
	}
}

// The first backup was made by hand, in a folder without the year.
func TestTheBackupMadeByHandCounts(t *testing.T) {
	w := newWorld(t)
	w.write(filepath.Join(w.library, "2026 - Japan Trip/day-03_2026-04-30/raw/DSC1.ARW"), "one")
	w.write(filepath.Join(w.library, "2026 - Japan Trip/day-03_2026-04-30/raw/DSC2.ARW"), "two")
	w.write(filepath.Join(w.library, "2026 - Japan Trip/day-03_2026-04-30/raw/DSC3.ARW"), "changed")
	w.write(filepath.Join(w.backup, "Japan Trip/day-03_2026-04-30/raw/DSC1.ARW"), "one")
	w.write(filepath.Join(w.backup, "Japan Trip/day-03_2026-04-30/raw/DSC3.ARW"), "three")
	if err := os.Symlink("day-03_2026-04-30/raw/DSC1.ARW", filepath.Join(w.library, "2026 - Japan Trip/link")); err != nil {
		t.Fatal(err)
	}
	has(t, w.run("backup", "Japan Trip"), "1 files copied", "changed since its copy")
	w.expect(w.backup, "Japan Trip/day-03_2026-04-30/raw/DSC1.ARW", "Japan Trip/day-03_2026-04-30/raw/DSC2.ARW",
		"Japan Trip/day-03_2026-04-30/raw/DSC3.ARW")
	if text, _ := os.ReadFile(filepath.Join(w.backup, "Japan Trip/day-03_2026-04-30/raw/DSC3.ARW")); string(text) != "three" {
		t.Errorf("the copy was replaced with %q", text)
	}
}

func TestWhatItDoesNotKnowKeepsTheCard(t *testing.T) {
	w := newWorld(t)
	w.write(filepath.Join(w.card, "DCIM/100MSDCF/NOTE.WAV"), "a voice memo")
	has(t, w.run("status"), "1 other files are only there", "NOTE.WAV")
}

func TestABadNameIsRefused(t *testing.T) {
	w := newWorld(t)
	w.shoot(1, "2026:08:28 23:00:00")
	if out, err := w.try("import", "--event", "a/b"); err == nil {
		t.Errorf("a name with a slash was taken:\n%s", out)
	}
	w.expect(w.library)
}

func TestAnAlbumsCoverIsNoPicture(t *testing.T) {
	w := newWorld(t)
	w.write(filepath.Join(w.card, "Music", "Album", "cover.jpg"), "a cover")
	shots, _, err := scan(w.card, now())
	if err != nil || len(shots) != 0 {
		t.Errorf("found %v (%v)", shots, err)
	}
	// a folder that is no card may be called so
	other := t.TempDir()
	w.write(filepath.Join(other, "Music", "stage.jpg"), "a picture")
	if shots, _, err = scan(other, now()); err != nil || len(shots) != 1 {
		t.Errorf("found %v (%v)", shots, err)
	}
}

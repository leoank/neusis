package ingest

import (
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func write(t *testing.T, path, text string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(text), 0o644); err != nil {
		t.Fatal(err)
	}
}

func TestCopyKeepsTheTimeAndNeverReplaces(t *testing.T) {
	dir := t.TempDir()
	src, dest := filepath.Join(dir, "a"), filepath.Join(dir, "deep", "b")
	write(t, src, "picture")
	when := time.Date(2026, 8, 28, 13, 4, 16, 0, time.UTC)
	if err := os.Chtimes(src, when, when); err != nil {
		t.Fatal(err)
	}
	hash, err := Copy(src, dest, nil)
	if err != nil {
		t.Fatal(err)
	}
	if want, _ := Hash(src); hash != want {
		t.Errorf("hash %s, want %s", hash, want)
	}
	if info, _ := os.Stat(dest); !info.ModTime().Equal(when) {
		t.Errorf("time %s, want %s", info.ModTime(), when)
	}
	write(t, src, "another")
	if _, err := Copy(src, dest, nil); !errors.Is(err, fs.ErrExist) {
		t.Errorf("a copy over a file: %v, want ErrExist", err)
	}
	if text, _ := os.ReadFile(dest); string(text) != "picture" {
		t.Errorf("the file there became %q", text)
	}
	if left, _ := filepath.Glob(filepath.Join(dir, "deep", ".neusis-*")); len(left) > 0 {
		t.Errorf("left behind: %v", left)
	}
}

func TestLedgerRemembers(t *testing.T) {
	path := filepath.Join(t.TempDir(), "ledger")
	l, err := OpenLedger(path)
	if err != nil {
		t.Fatal(err)
	}
	e := Entry{Hash: "h", Size: 3, Name: "DSC1.ARW", ModTime: time.Unix(100, 5), Path: "x/DSC1.ARW"}
	if err := l.Add(e); err != nil {
		t.Fatal(err)
	}
	if l, err = OpenLedger(path); err != nil {
		t.Fatal(err)
	}
	if got, ok := l.Seen("DSC1.ARW", 3, time.Unix(100, 0)); !ok || got.Path != e.Path {
		t.Errorf("Seen: %v %v", got, ok)
	}
	if _, ok := l.Seen("DSC1.ARW", 4, time.Unix(100, 0)); ok {
		t.Error("another size was seen")
	}
	if _, ok := l.Has("h"); !ok {
		t.Error("the content is not known")
	}
}

func TestFreeCountsUp(t *testing.T) {
	dir := t.TempDir()
	write(t, filepath.Join(dir, "a.jpg"), "")
	got := Free(filepath.Join(dir, "a.jpg"), map[string]bool{strings.ToLower(filepath.Join(dir, "a-2.jpg")): true})
	if want := filepath.Join(dir, "a-3.jpg"); got != want {
		t.Errorf("got %s, want %s", got, want)
	}
}

func TestTakenOfWhatIsNoPicture(t *testing.T) {
	dir := t.TempDir()
	for name, text := range map[string]string{"empty": "", "text": "hello, world", "cut": "\xff\xd8\xff\xe1\x00", "tiff": "II*\x00\xff\xff\xff\xff"} {
		write(t, filepath.Join(dir, name), text)
		if at, ok := Taken(filepath.Join(dir, name)); ok {
			t.Errorf("%s: %s", name, at)
		}
	}
}

func TestReplaceTakesTheFilesPlace(t *testing.T) {
	dir := t.TempDir()
	src, dest := filepath.Join(dir, "new"), filepath.Join(dir, "card", "song")
	if err := os.MkdirAll(filepath.Dir(dest), 0o755); err != nil {
		t.Fatal(err)
	}
	for path, text := range map[string]string{src: "new", dest: "old"} {
		if err := os.WriteFile(path, []byte(text), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := Replace(filepath.Join(dir, "none"), dest, nil); err == nil {
		t.Error("nothing was copied and no error came")
	}
	if b, _ := os.ReadFile(dest); string(b) != "old" {
		t.Errorf("a failed copy left %q", b)
	}
	if _, err := Replace(src, dest, nil); err != nil {
		t.Fatal(err)
	}
	if b, _ := os.ReadFile(dest); string(b) != "new" {
		t.Errorf("the file is %q", b)
	}
	if left, _ := os.ReadDir(filepath.Dir(dest)); len(left) != 1 {
		t.Errorf("%d files are left", len(left))
	}
}

func TestCopyTellsOfEachByteOnce(t *testing.T) {
	dir := t.TempDir()
	src := filepath.Join(dir, "src")
	if err := os.WriteFile(src, make([]byte, 9<<20+1), 0o644); err != nil {
		t.Fatal(err)
	}
	var sum int64
	calls := 0
	if _, err := Copy(src, filepath.Join(dir, "dest"), func(n int64) { sum += n; calls++ }); err != nil {
		t.Fatal(err)
	}
	if sum != 9<<20+1 || calls < 4 {
		t.Errorf("told of %d bytes in %d calls", sum, calls)
	}
}

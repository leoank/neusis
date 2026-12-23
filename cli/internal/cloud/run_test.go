package cloud

import (
	"context"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// What is missing is said before anything is asked of the network.
func TestRunSaysWhatIsMissing(t *testing.T) {
	flake := t.TempDir()
	opts := Options{Host: "cloud1", FlakeDir: flake, KeysDir: "keys", Out: io.Discard, ErrOut: io.Discard}
	if err := Run(context.Background(), opts); err == nil || !strings.Contains(err.Error(), "keys/cloud1 is not there") {
		t.Errorf("got %v", err)
	}
	if err := os.MkdirAll(filepath.Join(flake, "keys", "cloud1"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := Run(context.Background(), opts); err == nil || !strings.Contains(err.Error(), "--ip, or --stack") {
		t.Errorf("got %v", err)
	}
}

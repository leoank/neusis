// Package schema has the descriptions of the options of a machine and a user, which the wizard
// shows. v2/schema.json is taken from modules/core/schema.nix by extract.nix, whose header says how.
package schema

import (
	_ "embed"
	"encoding/json"
	"sync"

	"github.com/leoank/neusis/cli/internal/source"
)

//go:embed v2/schema.json
var embedded []byte

type snapshot struct {
	Machine map[string]string `json:"machine"`
	User    map[string]string `json:"user"`
}

var (
	loadOnce sync.Once
	data     snapshot
)

// load resolves the snapshot, preferring a cached remote copy over the
// embedded one, and falling back to embedded on a malformed override.
// Lazy so a same-run refresh (before first use) is picked up.
func load() {
	raw := source.Resolve("schema-v2", "schema.json", embedded)
	if json.Unmarshal(raw, &data) != nil {
		_ = json.Unmarshal(embedded, &data)
	}
}

// Spec is the source refresh spec for the schema snapshot.
func Spec() source.Spec {
	return source.Spec{
		Subdir:     "schema-v2",
		Rel:        "schema.json",
		RemotePath: "cli/internal/schema/v2/schema.json",
	}
}

// Help returns the schema description for field in category
// ("machine" or "user"), or "" if absent.
func Help(category, field string) string {
	loadOnce.Do(load)
	switch category {
	case "machine":
		return data.Machine[field]
	case "user":
		return data.User[field]
	}
	return ""
}

// HelpOr returns the schema description for a field, falling back to
// fallback when the snapshot has nothing for it.
func HelpOr(category, field, fallback string) string {
	if h := Help(category, field); h != "" {
		return h
	}
	return fallback
}

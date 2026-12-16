package main

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"testing"
)

const themeURL = "https://github.com/o/theme/releases/download/v1.0/theme.tar.xz"

// fakeRemote serves fixed pages and the same tags for every repository.
func fakeRemote(pages map[string]string, tags ...string) remote {
	return remote{
		get: func(_ context.Context, url string) ([]byte, error) {
			page, ok := pages[url]
			if !ok {
				return nil, fmt.Errorf("%s: %w", url, errOffline)
			}

			return []byte(page), nil
		},
		tags: func(context.Context, string) ([]string, error) { return tags, nil },
	}
}

func source(url, content string) string {
	return "  - url: " + url + "\n    checksum: " + checksum(content) + "\n"
}

func TestChecks_FindNothingWhenCurrent(t *testing.T) {
	r := fakeRemote(map[string]string{
		snapshotURL: "20260101T000000Z\n20260202T000000Z\n",
		goURL:       "go1.27.5\n",
		dprintURL:   `{"latest":[{"url":"https://plugins.dprint.dev/toml-0.7.0.wasm"}]}`,
		themeURL:    "theme",
	}, "v1.0")

	for name, test := range map[string]struct {
		find check
		text string
	}{
		"snapshot": {checkSnapshot, "s#repo3.vanillaos.org/20260101T000000Z#repo3.vanillaos.org/20260202T000000Z#'"},
		"sources":  {checkSources, source(themeURL, "theme")},
		"vib":      {checkVib, "vibversion: 1.0"},
		"go":       {checkGo, "library/golang:1.27"},
		"actions":  {checkActions, "uses: o/action@v1.0"},
		"dprint":   {checkDprint, "https://plugins.dprint.dev/toml-0.7.0.wasm"},
	} {
		t.Run(name, func(t *testing.T) {
			for _, text := range []string{test.text, "no pins here"} {
				updates, err := test.find(t.Context(), r, text)
				if err != nil || len(updates) != 0 {
					t.Errorf("%q: updates %+v, error %v", text, updates, err)
				}
			}
		})
	}
}

func TestChecks_RejectUnexpectedPages(t *testing.T) {
	const page = "<html>maintenance</html>"

	r := fakeRemote(map[string]string{snapshotURL: page, goURL: page, dprintURL: page})

	for name, test := range map[string]struct {
		find check
		text string
	}{
		"snapshot": {checkSnapshot, "#repo3.vanillaos.org/20260202T000000Z#'"},
		"go":       {checkGo, "library/golang:1.27"},
		"dprint":   {checkDprint, "https://plugins.dprint.dev/toml-0.7.0.wasm"},
	} {
		t.Run(name, func(t *testing.T) {
			updates, err := test.find(t.Context(), r, test.text)
			if err == nil {
				t.Errorf("no error, updates %+v", updates)
			}
		})
	}
}

func TestCheckSources_WarnsAboutChangedKey(t *testing.T) {
	const url = "https://example.org/key.asc"

	updates, err := checkSources(t.Context(), fakeRemote(map[string]string{url: "new"}), source(url, "old"))
	if err != nil || len(updates) != 1 {
		t.Fatalf("updates %+v, error %v", updates, err)
	}

	u := updates[0]
	if u.from != checksum("old") || u.to != checksum("new") || !strings.Contains(u.note, "fingerprint") {
		t.Errorf("unexpected update: %+v", u)
	}
}

// A tag can exist before its release has files. The other sources must still be checked.
func TestCheckSources_ReportsReleaseWithoutFile(t *testing.T) {
	const url = "https://example.org/key.asc"

	r := fakeRemote(map[string]string{themeURL: "theme", url: "new"}, "v1.0", "v2.0")

	updates, err := checkSources(t.Context(), r, source(themeURL, "theme")+source(url, "old"))
	if !errors.Is(err, errOffline) {
		t.Errorf("error = %v, want errOffline", err)
	}

	if len(updates) != 1 || updates[0].name != url {
		t.Errorf("updates = %+v, want only %s", updates, url)
	}
}

func TestCheckDprint_MatchesPluginByName(t *testing.T) {
	const prefix = "https://plugins.dprint.dev/"

	r := fakeRemote(map[string]string{
		dprintURL: `{"latest":[{"url":"` + prefix + `json-0.9.0.wasm"},{"url":"` + prefix + `toml-0.8.0.wasm"}]}`,
	})

	updates, err := checkDprint(t.Context(), r, prefix+"toml-0.7.0.wasm")
	if err != nil || len(updates) != 1 || updates[0].edits[0].new != prefix+"toml-0.8.0.wasm" {
		t.Errorf("updates %+v, error %v", updates, err)
	}
}

func TestCheckActions_ListsRepeatedActionOnce(t *testing.T) {
	text := "uses: o/a@v1\nuses: o/a@v1\nuses: o/pinned@0123abc\n"

	updates, err := checkActions(t.Context(), fakeRemote(nil, "v2", "v2.1.0"), text)
	if err != nil || len(updates) != 1 || updates[0].to != "v2" {
		t.Errorf("updates %+v, error %v", updates, err)
	}
}

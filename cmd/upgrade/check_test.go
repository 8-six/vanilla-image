package main

import (
	"context"
	"errors"
	"fmt"
	"regexp"
	"strings"
	"testing"
)

const (
	themeURL = "https://github.com/o/theme/releases/download/v1.0/theme.tar.xz"
	tomlURL  = npmURL + "@dprint/toml/latest"
)

func fakeRemote(pages map[string]string, tags ...string) remote {
	return remote{
		get: func(_ context.Context, url string) ([]byte, error) {
			page, ok := pages[url]
			if !ok {
				return nil, fmt.Errorf("%s: %w", url, errOffline)
			}

			return []byte(page), nil
		},
		tags:   func(context.Context, string) ([]string, error) { return tags, nil },
		commit: func(_ context.Context, _, tag string) (string, error) { return commit(tag), nil },
	}
}

// commit returns a fake commit hash of 40 digits for a tag.
func commit(tag string) string { return checksum(tag)[:40] }

func source(url, content string) string {
	return "  - url: " + url + "\n    checksum: " + checksum(content) + "\n"
}

func TestChecks_FindNothingWhenCurrent(t *testing.T) {
	r := fakeRemote(map[string]string{
		snapshotURL: "20260101T000000Z\n20260202T000000Z\n",
		goURL:       "go1.27.5\n",
		tomlURL:     `{"version":"0.7.0"}`,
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
		"actions":  {checkActions, "uses: o/action@" + commit("v1.0") + " # v1.0"},
		"dprint":   {checkDprint, `"npm:@dprint/toml@0.7.0"`},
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

	r := fakeRemote(map[string]string{snapshotURL: page, goURL: page, tomlURL: page})

	for name, test := range map[string]struct {
		find check
		text string
	}{
		"snapshot": {checkSnapshot, "#repo3.vanillaos.org/20260202T000000Z#'"},
		"go":       {checkGo, "library/golang:1.27"},
		"dprint":   {checkDprint, `"npm:@dprint/toml@0.7.0"`},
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

func TestCheckDprint_ReportsPluginWithoutVersion(t *testing.T) {
	r := fakeRemote(map[string]string{tomlURL: `{}`, npmURL + "yaml/latest": `{"version":"0.6.0"}`})

	updates, err := checkDprint(t.Context(), r, `"npm:@dprint/toml@0.7.0", "npm:yaml@0.5.1"`)
	if !errors.Is(err, errNotFound) {
		t.Errorf("error = %v, want errNotFound", err)
	}

	if len(updates) != 1 || updates[0].edits[0].new != `"npm:yaml@0.6.0"` {
		t.Errorf("updates = %+v, want only yaml", updates)
	}
}

func TestCheckActions_ListsRepeatedActionOnce(t *testing.T) {
	pin := "uses: o/a@" + commit("v1") + " # v1\n"
	text := pin + pin + "uses: o/unpinned@v1\n"

	updates, err := checkActions(t.Context(), fakeRemote(nil, "v2", "v2.1.0"), text)
	if err != nil || len(updates) != 1 {
		t.Fatalf("updates %+v, error %v", updates, err)
	}

	want := "uses: o/a@" + commit("v2") + " # v2\n"
	if updates[0].edits[0].new != want {
		t.Errorf("new pin = %q, want %q", updates[0].edits[0].new, want)
	}
}

// The files of a release and the version that names them must change together.
func TestCheckVib_FailsWithoutReleaseFiles(t *testing.T) {
	text := "vibversion: 1.0.0\n" + checksum("vib") + "  vib-amd64\n"

	updates, err := checkVib(t.Context(), fakeRemote(nil, "v1.1.0"), text)
	if !errors.Is(err, errOffline) || len(updates) != 0 {
		t.Errorf("updates %+v, error %v, want errOffline", updates, err)
	}
}

// A pin in a form that its check does not read never gets an update, and nothing reports it.
func TestPins_MatchThisRepository(t *testing.T) {
	t.Chdir("../..")

	loaded, err := loadFiles()
	if err != nil {
		t.Fatal(err)
	}

	text := loaded.text()

	for name, test := range map[string]struct {
		pin  *regexp.Regexp
		want int
	}{
		"actions":  {actionPin, strings.Count(text, "uses: ")},
		"dprint":   {dprintPin, strings.Count(text, `"npm:`)},
		"go":       {goPin, strings.Count(text, "library/golang:")},
		"snapshot": {snapshotPin, strings.Count(text, "sed -i -E 's#repo3")},
		"sources":  {sourcePin, strings.Count(text, "checksum: ")},
		"vib":      {vibPin, 1},
		"vib file": {vibFile, strings.Count(loaded["vib.sha256"], "\n")},
	} {
		t.Run(name, func(t *testing.T) {
			found := len(test.pin.FindAllString(text, -1))
			if test.want == 0 || found != test.want {
				t.Errorf("the check reads %d of %d pins", found, test.want)
			}
		})
	}
}

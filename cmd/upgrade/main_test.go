package main

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const (
	oldModule = `# A comment stays.
commands:
  - sed -i 's#repo3.vanillaos.org/.*#repo3.vanillaos.org/20260202T000000Z#' x
  - grep 'repo3.vanillaos.org/20260202T000000Z' x
sources:
  - url: https://github.com/o/theme/releases/download/v1.0/theme-v1.0.tar.xz
    checksum: %s
  - url: https://example.org/key.asc
    checksum: %s
`
	oldRecipe = "vibversion: 1.0.0\nbase: docker.io/library/golang:1.26\n"
	oldDprint = `{ "plugins": ["npm:dprint-plugin-yaml@0.5.1"] }`
)

var errOffline = errors.New("offline")

func checksum(content string) string {
	sum := sha256.Sum256([]byte(content))

	return hex.EncodeToString(sum[:])
}

func usesAction(tag string) string { return "- uses: o/action@" + commit(tag) + " # " + tag + "\n" }

func setup(t *testing.T) remote {
	t.Helper()
	t.Chdir(t.TempDir())

	for path, content := range map[string]string{
		"recipe.yml":               oldRecipe,
		"modules/00-a.yml":         fmt.Sprintf(oldModule, checksum("theme 1.0"), checksum("old key")),
		".github/workflows/ci.yml": strings.Repeat(usesAction("v4"), 2),
		"vib.sha256":               checksum("vib 1.0.0") + "  vib-amd64\n",
		"dprint.json":              oldDprint,
	} {
		err := errors.Join(os.MkdirAll(filepath.Dir(path), 0o750), os.WriteFile(path, []byte(content), 0o644))
		if err != nil {
			t.Fatal(err)
		}
	}

	pages := map[string]string{
		snapshotURL:                          ".20260404T000000Z.tmp/\n20260202T000000Z\n20260303T000000Z\n",
		goURL:                                "go1.27.5\ntime x\n",
		npmURL + "dprint-plugin-yaml/latest": `{"version":"0.6.0"}`,
		"https://github.com/" + vibRepo + "/releases/download/v1.1.0/vib-amd64": "vib 1.1.0",
		"https://github.com/o/theme/releases/download/v1.1/theme-v1.1.tar.xz":   "theme 1.1",
		"https://example.org/key.asc":                                           "new key",
	}
	tags := map[string][]string{"o/theme": {"v1.0", "v1.1"}, "o/action": {"v4", "v5", "v5.0.0"}, vibRepo: {"v1.1.0"}}

	r := fakeRemote(pages)
	r.tags = func(_ context.Context, repo string) ([]string, error) { return tags[repo], nil }

	return r
}

func text(t *testing.T) string {
	t.Helper()

	loaded, err := loadFiles()
	if err != nil {
		t.Fatal(err)
	}

	return loaded.text()
}

func TestRun_AppliesConfirmedUpdates(t *testing.T) {
	r := setup(t)

	var out strings.Builder

	err := run(t.Context(), r, strings.NewReader(strings.Repeat("y\n", 10)), &out)
	if err != nil {
		t.Fatal(err)
	}

	got := text(t)
	for _, want := range []string{
		"# A comment stays.",
		"#repo3.vanillaos.org/20260303T000000Z#'",
		"grep 'repo3.vanillaos.org/20260303T000000Z'",
		"download/v1.1/theme-v1.1.tar.xz\n    checksum: " + checksum("theme 1.1"),
		"key.asc\n    checksum: " + checksum("new key"),
		"vibversion: 1.1.0\n", "golang:1.27\n",
		checksum("vib 1.1.0") + "  vib-amd64\n",
		strings.Repeat(usesAction("v5"), 2),
		"npm:dprint-plugin-yaml@0.6.0",
	} {
		if !strings.Contains(got, want) {
			t.Errorf("missing %q in:\n%s", want, got)
		}
	}

	out.Reset()

	err = run(t.Context(), r, strings.NewReader(""), &out)
	if err != nil || !strings.Contains(out.String(), "0 of 0 updates") {
		t.Errorf("second run: %v\n%s", err, out.String())
	}
}

func TestChdir(t *testing.T) {
	dir := t.TempDir()
	t.Chdir(t.TempDir())

	err := chdir([]string{dir})
	if err != nil {
		t.Fatal(err)
	}

	wd, err := os.Getwd()
	if err != nil || wd != dir {
		t.Errorf("working directory %q, want %q (%v)", wd, dir, err)
	}

	if !errors.Is(chdir([]string{"a", "b"}), errUsage) {
		t.Error("two arguments were accepted")
	}

	if chdir([]string{filepath.Join(dir, "missing")}) == nil {
		t.Error("a missing directory was accepted")
	}
}

func TestRun_ChangesNothingWithoutAnswer(t *testing.T) {
	r := setup(t)
	before := text(t)

	var out strings.Builder

	err := run(t.Context(), r, strings.NewReader("n\n"), &out)
	if err != nil {
		t.Fatal(err)
	}

	if text(t) != before {
		t.Error("files changed without a yes")
	}

	if !strings.Contains(out.String(), "0 of 7 updates") {
		t.Errorf("unexpected summary:\n%s", out.String())
	}
}

func TestRunSnapshot_ChangesOnlyTheSnapshot(t *testing.T) {
	r := setup(t)
	want := strings.ReplaceAll(text(t), "20260202T000000Z", "20260303T000000Z")

	for range 2 {
		err := runSnapshot(t.Context(), r, io.Discard)
		if err != nil {
			t.Fatal(err)
		}

		got := text(t)
		if got != want {
			t.Errorf("files = %s, want %s", got, want)
		}
	}
}

func TestRun_ReportsFailedCheckAndKeepsTheOthers(t *testing.T) {
	r := setup(t)
	r.tags = func(context.Context, string) ([]string, error) { return nil, errOffline }

	var out strings.Builder

	err := run(t.Context(), r, strings.NewReader("y\n"), &out)
	if !errors.Is(err, errIncomplete) || !strings.Contains(out.String(), "offline") {
		t.Errorf("failure not reported: %v\n%s", err, out.String())
	}

	if !strings.Contains(text(t), "#repo3.vanillaos.org/20260303T000000Z#") {
		t.Error("the snapshot update was lost")
	}
}

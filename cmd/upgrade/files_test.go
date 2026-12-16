package main

import (
	"errors"
	"os"
	"strings"
	"testing"
)

func TestLoadFiles_FailsOutsideRepository(t *testing.T) {
	t.Chdir(t.TempDir())

	_, err := loadFiles()
	if !errors.Is(err, os.ErrNotExist) || !strings.Contains(err.Error(), "root of the repository") {
		t.Errorf("loadFiles error = %v", err)
	}
}

func TestFilesText_HasStableOrder(t *testing.T) {
	got := files{"b": "2", "c": "3", "a": "1"}.text()
	if got != "1\n2\n3" {
		t.Errorf("text = %q", got)
	}
}

func TestUpdateApply_WritesOnlyFilesWithTheVersion(t *testing.T) {
	t.Chdir(t.TempDir())

	// The files do not exist yet, so a write shows which ones apply touched.
	f := files{"a.yml": "v1 and v1", "b.yml": "v1", "other.yml": "v3"}

	err := update{edits: []edit{{"v1", "v2"}}}.apply(f)
	if err != nil {
		t.Fatal(err)
	}

	for path, want := range map[string]string{"a.yml": "v2 and v2", "b.yml": "v2"} {
		got, err := os.ReadFile(path)
		if err != nil || string(got) != want || f[path] != want {
			t.Errorf("%s = %q, %v, in memory %q, want %q", path, got, err, f[path], want)
		}
	}

	_, err = os.Stat("other.yml")
	if !errors.Is(err, os.ErrNotExist) {
		t.Errorf("other.yml was written: %v", err)
	}
}

func TestUpdateApply_FailsWhenNothingChanges(t *testing.T) {
	err := update{name: "Go", edits: []edit{{"v1", "v2"}}}.apply(files{"a.yml": "v3"})
	if !errors.Is(err, errNoChange) {
		t.Errorf("apply error = %v, want errNoChange", err)
	}
}

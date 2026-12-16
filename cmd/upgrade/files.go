package main

import (
	"errors"
	"fmt"
	"maps"
	"os"
	"path/filepath"
	"slices"
	"strings"
)

var errNoChange = errors.New("the version to replace is in no file")

// files maps each path that can hold a pinned version to its content.
type files map[string]string

// update replaces old with new in every file that has it.
type update struct {
	name, from, to, note string
	edits                []edit
}

type edit struct{ old, new string }

func loadFiles() (files, error) {
	loaded := files{}

	for _, pattern := range []string{
		"recipe.yml", "modules/*.yml", ".github/workflows/*.yml", "dprint.json", "mise.toml",
	} {
		paths, err := filepath.Glob(pattern)
		if err != nil {
			return nil, fmt.Errorf("list %s: %w", pattern, err)
		}

		if len(paths) == 0 {
			return nil, fmt.Errorf("find %s: %w; run this from the root of the repository", pattern, os.ErrNotExist)
		}

		for _, path := range paths {
			content, err := os.ReadFile(path)
			if err != nil {
				return nil, fmt.Errorf("read a file with versions: %w", err)
			}

			loaded[path] = string(content)
		}
	}

	return loaded, nil
}

// text joins the files in a stable order, for searches that do not care about the path.
func (f files) text() string {
	contents := make([]string, 0, len(f))
	for _, path := range slices.Sorted(maps.Keys(f)) {
		contents = append(contents, f[path])
	}

	return strings.Join(contents, "\n")
}

func (u update) apply(f files) error {
	changed := false

	for _, path := range slices.Sorted(maps.Keys(f)) {
		content := f[path]
		for _, e := range u.edits {
			content = strings.ReplaceAll(content, e.old, e.new)
		}

		if content == f[path] {
			continue
		}

		err := os.WriteFile(path, []byte(content), 0o644)
		if err != nil {
			return fmt.Errorf("save the update of %s: %w", u.name, err)
		}

		f[path] = content
		changed = true
	}

	if !changed {
		return fmt.Errorf("update %s: %w", u.name, errNoChange)
	}

	return nil
}

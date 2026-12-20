package main

import (
	"errors"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

func TestLoadScript_ReadsSections(t *testing.T) {
	path := filepath.Join(t.TempDir(), "x.go")
	write(t, path, `#!/usr/bin/env gorun
// go.mod >>>
// :module m
//
// require (
// 	a v1 // indirect
// )
// <<< go.mod
// go.env >>>
// :GOPRIVATE=example.com
// <<< go.env
package main
`)

	got, err := loadScript(path)
	if err != nil {
		t.Fatal(err)
	}

	if want := "module m\n\nrequire (\n\ta v1 // indirect\n)\n"; got.mod != want {
		t.Errorf("mod = %q, want %q", got.mod, want)
	}

	if want := []string{"GOPRIVATE=example.com"}; !slices.Equal(got.env, want) {
		t.Errorf("env = %q, want %q", got.env, want)
	}

	if got.sum != "" || !strings.HasPrefix(string(got.content), "///usr/bin/env") {
		t.Errorf("sum = %q, content = %q", got.sum, got.content)
	}
}

func TestLoadScript_Errors(t *testing.T) {
	dir := t.TempDir()
	tests := []struct {
		name    string
		content string
		want    error
	}{
		{
			name: "unclosed section",
			content: `// go.mod >>>
// module m
`,
			want: errUnclosed,
		},
		{
			name: "code in section",
			content: `// go.sum >>>
package main
// <<< go.sum
`,
			want: errNotComment,
		},
		{
			name: "bad environment",
			content: `// go.env >>>
// FOO
// <<< go.env
`,
			want: errEnvironment,
		},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			path := filepath.Join(dir, "x.go")
			write(t, path, test.content)

			_, err := loadScript(path)
			if !errors.Is(err, test.want) {
				t.Errorf("loadScript(%q) = %v, want %v", test.content, err, test.want)
			}
		})
	}

	_, err := loadScript(dir)
	if !errors.Is(err, errDirectory) {
		t.Errorf("loadScript(%q) = %v, want %v", dir, err, errDirectory)
	}
}

func FuzzSection(f *testing.F) {
	f.Add("module m\n\ngo 1.27")
	f.Add(":\t// <<< go.mod")

	f.Fuzz(func(t *testing.T, text string) {
		if strings.Contains(text, "\r") {
			t.Skip("a carriage return at the end of a line is dropped")
		}

		body := strings.ReplaceAll(text, "\n", "\n// :")
		content := "// go.mod >>>\n// :" + body + "\n// <<< go.mod\n"
		want := text + "\n"

		got, err := section([]byte(content), "go.mod")
		if err != nil || got != want {
			t.Errorf("section(%q) = %q, %v, want %q", content, got, err, want)
		}
	})
}

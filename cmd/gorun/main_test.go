package main

import (
	"bytes"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
)

var gorun string

func TestMain(m *testing.M) {
	dir, err := os.MkdirTemp("", "gorun-test-")
	if err != nil {
		panic(err)
	}

	gorun = filepath.Join(dir, "gorun")
	if out, err := exec.Command("go", "build", "-trimpath", "-o", gorun, ".").CombinedOutput(); err != nil {
		panic(string(out))
	}

	code := m.Run()
	os.RemoveAll(dir)
	os.Exit(code)
}

type result struct {
	stdout, stderr string
	code           int
}

func exe(t *testing.T, dir, name string, args ...string) result {
	t.Helper()

	var stdout, stderr bytes.Buffer
	cmd := exec.Command(name, args...)
	cmd.Dir = dir
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr

	if err := cmd.Run(); err != nil && cmd.ProcessState == nil {
		t.Fatal(err)
	}

	return result{stdout.String(), stderr.String(), cmd.ProcessState.ExitCode()}
}

func write(t *testing.T, path, content string) string {
	t.Helper()

	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}

	if err := os.WriteFile(path, []byte(content), 0o755); err != nil {
		t.Fatal(err)
	}

	return path
}

func setup(t *testing.T) (dir, cache string) {
	t.Helper()
	cache = t.TempDir()
	t.Setenv("XDG_CACHE_HOME", cache)
	// Keep the build cache of Go, which also lives below XDG_CACHE_HOME.
	t.Setenv("GOCACHE", goCache)

	return t.TempDir(), filepath.Join(cache, "gorun")
}

var goCache = func() string {
	out, err := exec.Command("go", "env", "GOCACHE").Output()
	if err != nil {
		panic(err)
	}

	return strings.TrimSpace(string(out))
}()

func prints(text string) string {
	return "package main\n\nfunc main() { print(\"" + text + "\") }\n"
}

func TestShebangArgsAndExitCode(t *testing.T) {
	dir, _ := setup(t)
	path := write(t, filepath.Join(dir, "with space", "noext"), "#!"+gorun+`
package main

import ("fmt"; "os"; "io")

func main() {
	in, _ := io.ReadAll(os.Stdin)
	fmt.Printf("%q %q", os.Args[1:], in)
	os.Exit(3)
}
`)

	for range 2 {
		if got := exe(t, dir, path, "a", "b c", "-h"); got.code != 3 || got.stdout != `["a" "b c" "-h"] ""` {
			t.Fatalf("got %+v", got)
		}
	}
}

func TestOlderReplacementIsRebuilt(t *testing.T) {
	dir, _ := setup(t)
	path := write(t, filepath.Join(dir, "x.go"), prints("old"))
	exe(t, dir, gorun, path)
	write(t, path, prints("new"))

	past := time.Now().AddDate(-5, 0, 0)
	if err := os.Chtimes(path, past, past); err != nil {
		t.Fatal(err)
	}

	if got := exe(t, dir, gorun, path); got.stderr != "new" {
		t.Fatalf("got %+v", got)
	}
}

func TestSimilarAndLongPaths(t *testing.T) {
	dir, _ := setup(t)
	long := strings.Repeat("d", 200)

	for path, want := range map[string]string{"a/_b/x.go": "1", "a_/b/x.go": "2", long + "/" + long + "/x.go": "3"} {
		write(t, filepath.Join(dir, path), prints(want))

		if got := exe(t, dir, gorun, path); got.stderr != want {
			t.Fatalf("%s: got %+v", path, got)
		}
	}
}

func TestIgnoresWorkingDirectory(t *testing.T) {
	dir, _ := setup(t)
	write(t, filepath.Join(dir, "bin/go"), "#!/bin/sh\necho hijacked\n")
	write(t, filepath.Join(dir, "go"), "#!/bin/sh\necho hijacked\n")
	write(t, filepath.Join(dir, "go.mod"), "broken")
	write(t, filepath.Join(dir, "go.work"), "broken")
	path := write(t, filepath.Join(dir, "x.go"), prints("ok"))

	if got := exe(t, dir, gorun, path); got.stderr != "ok" || got.stdout != "" {
		t.Fatalf("got %+v", got)
	}
}

func TestParallelFirstRuns(t *testing.T) {
	dir, cache := setup(t)
	path := write(t, filepath.Join(dir, "x.go"), "// go.mod >>>\n// :module m\n// :go 1.27\n// <<< go.mod\n"+prints("ok"))

	var wg sync.WaitGroup
	for range 16 {
		wg.Go(func() {
			if out, err := exec.Command(gorun, path).CombinedOutput(); err != nil || string(out) != "ok" {
				t.Errorf("got %q, %v", out, err)
			}
		})
	}
	wg.Wait()

	if entries, _ := os.ReadDir(cache); len(entries) != 1 {
		t.Fatalf("cache has %d entries, want 1", len(entries))
	}
}

func TestCompileErrorNamesTheScript(t *testing.T) {
	dir, _ := setup(t)
	path := write(t, filepath.Join(dir, "x.go"), "#!/usr/bin/env gorun\npackage main\n\nfunc main() { nope() }\n")

	got := exe(t, "/", gorun, path)
	if got.code != 1 || got.stdout != "" || !strings.Contains(got.stderr, "x.go:4:") {
		t.Fatalf("got %+v", got)
	}
}

func TestErrors(t *testing.T) {
	dir, _ := setup(t)

	for name, test := range map[string]struct{ content, want string }{
		"unclosed section": {"// go.mod >>>\n// module m\n", "no closing"},
		"code in section":  {"// go.mod >>>\npackage main\n// <<< go.mod\n", "without //"},
		"bad environment":  {"// go.env >>>\n// FOO\n// <<< go.env\n", "NAME=VALUE"},
	} {
		path := write(t, filepath.Join(dir, "x.go"), test.content)
		if got := exe(t, dir, gorun, path); got.code != 1 || !strings.Contains(got.stderr, test.want) {
			t.Errorf("%s: got %+v", name, got)
		}
	}

	if got := exe(t, dir, gorun, dir); !strings.Contains(got.stderr, "is a directory") {
		t.Errorf("directory: got %+v", got)
	}

	path := write(t, filepath.Join(dir, "x.go"), prints("ok"))
	t.Setenv("PATH", "")

	if got := exe(t, dir, gorun, path); got.code != 1 || !strings.Contains(got.stderr, "install Go") {
		t.Errorf("no go: got %+v", got)
	}
}

func TestSection(t *testing.T) {
	content := "#!x\n// go.mod >>>\n// :module m\n//\n// require (\n// \ta v1 // indirect\n// )\n// <<< go.mod\npackage main\n"

	got, err := section([]byte(content), "go.mod")
	if want := "module m\n\nrequire (\n\ta v1 // indirect\n)\n"; err != nil || got != want {
		t.Fatalf("got %q, %v; want %q", got, err, want)
	}
}

func TestClean(t *testing.T) {
	dir := t.TempDir()
	now := time.Now()

	for name, age := range map[string]time.Duration{"old": 31, "used": 29, "build-old": 2, "build-new": 0} {
		path := write(t, filepath.Join(dir, name), "")
		when := now.Add(-age * 24 * time.Hour)
		if err := os.Chtimes(path, when, when); err != nil {
			t.Fatal(err)
		}
	}

	clean(dir, now)

	entries, _ := os.ReadDir(dir)
	if len(entries) != 2 || entries[0].Name() != "build-new" || entries[1].Name() != "used" {
		t.Fatalf("got %v", entries)
	}
}

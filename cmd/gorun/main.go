// Command gorun runs a single Go source file as a script.
//
// Usage: gorun FILE [ARGS...], or "#!/usr/bin/env gorun" as the first line of FILE.
//
// A script can embed its go.mod, go.sum and build environment in comments. A ":" before each
// line is optional and protects it from gofmt:
//
//	// go.mod >>>
//	// module script
//	// go 1.27
//	// require rsc.io/quote v1.5.2
//	// <<< go.mod
//
// The sections go.sum and go.env work the same way. Binaries are static unless go.env sets
// CGO_ENABLED=1, so host and containers that share a home can share the cache.
package main

import (
	"bytes"
	"crypto/sha256"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"syscall"
	"time"
)

const (
	unusedLimit = 30 * 24 * time.Hour
	buildLimit  = 24 * time.Hour
	buildPrefix = "build-"
)

type script struct {
	path    string
	content []byte
	mod     string
	sum     string
	env     []string
}

func main() {
	if len(os.Args) < 2 || os.Args[1] == "-h" || os.Args[1] == "--help" {
		fmt.Fprintln(os.Stderr, "usage: gorun FILE [ARGS...]")
		os.Exit(2)
	}

	if err := run(os.Args[1], os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, "gorun:", err)
		os.Exit(1)
	}
}

// run replaces the current process with the compiled script, so it returns only on failure.
func run(path string, argv []string) error {
	s, err := load(path)
	if err != nil {
		return err
	}

	goTool, err := exec.LookPath("go")
	if err != nil {
		return fmt.Errorf("cannot find the go command; install Go or add it to PATH: %w", err)
	}

	cache, err := os.UserCacheDir()
	if err != nil {
		return err
	}

	cache = filepath.Join(cache, "gorun")

	key, err := s.key(goTool)
	if err != nil {
		return err
	}

	binary := filepath.Join(cache, key)

	// The modification time records the last use, because many systems mount with noatime.
	now := time.Now()
	if err := os.Chtimes(binary, now, now); err != nil {
		if err := s.build(goTool, cache, binary); err != nil {
			return err
		}

		clean(cache, now)
	}

	return fmt.Errorf("cannot run %s: %w", binary, syscall.Exec(binary, argv, os.Environ()))
}

func load(path string) (*script, error) {
	path, err := filepath.Abs(path)
	if err != nil {
		return nil, err
	}

	content, err := os.ReadFile(path)
	if errors.Is(err, syscall.EISDIR) {
		return nil, fmt.Errorf("%s is a directory; use go run or go install for packages", path)
	}

	if err != nil {
		return nil, err
	}

	if bytes.HasPrefix(content, []byte("#!")) {
		copy(content, "//")
	}

	s := &script{path: path, content: content}

	if s.mod, err = section(content, "go.mod"); err != nil {
		return nil, err
	}

	if s.sum, err = section(content, "go.sum"); err != nil {
		return nil, err
	}

	env, err := section(content, "go.env")
	if err != nil {
		return nil, err
	}

	for line := range strings.Lines(env) {
		line = strings.TrimSpace(line)
		if line == "" {
			continue
		}

		if !strings.Contains(line, "=") {
			return nil, fmt.Errorf("go.env line %q is not NAME=VALUE", line)
		}

		s.env = append(s.env, line)
	}

	return s, nil
}

// section returns the text between the comments "NAME >>>" and "<<< NAME".
func section(content []byte, name string) (string, error) {
	var out strings.Builder
	inside := false

	for line := range strings.Lines(string(content)) {
		text, isComment := strings.CutPrefix(strings.TrimRight(line, "\r\n"), "//")
		marker := strings.TrimSpace(text)

		switch {
		case !inside:
			inside = isComment && marker == name+" >>>"
		case !isComment:
			return "", fmt.Errorf("section %s has a line without //: %q", name, text)
		case marker == "<<< "+name:
			return out.String(), nil
		default:
			text = strings.TrimPrefix(text, " ")
			text = strings.TrimPrefix(text, ":")
			out.WriteString(text + "\n")
		}
	}

	if inside {
		return "", fmt.Errorf("section %s has no closing \"// <<< %s\"", name, name)
	}

	return "", nil
}

// key identifies a binary by everything that changes it, so an edited, moved or restored script
// never runs an old build.
func (s *script) key(goTool string) (string, error) {
	goTool, err := filepath.EvalSymlinks(goTool)
	if err != nil {
		return "", err
	}

	info, err := os.Stat(goTool)
	if err != nil {
		return "", err
	}

	hash := sha256.New()
	fmt.Fprintf(hash, "%q %q %d %d %s/%s\n", s.path, goTool, info.Size(), info.ModTime().UnixNano(), runtime.GOOS, runtime.GOARCH)

	for _, name := range []string{"GOEXPERIMENT", "GOFLAGS", "GOTOOLCHAIN"} {
		fmt.Fprintf(hash, "%q\n", os.Getenv(name))
	}

	hash.Write(s.content)

	return fmt.Sprintf("%x", hash.Sum(nil)), nil
}

// build compiles in a private directory and renames the result, so parallel runs do not collide.
func (s *script) build(goTool, cache, binary string) error {
	if err := os.MkdirAll(cache, 0o700); err != nil {
		return err
	}

	dir, err := os.MkdirTemp(cache, buildPrefix)
	if err != nil {
		return err
	}
	defer os.RemoveAll(dir)

	// The line directive makes compiler errors and panics name the script.
	source := fmt.Appendf(nil, "//line %s:1\n%s", s.path, s.content)
	if err := os.WriteFile(filepath.Join(dir, "main.go"), source, 0o600); err != nil {
		return err
	}

	args := []string{"build", "-trimpath", "-o", "script"}

	if s.mod == "" {
		if out, err := s.command(goTool, dir, "mod", "init", "script").CombinedOutput(); err != nil {
			return fmt.Errorf("go mod init failed: %w\n%s", err, out)
		}
	} else if err := os.WriteFile(filepath.Join(dir, "go.mod"), []byte(s.mod), 0o600); err != nil {
		return err
	}

	if s.sum != "" {
		if err := os.WriteFile(filepath.Join(dir, "go.sum"), []byte(s.sum), 0o600); err != nil {
			return err
		}
	} else if s.mod != "" {
		args = append(args, "-mod=mod")
	}

	// Standard output belongs to the script.
	cmd := s.command(goTool, dir, append(args, "main.go")...)
	cmd.Stdout = os.Stderr
	cmd.Stderr = os.Stderr

	if err := cmd.Run(); err != nil {
		return fmt.Errorf("cannot compile %s: %w", s.path, err)
	}

	return os.Rename(filepath.Join(dir, "script"), binary)
}

func (s *script) command(goTool, dir string, args ...string) *exec.Cmd {
	cmd := exec.Command(goTool, args...)
	cmd.Dir = dir
	cmd.Env = append(os.Environ(), "CGO_ENABLED=0")
	cmd.Env = append(cmd.Env, s.env...)
	cmd.Env = append(cmd.Env, "GOOS="+runtime.GOOS, "GOARCH="+runtime.GOARCH, "GOWORK=off", "PWD="+dir)

	return cmd
}

// clean is best effort: a file that stays behind is removed after a later build.
func clean(cache string, now time.Time) {
	entries, err := os.ReadDir(cache)
	if err != nil {
		return
	}

	for _, entry := range entries {
		info, err := entry.Info()
		if err != nil {
			continue
		}

		limit := unusedLimit
		if strings.HasPrefix(entry.Name(), buildPrefix) {
			limit = buildLimit
		}

		if now.Sub(info.ModTime()) > limit {
			os.RemoveAll(filepath.Join(cache, entry.Name()))
		}
	}
}

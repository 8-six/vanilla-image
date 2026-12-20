package main

import (
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"time"
)

type builder struct {
	goTool string
	cache  string
}

const (
	unusedLimit = 30 * 24 * time.Hour
	buildLimit  = 24 * time.Hour
	buildPrefix = "build-"

	cacheMode  = 0o700
	sourceMode = 0o600
)

func newBuilder() (*builder, error) {
	goTool, err := exec.LookPath("go")
	if err != nil {
		return nil, fmt.Errorf("install Go or add it to PATH: %w", err)
	}

	cache, err := os.UserCacheDir()
	if err != nil {
		return nil, err
	}

	return &builder{
		goTool: goTool,
		cache:  filepath.Join(cache, "gorun"),
	}, nil
}

func (b *builder) binary(s *script, now time.Time) (string, error) {
	key, err := b.key(s)
	if err != nil {
		return "", err
	}

	binary := filepath.Join(b.cache, key)

	// The modification time records the last use, because noatime mounts keep no access time.
	err = os.Chtimes(binary, now, now)
	if err == nil {
		return binary, nil
	}

	err = b.build(s, binary)
	if err != nil {
		return "", err
	}

	b.clean(now)

	return binary, nil
}

// key covers everything that changes a build, so an edited, moved or restored script never runs an old one.
func (b *builder) key(s *script) (string, error) {
	goTool, err := filepath.EvalSymlinks(b.goTool)
	if err != nil {
		return "", err
	}

	info, err := os.Stat(goTool)
	if err != nil {
		return "", err
	}

	identity := fmt.Sprintf("%q\n", []string{
		s.path,
		goTool,
		info.ModTime().UTC().String(),
		runtime.GOOS,
		runtime.GOARCH,
		os.Getenv("GOEXPERIMENT"),
		os.Getenv("GOFLAGS"),
		os.Getenv("GOTOOLCHAIN"),
	})
	sum := sha256.Sum256(slices.Concat([]byte(identity), s.content))

	return hex.EncodeToString(sum[:]), nil
}

func (b *builder) build(s *script, binary string) error {
	err := os.MkdirAll(b.cache, cacheMode)
	if err != nil {
		return err
	}

	dir, err := os.MkdirTemp(b.cache, buildPrefix)
	if err != nil {
		return err
	}
	defer func() { _ = os.RemoveAll(dir) }()

	err = b.writeSources(s, dir)
	if err != nil {
		return err
	}

	args := []string{"build", "-trimpath", "-o", "script"}

	// Without an embedded go.sum, go has to create one.
	if s.mod != "" && s.sum == "" {
		args = append(args, "-mod=mod")
	}

	// Standard output belongs to the script.
	cmd := b.command(s, dir, append(args, "main.go")...)
	cmd.Stdout = os.Stderr
	cmd.Stderr = os.Stderr

	err = cmd.Run()
	if err != nil {
		return fmt.Errorf("compile %s: %w", s.path, err)
	}

	return os.Rename(filepath.Join(dir, "script"), binary)
}

func (b *builder) writeSources(s *script, dir string) error {
	// The line directive makes compiler errors and panics name the script.
	source := fmt.Appendf(nil, "//line %s:1\n%s", s.path, s.content)

	err := os.WriteFile(filepath.Join(dir, "main.go"), source, sourceMode)
	if err != nil {
		return err
	}

	if s.sum != "" {
		err = os.WriteFile(filepath.Join(dir, "go.sum"), []byte(s.sum), sourceMode)
		if err != nil {
			return err
		}
	}

	if s.mod != "" {
		return os.WriteFile(filepath.Join(dir, "go.mod"), []byte(s.mod), sourceMode)
	}

	out, err := b.command(s, dir, "mod", "init", "script").CombinedOutput()
	if err != nil {
		return fmt.Errorf("go mod init: %w\n%s", err, out)
	}

	return nil
}

func (b *builder) command(s *script, dir string, args ...string) *exec.Cmd {
	defaults := []string{"CGO_ENABLED=0"}
	required := []string{
		"GOOS=" + runtime.GOOS,
		"GOARCH=" + runtime.GOARCH,
		"GOWORK=off",
		"PWD=" + dir,
	}

	cmd := exec.Command(b.goTool, args...) //nolint:noctx // Ctrl+C reaches go through the process group
	cmd.Dir = dir
	cmd.Env = slices.Concat(os.Environ(), defaults, s.env, required)

	return cmd
}

// clean ignores errors, because the next build tries again.
func (b *builder) clean(now time.Time) {
	entries, err := os.ReadDir(b.cache)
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

		age := now.Sub(info.ModTime())

		if age > limit {
			_ = os.RemoveAll(filepath.Join(b.cache, entry.Name()))
		}
	}
}

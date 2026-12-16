package main

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"syscall"
)

type script struct {
	path    string
	content []byte
	mod     string
	sum     string
	env     []string
}

var (
	errDirectory   = errors.New("is a directory; use go run or go install for packages")
	errEnvironment = errors.New("go.env line is not NAME=VALUE")
	errNotComment  = errors.New("line inside a section does not start with //")
	errUnclosed    = errors.New("section has no closing line")
)

func loadScript(path string) (*script, error) {
	path, err := filepath.Abs(path)
	if err != nil {
		return nil, err
	}

	content, err := os.ReadFile(path)
	if errors.Is(err, syscall.EISDIR) {
		return nil, fmt.Errorf("%s: %w", path, errDirectory)
	}

	if err != nil {
		return nil, err
	}

	if bytes.HasPrefix(content, []byte("#!")) {
		copy(content, "//")
	}

	mod, modErr := section(content, "go.mod")
	sum, sumErr := section(content, "go.sum")
	env, envErr := environment(content)

	err = errors.Join(modErr, sumErr, envErr)
	if err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}

	return &script{
		path:    path,
		content: content,
		mod:     mod,
		sum:     sum,
		env:     env,
	}, nil
}

func environment(content []byte) ([]string, error) {
	text, err := section(content, "go.env")
	if err != nil {
		return nil, err
	}

	var env []string

	for line := range strings.Lines(text) {
		line = strings.TrimSpace(line)

		if line == "" {
			continue
		}

		if !strings.Contains(line, "=") {
			return nil, fmt.Errorf("%w: %q", errEnvironment, line)
		}

		env = append(env, line)
	}

	return env, nil
}

// section returns the text between the comments "NAME >>>" and "<<< NAME".
func section(content []byte, name string) (string, error) {
	opening := name + " >>>"
	closing := "<<< " + name

	var lines []string

	inside := false

	for line := range strings.Lines(string(content)) {
		line = strings.TrimRight(line, "\r\n")
		text, isComment := strings.CutPrefix(line, "//")
		marker := strings.TrimSpace(text)

		switch {
		case !inside:
			inside = isComment && marker == opening

		case !isComment:
			return "", fmt.Errorf("%s: %w: %q", name, errNotComment, line)

		case marker == closing:
			return strings.Join(lines, ""), nil

		default:
			text = strings.TrimPrefix(text, " ")
			text = strings.TrimPrefix(text, ":")
			lines = append(lines, text+"\n")
		}
	}

	if inside {
		return "", fmt.Errorf("%w: // %s", errUnclosed, closing)
	}

	return "", nil
}

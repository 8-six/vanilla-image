package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"strings"
	"time"
)

const requestTimeout = 2 * time.Minute

var errStatus = errors.New("unexpected HTTP status")

// remote is what the checks need from the network, so that tests can replace it.
type remote struct {
	get  func(ctx context.Context, url string) ([]byte, error)
	tags func(ctx context.Context, repo string) ([]string, error)
}

func newRemote() remote { return remote{get: httpGet, tags: gitTags} }

func httpGet(ctx context.Context, url string) ([]byte, error) {
	ctx, cancel := context.WithTimeout(ctx, requestTimeout)
	defer cancel()

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, http.NoBody)
	if err != nil {
		return nil, fmt.Errorf("request %s: %w", url, err)
	}

	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return nil, fmt.Errorf("download: %w", err)
	}

	defer func() { _ = resp.Body.Close() }()

	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("download %s: %w %s", url, errStatus, resp.Status)
	}

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, fmt.Errorf("download %s: %w", url, err)
	}

	return body, nil
}

// gitTags reads the tags over git, because the GitHub API limits anonymous requests.
func gitTags(ctx context.Context, repo string) ([]string, error) {
	ctx, cancel := context.WithTimeout(ctx, requestTimeout)
	defer cancel()

	url := "https://github.com/" + repo

	cmd := exec.CommandContext(ctx, "git", "ls-remote", "--tags", "--refs", url)
	// GitHub asks for a login when a repository does not exist.
	cmd.Env = append(os.Environ(), "GIT_TERMINAL_PROMPT=0")

	out, err := cmd.Output()
	if err != nil {
		return nil, fmt.Errorf("list the tags of %s: %w", url, err)
	}

	var tags []string

	for line := range strings.Lines(string(out)) {
		_, tag, found := strings.Cut(strings.TrimSpace(line), "refs/tags/")
		if found {
			tags = append(tags, tag)
		}
	}

	return tags, nil
}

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

type remote struct {
	get    func(ctx context.Context, url string) ([]byte, error)
	tags   func(ctx context.Context, repo string) ([]string, error)
	commit func(ctx context.Context, repo, tag string) (string, error)
	head   func(ctx context.Context, repo, branch string) (string, error)
}

type gitRef struct{ hash, name string }

func newRemote() remote { return remote{get: httpGet, tags: gitTags, commit: gitCommit, head: gitHead} }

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

func gitTags(ctx context.Context, repo string) ([]string, error) {
	refs, err := gitRefs(ctx, repo, "refs/tags/*")
	if err != nil {
		return nil, err
	}

	var tags []string

	for _, ref := range refs {
		if !strings.HasSuffix(ref.name, "^{}") {
			tags = append(tags, strings.TrimPrefix(ref.name, "refs/tags/"))
		}
	}

	return tags, nil
}

func gitCommit(ctx context.Context, repo, tag string) (string, error) {
	name := "refs/tags/" + tag

	refs, err := gitRefs(ctx, repo, name, name+"^{}")
	if err != nil {
		return "", err
	}

	if len(refs) == 0 {
		return "", fmt.Errorf("read the commit of %s %s: %w", repo, tag, errNotFound)
	}

	return refs[len(refs)-1].hash, nil
}

func gitHead(ctx context.Context, repo, branch string) (string, error) {
	refs, err := gitRefs(ctx, repo, "refs/heads/"+branch)
	if err != nil {
		return "", err
	}

	if len(refs) == 0 {
		return "", fmt.Errorf("read the latest commit of %s %s: %w", repo, branch, errNotFound)
	}

	return refs[0].hash, nil
}

func gitRefs(ctx context.Context, repo string, patterns ...string) ([]gitRef, error) {
	ctx, cancel := context.WithTimeout(ctx, requestTimeout)
	defer cancel()

	url := "https://github.com/" + repo

	cmd := exec.CommandContext(ctx, "git", append([]string{"ls-remote", url}, patterns...)...)
	cmd.Env = append(os.Environ(), "GIT_TERMINAL_PROMPT=0")

	out, err := cmd.Output()
	if err != nil {
		return nil, fmt.Errorf("list the tags of %s: %w", url, err)
	}

	var refs []gitRef

	for line := range strings.Lines(string(out)) {
		hash, name, found := strings.Cut(strings.TrimSpace(line), "\t")
		if found {
			refs = append(refs, gitRef{hash, name})
		}
	}

	return refs, nil
}

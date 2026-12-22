package main

import (
	"errors"
	"net/http"
	"net/http/httptest"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

func TestHTTPGet_ReturnsBody(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte("content"))
	}))
	defer server.Close()

	body, err := httpGet(t.Context(), server.URL)
	if err != nil || string(body) != "content" {
		t.Errorf("httpGet = %q, %v", body, err)
	}
}

// An error page must never become the content behind a new checksum.
func TestHTTPGet_RejectsErrorStatus(t *testing.T) {
	server := httptest.NewServer(http.NotFoundHandler())
	defer server.Close()

	body, err := httpGet(t.Context(), server.URL)
	if !errors.Is(err, errStatus) || body != nil {
		t.Errorf("httpGet = %q, %v, want errStatus", body, err)
	}
}

// redirectGitHub makes git read https://github.com/ from a local directory, which it returns.
func redirectGitHub(t *testing.T) string {
	t.Helper()

	root := t.TempDir()
	t.Setenv("GIT_CONFIG_GLOBAL", "/dev/null")
	t.Setenv("GIT_CONFIG_NOSYSTEM", "1")
	t.Setenv("GIT_CONFIG_COUNT", "1")
	t.Setenv("GIT_CONFIG_KEY_0", "url."+root+"/.insteadOf")
	t.Setenv("GIT_CONFIG_VALUE_0", "https://github.com/")

	return root
}

func TestGitTags_ListsTagsAndCommits(t *testing.T) {
	repo := filepath.Join(redirectGitHub(t), "o", "theme")
	identity := []string{"-C", repo, "-c", "user.name=test", "-c", "user.email=test@example.org"}

	for _, args := range [][]string{
		{"init", "-q", repo},
		append(slices.Clone(identity), "commit", "-q", "--allow-empty", "-m", "first"),
		append(slices.Clone(identity), "tag", "v1.0"),
		append(slices.Clone(identity), "tag", "-a", "-m", "annotated", "v1.1"),
	} {
		out, err := exec.CommandContext(t.Context(), "git", args...).CombinedOutput()
		if err != nil {
			t.Fatalf("git %v: %v\n%s", args, err, out)
		}
	}

	tags, err := gitTags(t.Context(), "o/theme")
	if err != nil || !slices.Equal(tags, []string{"v1.0", "v1.1"}) {
		t.Errorf("gitTags = %q, %v", tags, err)
	}

	head, err := exec.CommandContext(t.Context(), "git", "-C", repo, "rev-parse", "HEAD").Output()
	if err != nil {
		t.Fatal(err)
	}

	// An action pinned to the hash of an annotated tag does not resolve to a commit.
	for _, tag := range tags {
		hash, err := gitCommit(t.Context(), "o/theme", tag)
		if err != nil || hash != strings.TrimSpace(string(head)) {
			t.Errorf("gitCommit(%s) = %q, %v, want %s", tag, hash, err, head)
		}
	}

	_, err = gitCommit(t.Context(), "o/theme", "v9")
	if !errors.Is(err, errNotFound) {
		t.Errorf("gitCommit(v9) error = %v, want errNotFound", err)
	}
}

func TestGitTags_ReportsMissingRepository(t *testing.T) {
	redirectGitHub(t)

	tags, err := gitTags(t.Context(), "o/missing")
	if err == nil {
		t.Errorf("gitTags = %q, want an error", tags)
	}
}

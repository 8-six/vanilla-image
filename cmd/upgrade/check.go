package main

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"regexp"
	"slices"
	"strings"
)

const (
	snapshotURL = "https://repo3.vanillaos.org/"
	goURL       = "https://go.dev/VERSION?m=text"
	dprintURL   = "https://plugins.dprint.dev/info.json"
	vibRepo     = "Vanilla-OS/Vib"
)

var (
	errNotFound = errors.New("no version found")

	// The sed command of the module has the snapshot of the base first and the pinned one second.
	snapshotPin  = regexp.MustCompile(`#repo3\.vanillaos\.org/(\d{8}T\d{6}Z)#'`)
	snapshotLine = regexp.MustCompile(`(?m)^\d{8}T\d{6}Z$`)
	sourcePin    = regexp.MustCompile(`url: (\S+)\n\s+checksum: ([0-9a-f]{64})`)
	releaseURL   = regexp.MustCompile(`^https://github\.com/([^/]+/[^/]+)/releases/download/([^/]+)/`)
	actionPin    = regexp.MustCompile(`(?m)uses: ([\w.-]+/[\w.-]+)@(v[\d.]+)$`)
	vibPin       = regexp.MustCompile(`vibversion: ([\d.]+)`)
	goPin        = regexp.MustCompile(`library/golang:(\d+\.\d+)`)
	goRelease    = regexp.MustCompile(`^go(\d+\.\d+)`)
	dprintPin    = regexp.MustCompile(`(https://plugins\.dprint\.dev/[\w./-]*?-)(v?[\d.]+)\.wasm`)
)

type dprintPlugin struct {
	URL string `json:"url"`
}

type check func(ctx context.Context, r remote, text string) ([]update, error)

func findUpdates(ctx context.Context, r remote, f files) ([]update, error) {
	checks := []check{checkSnapshot, checkSources, checkVib, checkGo, checkActions, checkDprint}
	errs := make([]error, 0, len(checks))
	text := f.text()

	var updates []update

	for _, find := range checks {
		found, err := find(ctx, r, text)
		updates = append(updates, found...)
		errs = append(errs, err)
	}

	return updates, errors.Join(errs...)
}

func checkSnapshot(ctx context.Context, r remote, text string) ([]update, error) {
	pin := snapshotPin.FindStringSubmatch(text)
	if pin == nil {
		return nil, nil
	}

	listing, err := r.get(ctx, snapshotURL)
	if err != nil {
		return nil, err
	}

	snapshots := snapshotLine.FindAllString(string(listing), -1)
	if len(snapshots) == 0 {
		return nil, fmt.Errorf("read %s: %w", snapshotURL, errNotFound)
	}

	// The names are timestamps, so the greatest one is the newest.
	latest := slices.Max(snapshots)
	if latest <= pin[1] {
		return nil, nil
	}

	return []update{{
		name: "Debian snapshot", from: pin[1], to: latest,
		note:  "Changes the version of most Debian packages. Test the image in a VM.",
		edits: []edit{{pin[0], strings.Replace(pin[0], pin[1], latest, 1)}},
	}}, nil
}

// checkSources covers the sources of the modules that have a checksum.
func checkSources(ctx context.Context, r remote, text string) ([]update, error) {
	var (
		updates []update
		errs    []error
	)

	for _, pin := range sourcePin.FindAllStringSubmatch(text, -1) {
		u, err := checkSource(ctx, r, pin[0], pin[1], pin[2])
		if err != nil {
			errs = append(errs, err)
		} else if u.name != "" {
			updates = append(updates, u)
		}
	}

	return updates, errors.Join(errs...)
}

// checkSource returns an empty update when the source did not change.
func checkSource(ctx context.Context, r remote, block, url, checksum string) (update, error) {
	u := update{
		name: url, from: checksum,
		note: "Same URL, new content. For a signing key, compare the fingerprint with the publisher.",
	}
	newURL := url

	if release := releaseURL.FindStringSubmatch(url); release != nil {
		repo, tag := release[1], release[2]

		tags, err := r.tags(ctx, repo)
		if err != nil {
			return update{}, err
		}

		latest := newest(tag, tags)
		if latest != tag {
			u = update{name: repo, from: tag, to: latest, note: "https://github.com/" + repo + "/releases"}
			newURL = strings.ReplaceAll(url, strings.TrimPrefix(tag, "v"), strings.TrimPrefix(latest, "v"))
		}
	}

	content, err := r.get(ctx, newURL)
	if err != nil {
		return update{}, err
	}

	sum := sha256.Sum256(content)

	newChecksum := hex.EncodeToString(sum[:])
	if newChecksum == checksum && newURL == url {
		return update{}, nil
	}

	if u.to == "" {
		u.to = newChecksum
	}

	u.edits = []edit{{block, strings.NewReplacer(url, newURL, checksum, newChecksum).Replace(block)}}

	return u, nil
}

func checkVib(ctx context.Context, r remote, text string) ([]update, error) {
	pin := vibPin.FindStringSubmatch(text)
	if pin == nil {
		return nil, nil
	}

	tags, err := r.tags(ctx, vibRepo)
	if err != nil {
		return nil, err
	}

	latest := strings.TrimPrefix(newestSameShape(pin[1], tags), "v")
	if latest == pin[1] {
		return nil, nil
	}

	return []update{{
		name: "Vib", from: pin[1], to: latest,
		note:  "Delete plugins/ and the installed vib, so that just build downloads the new ones.",
		edits: []edit{{pin[0], "vibversion: " + latest}},
	}}, nil
}

func checkGo(ctx context.Context, r remote, text string) ([]update, error) {
	pin := goPin.FindStringSubmatch(text)
	if pin == nil {
		return nil, nil
	}

	body, err := r.get(ctx, goURL)
	if err != nil {
		return nil, err
	}

	release := goRelease.FindStringSubmatch(string(body))
	if release == nil {
		return nil, fmt.Errorf("read %s: %w", goURL, errNotFound)
	}

	latest := newestSameShape(pin[1], release[1:])
	if latest == pin[1] {
		return nil, nil
	}

	return []update{{
		name: "Go", from: pin[1], to: latest, note: "https://go.dev/doc/go" + latest,
		edits: []edit{
			{pin[0], "library/golang:" + latest},
			{`go = "` + pin[1] + `"`, `go = "` + latest + `"`},
		},
	}}, nil
}

func checkActions(ctx context.Context, r remote, text string) ([]update, error) {
	var (
		updates []update
		errs    []error
	)

	seen := map[string]bool{}

	for _, pin := range actionPin.FindAllStringSubmatch(text, -1) {
		use, repo, tag := pin[0], pin[1], pin[2]
		if seen[use] {
			continue
		}

		seen[use] = true

		tags, err := r.tags(ctx, repo)
		if err != nil {
			errs = append(errs, err)

			continue
		}

		latest := newestSameShape(tag, tags)
		if latest == tag {
			continue
		}

		updates = append(updates, update{
			name: repo, from: tag, to: latest, note: "https://github.com/" + repo + "/releases",
			edits: []edit{{use + "\n", "uses: " + repo + "@" + latest + "\n"}},
		})
	}

	return updates, errors.Join(errs...)
}

func checkDprint(ctx context.Context, r remote, text string) ([]update, error) {
	pins := dprintPin.FindAllStringSubmatch(text, -1)
	if len(pins) == 0 {
		return nil, nil
	}

	body, err := r.get(ctx, dprintURL)
	if err != nil {
		return nil, err
	}

	var info struct {
		Latest []dprintPlugin `json:"latest"`
	}

	err = json.Unmarshal(body, &info)
	if err != nil {
		return nil, fmt.Errorf("read %s: %w", dprintURL, err)
	}

	var updates []update

	for _, pin := range pins {
		for _, plugin := range info.Latest {
			next := dprintPin.FindStringSubmatch(plugin.URL)
			if next == nil || next[1] != pin[1] || newestSameShape(pin[2], next[2:]) == pin[2] {
				continue
			}

			updates = append(updates, update{
				name: strings.TrimSuffix(pin[1], "-"), from: pin[2], to: next[2], note: "Run dprint fmt afterwards.",
				edits: []edit{{pin[0], plugin.URL}},
			})
		}
	}

	return updates, nil
}

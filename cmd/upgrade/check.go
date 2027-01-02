package main

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"regexp"
	"strings"
)

const (
	npmURL  = "https://registry.npmjs.org/"
	vibRepo = "Vanilla-OS/Vib"
)

var (
	errNotFound = errors.New("no version found")

	sourcePin  = regexp.MustCompile(`url: (\S+)\n\s+checksum: ([0-9a-f]{64})`)
	releaseURL = regexp.MustCompile(`^https://github\.com/([^/]+/[^/]+)/releases/download/([^/]+)/`)
	commitPin  = regexp.MustCompile(`url: https://github\.com/(\S+?)\.git\n\s+branch: (\S+)\n\s+commit: ([0-9a-f]{40})`)
	actionPin  = regexp.MustCompile(`(?m)uses: ([\w.-]+/[\w.-]+)@([0-9a-f]{40}) # (v[\d.]+)$`)
	vibPin     = regexp.MustCompile(`vibversion: ([\d.]+)`)
	vibFile    = regexp.MustCompile(`(?m)^([0-9a-f]{64})  (\S+)$`)
	dprintPin  = regexp.MustCompile(`"npm:((?:@[\w.-]+/)?[\w.-]+)@([\d.]+)"`)
)

type check func(ctx context.Context, r remote, text string) ([]update, error)

func findUpdates(ctx context.Context, r remote, f files) ([]update, error) {
	checks := []check{checkSources, checkCommits, checkVib, checkActions, checkDprint}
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

func sha256Hex(content []byte) string {
	sum := sha256.Sum256(content)

	return hex.EncodeToString(sum[:])
}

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

	newChecksum := sha256Hex(content)
	if newChecksum == checksum && newURL == url {
		return update{}, nil
	}

	if u.to == "" {
		u.to = newChecksum
	}

	u.edits = []edit{{block, strings.NewReplacer(url, newURL, checksum, newChecksum).Replace(block)}}

	return u, nil
}

func checkCommits(ctx context.Context, r remote, text string) ([]update, error) {
	var (
		updates []update
		errs    []error
	)

	for _, pin := range commitPin.FindAllStringSubmatch(text, -1) {
		repo, branch, commit := pin[1], pin[2], pin[3]

		latest, err := r.head(ctx, repo, branch)
		if err != nil {
			errs = append(errs, err)

			continue
		}

		if latest == commit {
			continue
		}

		updates = append(updates, update{
			name: repo, from: commit, to: latest,
			note:  "https://github.com/" + repo + "/compare/" + commit + "..." + latest,
			edits: []edit{{pin[0], strings.ReplaceAll(pin[0], commit, latest)}},
		})
	}

	return updates, errors.Join(errs...)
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

	edits := []edit{{pin[0], "vibversion: " + latest}}

	for _, file := range vibFile.FindAllStringSubmatch(text, -1) {
		content, err := r.get(ctx, "https://github.com/"+vibRepo+"/releases/download/v"+latest+"/"+file[2])
		if err != nil {
			return nil, err
		}

		edits = append(edits, edit{file[1], sha256Hex(content)})
	}

	return []update{{name: "Vib", from: pin[1], to: latest, edits: edits}}, nil
}

func checkActions(ctx context.Context, r remote, text string) ([]update, error) {
	var (
		updates []update
		errs    []error
	)

	seen := map[string]bool{}

	for _, pin := range actionPin.FindAllStringSubmatch(text, -1) {
		use, repo, tag := pin[0], pin[1], pin[3]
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

		commit, err := r.commit(ctx, repo, latest)
		if err != nil {
			errs = append(errs, err)

			continue
		}

		updates = append(updates, update{
			name: repo, from: tag, to: latest, note: "https://github.com/" + repo + "/releases",
			edits: []edit{{use + "\n", "uses: " + repo + "@" + commit + " # " + latest + "\n"}},
		})
	}

	return updates, errors.Join(errs...)
}

func checkDprint(ctx context.Context, r remote, text string) ([]update, error) {
	var (
		updates []update
		errs    []error
	)

	for _, pin := range dprintPin.FindAllStringSubmatch(text, -1) {
		name, version := pin[1], pin[2]

		latest, err := npmVersion(ctx, r, name)
		if err != nil {
			errs = append(errs, err)

			continue
		}

		if newestSameShape(version, []string{latest}) == version {
			continue
		}

		updates = append(updates, update{
			name: name, from: version, to: latest, note: "Run dprint fmt afterwards.",
			edits: []edit{{pin[0], `"npm:` + name + "@" + latest + `"`}},
		})
	}

	return updates, errors.Join(errs...)
}

func npmVersion(ctx context.Context, r remote, name string) (string, error) {
	url := npmURL + name + "/latest"

	body, err := r.get(ctx, url)
	if err != nil {
		return "", err
	}

	var release struct {
		Version string `json:"version"`
	}

	err = json.Unmarshal(body, &release)
	if err != nil {
		return "", fmt.Errorf("read %s: %w", url, err)
	}

	if release.Version == "" {
		return "", fmt.Errorf("read %s: %w", url, errNotFound)
	}

	return release.Version, nil
}

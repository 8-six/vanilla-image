package main

import (
	"slices"
	"strconv"
	"strings"
)

// parseVersion reads v1.2.3 or 1.2.3. It rejects pre-releases and every other tag.
func parseVersion(s string) ([]int, bool) {
	var version []int

	for part := range strings.SplitSeq(strings.TrimPrefix(s, "v"), ".") {
		n, err := strconv.Atoi(part)
		if err != nil {
			return nil, false
		}

		version = append(version, n)
	}

	return version, true
}

// newest returns the highest tag above current, or current.
func newest(current string, tags []string) string {
	best := current

	version, ok := parseVersion(current)
	if !ok {
		return current
	}

	for _, tag := range tags {
		candidate, ok := parseVersion(tag)
		if ok && slices.Compare(candidate, version) > 0 {
			best, version = tag, candidate
		}
	}

	return best
}

// newestSameShape only accepts as many numbers as current has: v4 can become v5 but not v5.1.0.
func newestSameShape(current string, tags []string) string {
	dots := strings.Count(current, ".")

	return newest(current, slices.DeleteFunc(slices.Clone(tags), func(tag string) bool {
		return strings.Count(tag, ".") != dots
	}))
}

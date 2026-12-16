package main

import "testing"

func TestNewest_PicksHighestRelease(t *testing.T) {
	for name, test := range map[string]struct {
		current string
		tags    []string
		want    string
	}{
		"compares numbers, not text": {"v6.9", []string{"v6.10", "v6.2"}, "v6.10"},
		"accepts another shape":      {"v6.5", []string{"v6.5.1"}, "v6.5.1"},
		"skips pre-releases":         {"v1.0.0", []string{"v2.0.0-rc1", "nightly"}, "v1.0.0"},
		"never goes back":            {"v3", []string{"v1", "v2"}, "v3"},
		"leaves other names alone":   {"latest", []string{"v9"}, "latest"},
	} {
		t.Run(name, func(t *testing.T) {
			got := newest(test.current, test.tags)
			if got != test.want {
				t.Errorf("newest = %q, want %q", got, test.want)
			}
		})
	}
}

func TestNewestSameShape_KeepsShape(t *testing.T) {
	got := newestSameShape("v4", []string{"v5", "v5.1.0", "v6.0.0"})
	if got != "v5" {
		t.Errorf("newestSameShape = %q, want v5", got)
	}
}

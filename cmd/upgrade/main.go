// Upgrade looks for newer versions of what this repository pins and asks before it changes each one.
//
// Usage:
//
//	go run ./cmd/upgrade
//
// Run it from the root of the repository. It only edits files; it never commits or builds.
package main

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"strings"
)

var errIncomplete = errors.New("some checks failed, see the messages above")

func main() {
	err := run(context.Background(), newRemote(), os.Stdin, os.Stdout)
	if err != nil {
		_, _ = fmt.Fprintln(os.Stderr, "upgrade:", err)

		os.Exit(1)
	}
}

// run continues after a failed check, so that one unreachable site does not hide the other updates.
func run(ctx context.Context, r remote, in io.Reader, out io.Writer) error {
	files, err := loadFiles()
	if err != nil {
		return err
	}

	updates, err := findUpdates(ctx, r, files)
	failed := err != nil

	if failed {
		_, _ = fmt.Fprintf(out, "%v\n\n", err)
	}

	answers := bufio.NewScanner(in)
	applied := 0

	for _, u := range updates {
		if !confirm(answers, out, u) {
			continue
		}

		err = u.apply(files)
		if err != nil {
			return err
		}

		applied++
	}

	_, _ = fmt.Fprintf(out, "%d of %d updates applied\n", applied, len(updates))

	if applied > 0 {
		_, _ = fmt.Fprintln(out, "Review them with git diff, then run just build")
	}

	if failed {
		return errIncomplete
	}

	return nil
}

// confirm treats everything except y and yes as a no, including the end of the input.
func confirm(answers *bufio.Scanner, out io.Writer, u update) bool {
	_, _ = fmt.Fprintf(out, "%s: %s -> %s\n", u.name, u.from, u.to)

	if u.note != "" {
		_, _ = fmt.Fprintf(out, "  %s\n", u.note)
	}

	_, _ = fmt.Fprint(out, "  Apply? [y/N] ")

	answer := ""
	if answers.Scan() {
		answer = strings.ToLower(strings.TrimSpace(answers.Text()))
	}

	_, _ = fmt.Fprint(out, "\n")

	return answer == "y" || answer == "yes"
}

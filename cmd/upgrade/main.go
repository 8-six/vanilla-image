// Command upgrade finds newer pinned versions in the recipes, workflows and tool configs,
// and applies the ones that the user confirms.
//
// Usage:
//
//	upgrade [-snapshot] [repository directory]
//
// With -snapshot, it moves to the newest Debian snapshot without asking and checks nothing else.
package main

import (
	"bufio"
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"strings"
)

var (
	errIncomplete = errors.New("some checks failed, see the messages above")
	errUsage      = errors.New("usage: upgrade [-snapshot] [repository directory]")
)

func main() {
	snapshot := flag.Bool("snapshot", false, "move to the newest Debian snapshot without asking")

	flag.Parse()

	err := chdir(flag.Args())

	switch {
	case err != nil:
	case *snapshot:
		err = runSnapshot(context.Background(), newRemote(), os.Stdout)
	default:
		err = run(context.Background(), newRemote(), os.Stdin, os.Stdout)
	}

	if err != nil {
		_, _ = fmt.Fprintln(os.Stderr, "upgrade:", err)

		os.Exit(1)
	}
}

func chdir(args []string) error {
	switch len(args) {
	case 0:
		return nil
	case 1:
		err := os.Chdir(args[0])
		if err != nil {
			return fmt.Errorf("open the repository: %w", err)
		}

		return nil
	default:
		return errUsage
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

func runSnapshot(ctx context.Context, r remote, out io.Writer) error {
	files, err := loadFiles()
	if err != nil {
		return err
	}

	updates, err := checkSnapshot(ctx, r, files.text())
	if err != nil {
		return err
	}

	for _, u := range updates {
		err = u.apply(files)
		if err != nil {
			return err
		}

		_, _ = fmt.Fprintf(out, "%s: %s -> %s\n", u.name, u.from, u.to)
	}

	return nil
}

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

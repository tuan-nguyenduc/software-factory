// Command __NAME__ is ...
package main

import (
	"flag"
	"fmt"
	"io"
	"os"
)

// Set by the linker; see LDFLAGS in the Makefile.
var (
	version = "dev"
	commit  = "none"
	date    = "unknown"
)

func main() {
	if err := run(os.Args[1:], os.Stdout); err != nil {
		fmt.Fprintln(os.Stderr, "__NAME__:", err)
		os.Exit(1)
	}
}

// run holds the real work so a test can drive it without starting a process.
func run(args []string, out io.Writer) error {
	fs := flag.NewFlagSet("__NAME__", flag.ContinueOnError)
	fs.SetOutput(out)
	showVersion := fs.Bool("version", false, "print the version and exit")
	if err := fs.Parse(args); err != nil {
		return err
	}

	if *showVersion {
		_, err := fmt.Fprintf(out, "__NAME__ %s (%s, built %s)\n", version, commit, date)
		return err
	}

	_, err := fmt.Fprintln(out, "hello from __NAME__")
	return err
}

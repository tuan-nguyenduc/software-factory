# factory

Golden paths for my personal projects: one scaffold command, and CI that lives
in one place instead of drifting across every repo.

## Scaffold a project

```sh
./new go-cli mytool          # -> ../mytool
./new astro-site mysite      # -> ../mysite
./new go-cli mytool ~/tmp/x  # explicit destination
```

It copies the template, substitutes the name and owner, runs `git init` and
makes the first commit. Then it prints the `gh repo create` line; creating the
GitHub repo stays a decision you make, not a side effect of scaffolding.

Owner defaults to `tuan-nguyenduc`; override with `FACTORY_OWNER`.

## Templates

| Template | What you get |
|---|---|
| `go-cli` | stdlib CLI with a `-version` flag, tests, Makefile, golangci, goreleaser, CI + release |
| `astro-site` | Astro site, `astro check` in the build, html-validate, CI |

## Reusable workflows

`.github/workflows/` holds the shared CI. Repos call it rather than copying it,
so an action pin or a tool version is bumped once here:

```yaml
jobs:
  ci:
    uses: tuan-nguyenduc/factory/.github/workflows/go-ci.yml@main
    with:
      os: '["ubuntu-latest", "macos-latest"]'
```

| Workflow | Jobs | Inputs |
|---|---|---|
| `go-ci.yml` | test matrix, lint, govulncheck, zizmor | `os` |
| `go-release.yml` | goreleaser + build provenance | caller must grant `contents`/`id-token`/`attestations: write` |
| `astro-ci.yml` | build, validate, links, lighthouse | `node-version`, `links`, `lighthouse` |

Actions are pinned to a commit, not a tag: a tag can be moved to point at
different code.

**This repo must be pushed to GitHub, and visible to the calling repo, before
any `uses:` line resolves.**

```sh
gh repo create tuan-nguyenduc/factory --source=. --public --push
```

## Retrofitting an existing repo

Replace the repo's `ci.yml` body with the three-line `uses:` call above. Worth
doing for `kvx` and `swapsafe` (today they carry two different pin sets and two
different `setup-go` versions) and for `porfolio`.

## Check it still works

```sh
./test.sh
```

Scaffolds every template into a temp dir, builds and runs the Go one, parses
every workflow, and checks that bad input is refused.

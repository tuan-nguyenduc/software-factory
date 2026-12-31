# factory

Golden paths for my personal projects. One repo, three commands: start a new
repo on the path, bring an old one onto it, and find out which ones have
wandered off.

It has to be its own repository, because its main job — reusable workflows —
only works as `uses: tuan-nguyenduc/factory/.github/workflows/x.yml@main`. A
folder on disk cannot be called by anything.

```sh
gh repo create tuan-nguyenduc/factory --source=. --public --push
```

Public is the simple option: nothing here is secret, and a private repo would
need Actions access opened to each caller.

## The three commands

```sh
./new go-cli mytool        # new repo, scaffolded and committed
./adopt ~/personal/kvx     # existing repo, baseline added on a branch
./doctor                   # audit every repo next to the factory
```

`doctor` reads only. `adopt` never overwrites a file that already exists, works
on a branch, refuses a dirty tree, and is safe to re-run. `new` prints the
`gh repo create` line rather than running it — creating a GitHub repo stays a
decision, not a side effect.

## What a repo gets

**Baseline** (`baseline/`) — stack-agnostic, so this part works on any repo in
any language: `.editorconfig`, Dependabot for Actions, and an `audit` workflow
(zizmor + dependency review).

**Templates** (`templates/`) — whole-repo starts, for the two stacks I actually
use:

| Template | What you get |
|---|---|
| `go-cli` | stdlib CLI with `-version`, tests, Makefile, golangci, goreleaser, CI + release |
| `astro-site` | Astro site, `astro check` in the build, html-validate, CI |

Anything else: `git init`, then `./adopt`. The baseline does not care what the
repo is written in.

## Reusable workflows

Repos call these rather than copying them, so an action pin or a tool version
is bumped once, here.

| Workflow | Jobs | Inputs |
|---|---|---|
| `audit.yml` | zizmor, dependency review | — (any stack) |
| `go-ci.yml` | test matrix, lint, govulncheck, zizmor | `os` |
| `go-release.yml` | goreleaser + build provenance | caller grants `contents`/`id-token`/`attestations: write` |
| `astro-ci.yml` | build, validate, links, lighthouse | `node-version`, `links`, `lighthouse` |

```yaml
jobs:
  ci:
    uses: tuan-nguyenduc/factory/.github/workflows/go-ci.yml@main
    with:
      os: '["ubuntu-latest", "macos-latest"]'
```

Actions are pinned to a commit, not a tag: a tag can be moved to point at
different code. Callers pin to `@main` for convenience; switch to a tag if a
compromise of this repo ever becomes worth worrying about.

## Check it still works

```sh
./test.sh
```

Scaffolds every template, builds and runs the Go one, parses every workflow,
exercises `adopt` and `doctor`, and checks that bad input is refused.

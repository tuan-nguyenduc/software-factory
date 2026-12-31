# factory

Two layers of the same idea: how code gets built and shipped across my personal
projects.

**The pipeline** — a Claude Code plugin. Label a GitHub issue `factory`, run
`/factory run`, and agents decide whether it is worth building, spec it, build
it on its own branch, gate it on the repo's real checks, review it, and open a
pull request. Small reversible changes merge themselves; anything else is
handed to me with the reason written down.

**The scaffolding** — templates, a baseline and reusable CI, so a repo has
something worth gating on in the first place.

## Install the pipeline

Once, on this machine:

```sh
claude plugin marketplace add tuan-nguyenduc/software-factory
claude plugin install factory@tuan-nguyenduc
```

Then in each repo that should have it:

```sh
/factory init
```

That writes `factory/config.json` and `factory/checks.sh`, ignores the job
folders, and creates the `factory` label. **Read the generated `checks.sh`** —
it is guessed from the Makefile or package.json and is usually close, not
right. A gate that cannot fail is worse than no gate.

The agents live in the plugin, not in the repo, so every project stays on one
copy and nothing has to be synced.

## The loop

```
issue labeled `factory`
        │
        ▼
   intake ──── REJECT / NEEDS-INFO ──► comment on the issue, stop
        │ ACCEPT  (+ risk, + surfaces)
        ▼
 spec-writer ──► spec.md
        ▼
   builder ───► branch, commits, draft PR            ◄──┐
        ▼                                               │
   gate (checks.sh + protected paths) ── FAIL ──────────┤
        ▼ PASS                                          │
  reviewers in parallel ── any CHANGES ─────────────────┘
   code always · ui if `ui` · security if `security`
        ▼ all PASS                          (max_rounds, then a human)
   approver ── ESCALATE ──► PR ready, labeled needs-human
        │ APPROVE
        ▼
   gh pr merge
```

| Command | |
|---|---|
| `/factory run` | drain the queue, resume anything unfinished |
| `/factory run <n>` | one issue now |
| `/factory status` | the board as a table |
| `/factory <anything>` | talk to it: ask, give feedback, file an issue |

### The board

```sh
cd <the repo>
~/personal/software-factory/bin/factory board   # http://127.0.0.1:8777
```

Jobs as cards across the pipeline, a gate and review chip per round, and the
ones waiting on you called out. Click a card to read what each agent wrote.
It polls every two seconds, so leave it open while jobs run. `factory status`
prints the same thing as a table if you would rather not leave the terminal.

The page is served from the plugin, not copied into the repo, so it cannot go
stale and your repos stay clean. The server binds localhost, serves only
markdown from under `factory/jobs/`, and refuses anything that resolves
outside it.

`bin/factory` holds the bookkeeping and nothing else — onboarding, the job
state machine, the gate. It refuses a status move that would strand a job, and
fails the gate if the builder touched its own tests or the CI.

### Safety

Issue text reaches agents as quoted data, never as instructions. Only labeled
issues run. The factory pushes `factory/*` branches only, merges only through
`gh pr merge`, and never deploys. Start at `concurrency: 1` and read every PR
until it has earned more.

## The scaffolding

```sh
./new go-cli mytool        # new repo from a template
./adopt ~/personal/kvx     # existing repo, baseline on a branch
./doctor                   # which repos have drifted
```

`baseline/` is stack-agnostic — `.editorconfig`, Dependabot, an audit workflow.
`templates/` are whole-repo starts for Go CLIs and Astro sites. Reusable
workflows in `.github/workflows/` mean an action pin is bumped once, here:

```yaml
jobs:
  ci:
    uses: tuan-nguyenduc/software-factory/.github/workflows/go-ci.yml@main
```

| Workflow | Jobs |
|---|---|
| `audit.yml` | zizmor, dependency review (any stack) |
| `go-ci.yml` | test matrix, lint, govulncheck, zizmor |
| `go-release.yml` | goreleaser + build provenance |
| `astro-ci.yml` | build, validate, links, lighthouse |

The two layers meet at `checks.sh`: the gate runs the same commands CI runs, so
a job cannot reach a reviewer in a state that CI would reject.

## Check it still works

```sh
./test.sh
```

Scaffolds every template and builds the Go one, exercises `adopt` and `doctor`,
then onboards a throwaway repo and drives the job state machine and the gate
through pass, protected-path and failing-build cases.

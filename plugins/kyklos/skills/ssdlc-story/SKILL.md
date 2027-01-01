---
name: ssdlc-story
description: Spec-driven, multi-file task planning for a repository backlog — one story folder per unit of work under `Stories/` (index `Stories/BACKLOG.md`), with EITHER GitLab issues or the local filesystem as the source of truth (chosen by STORY_BACKEND). Use when starting or continuing any multi-step task that could span a compaction, or when the user asks for a story/backlog. Stories live under the `Stories/` folder at the WORKSPACE ROOT.
---

# ssdlc-story — spec-driven task planning

One story per unit of work, each with requirements, acceptance criteria and a checklist, instead of one monolithic
`PLAN.md`. The source of truth is chosen by `STORY_BACKEND`: GitLab issues (the local `Stories/` tree is then a
generated offline mirror) or the local filesystem. The index `Stories/BACKLOG.md` is the single entry point: read it
first. `session-continuation-guard` re-orients a continuation through it to the active story, and
`story-backlog-guard` keeps it consistent.

**Location.** `Stories/` sits at the workspace root: the companion in a companion topology (never inside the nested
source `Repo/`), the repository root otherwise. The tool resolves to it from the nested source and from any worktree of
it, and refuses (writing nothing) a Stories directory that lies inside a companion's nested source.

## When to invoke

- Starting any multi-step task that could span a compaction.
- Continuing work: read `Stories/BACKLOG.md`, find the **In-progress** story, read its `requirements.md` + `tasks.md`.
- The user asks for a story or a backlog.

**When NOT to.** A self-contained, low-risk one-off (a typo, a one-line fix) is not a story: just do it. If a candidate
story would only ever carry `NOT_PERTINENT` proof rows, it is not a story; the [`ssdlc-story-proof`] gate fires only on
real stories.

## Anatomy

```
Stories/                           # at the WORKSPACE ROOT
  BACKLOG.md                       # the Epic header (goal + spawned stories) + one row per story; marks the ACTIVE one
  _TEMPLATE/                       # copy this to start a story
    requirements.md                # user story · Requirements (R1…) · Use cases to test · Failure modes handled · Fail-open vs fail-hard · Poka-yoke · Acceptance criteria (Given/When/Then, AC1…) · non-goals
    tasks.md                       # checklist (→ R/AC) + a Verification block that gates "Done"
    design.md                      # OPTIONAL: approach + verified facts (verify-before-plan) + compaction-fragile facts
    notes.md                       # OPTIONAL: dated decision/blocker log
    risk-assessment.md             # security risk register (numbered RA-##) — ON by default; see the ssdlc-risk-assessment skill
  STORY-<nnn>-<slug>/              # a real story
```

On first use in a repo with no `Stories/`, seed it:
`cp -r "${CLAUDE_PLUGIN_ROOT}/skills/ssdlc-story/_TEMPLATE" Stories/_TEMPLATE` (and create `Stories/BACKLOG.md`).

**Item boxes, and never deleting an item past Design.** Each line that declares a spec item (R, UC, FM, AC, RA, and the
`FAIL-HARD` / `FAIL-OPEN` lines) starts with a task box: write `- [x] **R1** — ...` and `- [x] **FAIL-OPEN:** ...`
(a box means required). A new item written unticked is stored ticked anyway, and `story_spec_set` says so; the box of
an existing item is kept as written, so an owner's untick is never undone. Only an owner account's untick sets an item
aside; the fail lines follow the same rule. An untick by your own account counts for nothing. Past Design, never delete
an item: see the managed policy, "How a story is worked", step 4. `story_spec_set` warns when its text drops a signed
item, and still saves: put the line back.

**Minimum structure (enforced, both backends).** Every story carries 7 items: Requirements · Use cases to test ·
Failure modes handled · Fail-open vs fail-hard · Poka-yoke · Acceptance criteria (Given/When/Then) · Risk assessment.
The `_TEMPLATE` carries all 7. `story structure [<id>]` (no id: the current In-progress story) checks them mechanically
and exits non-zero naming each missing item. Once a story carries a spec, the same check also requires every section
the close requires (Use cases, Failure modes, Fail-open vs fail-hard, Poka-yoke, Enforcement, Anti-circumvention), each
with content; `story structure`, the Requirements-to-Design move of `story requirements`, `story close` and the
raw-close guard apply one list. The `kyklos-story-structure-guard` Stop hook blocks while the In-progress story is
incomplete (off-switch `KYKLOS_STRUCTURE_GATE=0`): restructure the story to clear it. When the tool cannot read one of
its own rule files (`data/request-path-boundary.txt`, `data/spec-parity.json`, or an awk reader in `lib/`),
`story structure` exits 5 instead: a broken install, the file named, the story NOT checked. `story close` and
`story requirements` exit 5 the same way and change nothing. The guards and the commit hook then never block and say
why; reinstall or repin the plugin, then check again.

**An analysis story has its own skeleton.** A story of kind analysis (its deliverable is an answer, not a change)
starts with the marker `<!-- spec:analysis -->` and has these sections instead of the development ones:
- Question (verbatim): the requester's question, quoted word for word.
- Stated premises: each fact the requester states as true, quoted, or "none stated".
- Sources of truth: each file, folder, system or person the answer rests on, with its role.
- Scope: what is in and what is out.
- Deliverable: what is handed over, and in which form.
- Criteria: how the requester can tell the question is answered.
- Open questions for the requester: what must be asked before the answer can be trusted.

`story structure` asks each of these, plus the risk assessment, to hold real text. A body counts as an analysis spec
when it carries the marker or a `## Stated premises` heading, or when the kind is analysis and the body has no
development section. A development heading must start with the section's full name (`## Poka yoke` counts, a shortened
`## Use cases` does not). Never rename the question or premises headings: the tool and the bridge share them through
test fixtures. An open analysis story that already has the development skeleton keeps it. Use `--type analysis`.

**The spec keeps the paths the requester named.** When the story carries `## Original request (verbatim)`,
`story structure` and every move out of Requirements check that the spec still names every file or folder path the
request names (a code span or bare word with a slash or a file extension; web addresses and fenced code are skipped).
The path must appear whole, as rendered (not inside an HTML comment or fenced block), in the User story, Requirements
or Out of scope section (analysis: Sources of truth or Scope); case and `\` versus `/` are ignored, and a longer path
that merely ends with it (`src/lib/` for `lib/`) does not count. A dropped path is named as a source, or as a scope limit
when a limiting word (only, except, without, not, never, outside) precedes it. No request, or no path in it, passes.
The boundary characters live in `data/request-path-boundary.txt` (shipped with the skill); without that file the check stops. The
close does not run this check.

## The `story` tool — mechanized operations (use this; never hand-edit the index)

`BACKLOG.md` is a generated projection of the story folders. Every mutation goes through the tool, which regenerates
the index atomically:

```
# `story` is on PATH (the plugin's bin/ shim); it operates on $PWD/Stories (or --dir <path>)
story new <slug> --type <t> --kind <k> --severity <critical|high|medium|low> --epic <e> --title "<title>" [--parent <N>] [--dry-run]   # next number, folder+files, then sync; --dry-run checks every argument and writes nothing
story next                                                       # what to work on next (the bridge's next_work order)
story discipline <id>                                            # read the story's Proof Discipline (the owner's section of its header)
story discipline <id> --ask <subject> --wanted <value> --why <reason> [--measured <value>]   # ask the owner to change it (a tickable comment; changes nothing)
story ask <id> --file <file|-> --searched "<what you looked at>" [--reason "<why>"]   # ask the owner AND block the story on that ask in one step; prints the link last
story note <id> --file <file|->                                  # any other note on the story (a status line); a note that reads as an ask is refused
#   --epic is REQUIRED: an epic id, or --no-epic to deliberately leave it ungrouped (not allowed on GitLab: a story is milestone-backed).
#   --parent <N>: make this a CHILD of story N. Closing ALL of N's children auto-closes N.
#   --kind <k>: development (default) | analysis | documentation | ops. analysis/documentation carry a reduced Proof set;
#   ops carries the full set minus i18n, with Test Discipline metrics optional.
story parent <child> <N>                                         # set/re-point <child>'s parent (self/cycle refused)
story adopt <N> --type <t> --epic <E0N> [--kind <k>] [--severity <s>] [--work <branch|commit|!MR>]   # GITLAB: adopt issue N (completes only what is missing)
#   Adoption keeps an existing kind:: label (absent: kind::development); a conflicting --kind is refused (re-kind with `story set kind=`).
story structure [<id>]                                           # the mechanical structure check
story kind [<id>]                                                # print the story's kind (defaults to the active story)
story set <id> status=In-progress                                # edit the ONE place, then refresh that story's mirror folder and BACKLOG row
story set <id> summary="<one concise line>" branch="<ref>"       # any of: status,type,epic,kind,target,branch,summary,title
#   --reason goes with --reopen only; a plain status or field change with --reason is refused.
story phase <id> <Phase> [--advance | --reason "<why>"]          # move the SSDLC phase (see below)
story block <id> --kind <issue|user|external> --on <target> --reason "<why>"   # block (see Workflow step 4)
story close <id> --branch "<ref>" --summary "<one-liner>"        # = set status=Done (+fields), then sync
story file list <id>                                             # the files an issue's description and notes link (any issue, through the bridge)
story file get <id> <file> [--note <n>] [--out <path>] [--force]  # download one into the workspace; <file>: name, upload path or link; SHA-256 checked
story file attach <id> <path> [--note <n> | --new-note [--text <t>]]  # upload a workspace file; the bridge writes GitLab's link (description by default)
story file replace <id> <file> <path> / story file delete <id> <file>  # the stored copy goes too unless another place links it
story attach-coverage <id> <bashcov report or folder> [--tree <host tree>]  # SHELL coverage into the content ledger (see below)
story container-run <id> <suite>     # inside a development container: run a check suite and record the run (real environment: container)
story set <id> status=Todo --reopen --reason "<why>"             # reopen a CLOSED story: explicit + explained
story reopen-root-cause <id> --reason "<why>" | --file <f>        # record why an ALREADY reopened story was reopened
story proof <id> --draft --branch <deliverable>                  # bridge mode on: assemble the proof from the evidence the bridge holds
story proof <id> --write                                         # GENERATE the canonical ## Proof table (the kind's dims, N/A pre-filled)
story proof <id> --format text                                   # the COMPACT terminal form of the stored table (same as --format compact): what you show in a reply
story proof <id> --format full                                   # the full terminal form, only when asked for
story audit                                                      # list open stories whose status/phase/branch contradict
story sync                                                       # regenerate BACKLOG.md from the folders (idempotent)
story check                                                      # exit 3 if the index has drifted (the Stop guard runs this)
story archive <e>                                                # a fully-done epic -> collect lessons + fold to _archive/
story epic set <E0N> --title "<t>" [--goal "<g>"] [--start <yyyy-MM-dd|none>] [--due <yyyy-MM-dd|none>]  # create/configure
story epic list [--state active|closed|all] [--search "<text>"]  # find epics
story epic show <E0N> [--state open|closed|all] [--search "<text>"]  # one epic: goal, dates, progress, its stories
story epic close|reopen|delete|archive <E0N>                     # close: all issues closed; delete: only an EMPTY epic
story set <id> epic=<E0N>                                        # MOVE a story to another (open) epic
```

**Shell coverage.** `story attach-coverage` sends a bashcov report to the bridge, which adds its facts to the content
ledger, beside the facts of the bridge's own .NET runs and of the branch's CI pipelines. The close reads one Test
Discipline verdict from that ledger (`test_facts` shows it line by line); no receipt is linked in the row.

**Epics: only through these commands or the bridge's epic verbs** (`epic_list`, `epic_get`, `epic_set`, `epic_close`,
`epic_reopen`, `epic_delete`, `epic_archive`; move a story with `story_field_set` field `epic`). An epic is a GitLab
milestone; never call the milestone API yourself (the `kyklos-epic-gate-guard.sh` guard refuses it). They refuse what
would orphan a story: closing an epic with open issues, deleting a non-empty one, joining a closed one, a due date
before the start. `epic set` always takes `--title` (repeat it to change only the goal or dates). The local backend
has no epic state or dates, so `close`, `reopen` and dates are refused there.

### What the close checks, and how to answer a refusal

- **Remote Truth at close.** The deliverable the Branch field cites must be MERGED onto a remote trunk
  (`main`/`master`/`develop`); pushed to its own branch is not enough. Cite a merged commit id, a merged branch, `!N`,
  or for another repository its full path: `group/[subgroup/]project@<sha>` or `group/[subgroup/]project!N` (a bare
  project name is refused). A lookup that cannot confirm "merged" refuses. When a cited `!N` is not merged, the
  refusal states GitLab's merge error or blocking status (conflict, needs rebase, unresolved discussions): fix that
  rather than keep waiting.
- **Trunk Reach at close.** A commit whose `Refs:` trailer names the story must not sit off the trunk (on a local or
  remote branch, or a detached worktree HEAD). A rebased, cherry-picked or squash-merged copy counts as landed; a
  squash whose lines the trunk changed again cannot be told apart, so delete the merged branch. At most 40 branch tips
  are judged per close: delete already-merged branches. In a companion only the nested source is checked. The
  refusal names each stranded commit. Answers, none typed by the closing agent alone: delete the branch of an
  abandoned commit; list its id in `KYKLOS_TRUNK_REACH_ABANDONED`, or set `KYKLOS_TRUNK_REACH=off`, in the
  `.claude/standards.env` committed on the trunk (an environment value never counts); or the owner's override label.
  A missing worktree folder: drop its record with `git worktree remove --force <path>`. A failed fetch refuses: retry when the remote answers.
- **Merge-request evidence.** The close finds the story's commits through its branch, its merge request, or the
  `Refs: #<N>` trailer (policy Tier 2) when the branch name carries no number or the merge was squashed. Every place
  the story's own commits landed is judged; a docs-only commit cannot stand in for an earlier one that changed code.
  When the story merged more than once, measure coverage on a tree that contains its latest merge: a run on an older
  tree gets no token, and the bridge names the latest merge.
- **No agent-typed way around the Done gates.** On a tracker story, `story close` refuses `--no-proof-gate` and
  `--no-quality-gate` (they exist for local stories only, for example a backlog migration), and no environment
  variable turns the proof, phase-walk or Remote Truth checks off. The only exception is the owner applying the
  `proof-override` label, honoured when its latest add is by a user other than this agent and the story carries an
  `Override cause: <reference>` line (an open story or triage item) or `Override cause: accepted <figure>%` (no
  higher than measured). Write the cause line yourself; ask the owner only to apply the label.
- **The gates read whole lists.** Every GitLab list a gate judges is read in full (`gitlab_paged_walk`,
  `hooks/lib/gitlab-paged.sh`). A list past `GITLAB_PAGE_CAP` pages (default 50), past `GITLAB_PAGED_DEADLINE` seconds
  (default 60), or with a page that fails twice is refused, never judged on the part read.
- **A broken install refuses, never closes.** When a library the gates need cannot load (`require_lib`,
  `require_story_seam`, recorded in `STORY_LIB_LOAD_FAILED`), every command stops with
  `story: refusing to run: cannot load <library> completely`. Repair the plugin install; the Stop and backlog gates fail closed naming the library.

### Who owns a story

- **Claiming.** On a tracker, `story new` and the move to In-progress assign the story to the tool's own user when it
  has none (never overwriting an assignee). Backfill with `story set <id> assignee=self` (`self` is the only value; it
  fails loudly when its own user cannot be resolved). A simultaneous claim is settled after
  `STORY_CLAIM_SETTLE_SECONDS` (default 2): the loser is told who owns the story (`assignee=self` exits non-zero; the
  other paths only warn). The bridge verbs claim the same way.
- **Own Lane: an agent works only on stories assigned to it or to nobody.** Every story write (`adopt`, `set`,
  `resume`, `phase`, `close`, `parent`, `requirements`, `reopen-root-cause`, and `proof`/`ra` writes) is refused on a
  story assigned to another user, or when ownership cannot be read; the refusal names the owner. Ask the owner to hand
  it over, or the project owner to reassign it. Reads are never refused. The continue-guard lists such issues as
  `owned by <user>`. The rule lives in `hooks/lib/own-lane.sh` (the bridge's `OwnLaneRule`), cases in
  `tests/fixtures/own-lane.json`. Opt-out: `STORY_OWN_LANE=off` in `.claude/standards.env`.

### Safe hand runs, slugs and labels

- **Canary mode.** A demo or hand run must never create issues in the real tracker (deleted issues leave permanent
  gaps in the numbering). Pass `--canary` (or `STORY_CANARY=1`): writes go to `$STORY_CANARY_PROJECT`, every run prints a
  `[CANARY]` banner, and an unset project refuses the run. Export `STORY_TEST=1` while exercising the tool by hand: the
  gitlab backend then refuses any run that is not isolated (no `--canary`, no `STORY_GL_STUB_DIR`).

  ```
  story --canary new demo --type fix --epic <e>        # writes land in the canary project, NOT production
  # Sweep accidental canary fixtures (needs a token with api scope for the canary project):
  #   for iid in $(glab api "projects/$STORY_CANARY_PROJECT/issues?per_page=100" | jq -r '.[].iid'); do glab api -X DELETE "projects/$STORY_CANARY_PROJECT/issues/$iid"; done
  ```
- **Junk slugs.** On a real gitlab project `story new` refuses a throwaway slug (one character, or a fixture name such
  as `alpha`, `beta`, `x`); override with `STORY_ALLOW_JUNK_SLUG=1`.
- **Kebab-case slug (always on).** The slug must be lowercase letters and digits joined by single dashes, at most 40
  characters; the refusal prints a corrected command. A human title goes in `--title`:
  `story new clean-names --title "Clean Names: story new refuses a title as the slug" --type fix --epic <e>`. The
  mirror renames a legacy non-kebab generated folder on the next `story refresh`/`sync`; a hand-made folder or a
  clash is reported for a manual merge, never deleted. A folder holding another story with the same number moves to
  `Stories/_archive/superseded/`.
- **Every argument before the first write (always on).** `story new` and `story adopt` check every argument before
  they write anything (a label, the folder, the issue). On a tracker, a `--dir` that names no existing folder is
  refused. `--type` is one plain word of a-z, 0-9 and dashes; the known types (the `type::` rows of
  `lib/tracker-label-catalog.txt`, the type labels the tool creates) are listed by `story help`; a project's own word is kept as
  given.
  `story new ... --dry-run` runs every check, prints what it would create and writes nothing.
- **Project labels.** On gitlab, `story new` and `story close` create any missing lifecycle label at project level
  (every row of `lib/tracker-label-catalog.txt`, one `name|colour|description` per line); fail-open. A missing
  or empty catalog file is named on stderr, never read as no labels.

### Spec, phase and status

**Full spec before work.** Where the bridge serves the story stack (mode `on` or `shadow`), a story leaves
Requirements only with every skeleton section filled (no `<FILL:` left): `story phase <id> <later phase>` and
`story adopt --work` are refused with `spec-incomplete` naming each missing section, and the close judges the same
rule. In
mode `off` the tool keeps its 2a-2f close check and prints a notice.

**SSDLC phase.** One `ssdlc:phase::<Phase>` label, in order
**`Requirements|Design|Implementation|Testing|Deployment|Review`** (`Prerequisites` is a legacy alias of
Requirements). `story phase <id> <Phase>` moves forward freely; a backward or out-of-order move needs
`--reason "<why>"`, recorded as a note. Automatic, monotonic advances (`--advance`; a backward target is a no-op):
`story new` → Requirements; `story requirements` (authored and conforming) → Design; a commit on
`feature/story-<N>-*` → Implementation and a push or a story-bound test run (`get_coverage`/`run_tests` with `story`)
→ Testing (the `kyklos-phase-advance` hook); `story close` → Review. The hook reads `.claude/standards.env` plus any
`STORY_BACKEND=`/`STORY_GITLAB_PROJECT=` written on the git command itself; in a worktree without settings write
them there (`STORY_BACKEND=gitlab STORY_GITLAB_PROJECT=<id> git commit ...`). When it cannot advance it answers
`decision: block`: advance the phase before continuing. **Deployment is explicit:** right after the pipeline is green
(before merge/close) run `story phase <id> Deployment --advance`. A commit, push or story-bound test run on the branch
of a Todo story also starts it (In-progress); a Parked or Blocked story is never resumed that way.

**Status, phase and branch stay in step.** A story nobody started (`todo`, `parked`, no status) may be in
Requirements or Design only; a later phase is refused until `story set <id> status=In-progress` (or `story adopt`).
Starting or adopting a story on its own `feature|hotfix/story-<id>-*` branch records the Branch field, and pushing or
arming a later slice's branch moves the field to it (a field that cites merge requests, commits or a trunk stays); the
story gets one note. Status and
phase labels are written only by the story tool: a raw label edit is blocked. `story audit` lists every open story
that contradicts itself (one `#<id> <rule> <detail>` line each, exit 1); repair each with the story tool. When GitLab
cannot be read, or answers something that is not a list, it exits 3 and judges nothing: it never says every story is
consistent on a read that failed.

**A closed story is never reopened by accident.** `story set` refuses an open status on a closed story. To really
reopen: `story set <id> status=<status> --reopen --reason "<why>"`, which posts a `Reopen-Root-Cause:` note the
re-close gate asks for. A story reopened another way records its reason with `story reopen-root-cause`.

**Parent-child stories.** The relation is the bullet `- **Parent:** #<N>` in the child's header, set only with
`story new --parent <N>` or `story parent <child> <N>` (a missing parent, self-parent or cycle is refused). When the
last child closes, the parent auto-closes (recursively) with a note naming the children; an unreadable child keeps it
open.


**A story too large to close in one go** keeps what it delivered and moves the rest, word for word, into a new story
with the skill `story-residuals-split` (bridge verb `story_residuals_split`): the bridge unticks the moved items under a
signed record, so the old story closes without an override and the new one is blocked on it. Unticking items yourself,
or writing `moved to #<n>` on a line, leaves them required.

### The mirror (GitLab backend)

- Every mirror file starts with a `GENERATED MIRROR` banner: it is regenerated from GitLab, so a hand edit is overwritten. `story refresh` (run at
  SessionStart and by `story check`) re-syncs it; when GitLab is unreachable it keeps the last mirror, prints STALE and
  drops `.mirror-stale`. Reading a `Stories/` file while that marker exists returns a STALE warning. Under the
  `local` backend the files are the record.
- A call for another GitLab project than the workspace's mirrors under
  `${XDG_CACHE_HOME:-~/.cache}/kyklos-story-mirror/<project>/Stories` (an explicit `--dir` wins). To work on another
  repository's stories with that repository's own settings, run with `STORY_REPO=<dir>`.
- The mirror stays out of git (except in a companion or trunk-model repository, which commits it): the tool lists
  generated copies in `info/exclude`. A tracked copy gets a warning with the fix, in one commit:
  `git rm -r -q --cached -- 'Stories/BACKLOG.md' 'Stories/STORY-*'`, plus `/Stories/BACKLOG.md` and
  `/Stories/STORY-*/` in `.gitignore`. Opt-out: `STORY_MIRROR_GIT_HYGIENE=off`.
- **Mirror auto-commit.** In a companion or trunk-model repository the `kyklos-story-mirror-commit` hook commits
  `Stories/` after `set`, `phase`, `requirements`, `ra` and `adopt`, only at a declared root (a toplevel holding
  `.claude/standards.env`), never inside a nested source; otherwise it says `[mirror-commit] not committed: ...`.
  Opt-out: `KYKLOS_MIRROR_AUTOCOMMIT=off`.
- On the local backend, author the registry files by hand: `Stories/_backlog-header.md`, optional
  `Stories/_backlog-footer.md`, and `Stories/_epics/<e>-<slug>.md` (title + `> **Goal:**`). Change status and rows only
  through the tool: `story-backlog-guard` runs `story check` at Stop and blocks on drift.

### Adoptable versus adopted (GitLab backend) — a story is adopted before it is worked

An issue without the `story` label is no story. A `story`-labelled issue is **adopted** only when all four hold:
(1) the person's words are quoted verbatim under `## Original request (verbatim)`, and (2) the description follows the
story template (its Story-Type and Epic header lines carry a value); (3) the type, kind, severity and phase labels are
applied, and the status label while it is open; (4) it is attached to an open epic's milestone. Otherwise it is
**adoptable** (for example created by hand in GitLab, or its epic milestone was closed).

- `story adopt <N> --type <t> --epic <E0N>` completes only what is missing and keeps what is there (existing type and
  epic win; the tool says when a requested one was not applied). A body without the template gets it with the original
  quoted verbatim; restructure the spec from the quote with `story requirements`. Restructuring never changes the
  request: the spec keeps its question, scope, sources of truth and every premise stated as fact. When a source you
  read seems to contradict such a premise, first check it yourself (read the source again, run the command). Ask on
  the story (`story ask`, quoting both) only when it stays unsettled and the answer changes what you build; meanwhile go
  on with the work that does not depend on it, and never overrule the premise silently. Adoption is not a start: a
  missing status becomes to do. A closed story is never reopened. On an adopted story it writes nothing. A story
  whose epic milestone is closed is adopted again with `story adopt <N> --type <t> --epic <an open epic>`.
- `story next` lists adoptable stories under **TO ADOPT** with what each lacks and the command.
- Every command that changes the story refuses an adoptable or raw issue, naming the missing pieces. So adopt BEFORE
  authoring the spec.
- The gitflow branch guard blocks a `feature/story-<N>` commit when issue N is not adopted. The story-start guard
  requires the story a branch names to be In-progress, and the before-coding guard requires it to pass
  `story structure <N>` before a bridge build.
- Under GitLab the epic must already resolve to a milestone: create it with `story epic set <E0N> --title "…"` first.
- **A removed status label.** The bridge's state-changing verbs restore the last status label from the label history
  (one `[status-restored]` note). A block label removed by a person is their unblock: the story goes back in progress.
  When the status cannot be decided the verb refuses with the reason: settle it with
  `story set <id> status=<todo|doing|parked>`, then `story block` if needed.

### Bash or the bridge's story stack (per project, host-side)

The bridge reports the project's mode (`ssdlc_mode`); the agent cannot change it. It decides who runs `new`, `adopt`,
`requirements`, `structure <id>`, `kind <id>`, `track-finding`, `set`, `parent`, `phase`, `resume`, `close`, `proof`
reads and writes, `ra --apply`, `epic set` and `archive`:
- **off** (no story stack, or no bridge; always for a local-backend story): bash only.
- **shadow**: bash stays authoritative; the bridge's verb runs first without writing and the outcomes are compared in
  `$KYKLOS_STATE_DIR/ssdlc-shadow.jsonl` (`story shadow-report`, `--all` for agreements too).
- **on**: those operations go to the bridge; a refusal fails the command with its findings, and an unreachable bridge
  fails it (exit 3) rather than falling back. Proof writes are forwarded as typed: `--set` rows
  (`Dimension=VERDICT|evidence|metrics`, `\|` for a literal pipe) in one `proof_set`, `--apply` the whole table,
  `--write` re-saves, `--draft` asks `proof_draft` (start there, then `--set` only the rows it leaves open). The
  bridge reports every refused row at once; a table with no UNPROVEN row moves the story to Review. A status together
  with another field in one `set` is refused. `ra --apply` (`ra_set`) is refused without a numbered RA-## item or a
  `Risk-Assessment-Waived:` line. The `story-proof-guard` Stop hook asks `proof_validate` for a story
  closed this session and blocks on a refusal or no answer.

Always bash: gate-bypass flags, `set --reopen`, `proof --template`, reading `ra`, `structure`/`kind` with no id, sync,
materialize, audit, migrate; in a container with no GitLab token of its own, the writing ones are refused. Under `on`
the bash-only side effects of a close do not happen (auto-closing a parent, the flow strip, the Done-to-Review advance
of `set status=Done`). Close parity cases: `tests/fixtures/close-parity.json`.

## From a plan: the Epic

A `PLAN.md` (or plan mode) is an **Epic**: used once to generate stories, never to drive execution.

> **Plan → stories → collapse the plan into an Epic header → delete `PLAN.md`.**

1. Draft or receive the plan.
2. **Decompose** it into stories (`STORY-<nnn>-<slug>/`), each with its own requirements, acceptance criteria and tasks.
3. **Collapse** the plan into a short block at the top of `BACKLOG.md`:

   ```markdown
   # Epic <id> — <title>
   > Goal: <one-paragraph distillation of the plan>.
   > Stories: STORY-<a>, STORY-<b>, STORY-<c>.
   > Cross-cutting: <the few decisions/dependencies that span stories>.
   ```

4. **Delete `PLAN.md`** (or archive it under `Stories/_epics/<id>.md`, where it does not drive execution).

## Workflow

The order of steps is the managed policy's "How a story is worked, step by step"; this section adds the tool detail.

0. **Choose** — work on what `story next` (the bridge's `next_work`) names first; it lists issues without a severity
   as defects to fix first.
   **Fold before you create (advice).** A newly found problem often belongs to a class an open story already owns.
   Before creating a story or filing the finding, ask the bridge's `fold_advice` verb (`project`, `title`, optional
   `text` and `files`): it names the open stories that may own the class, with the `story_fold` call that adds the
   problem there as the next requirement. `story new` gives the same advice after creating; when you fold, close the
   new story as folded. Give a story a `## Class` section (`- **Invariant:** <one sentence>`,
   `- **Files:** <patterns>`) so the advice finds it. The advice never refuses anything.
1. **Create** — `story new <kebab-slug> --title "<title>" --type <t> --kind <development|analysis|documentation|ops> --severity <critical|high|medium|low> --epic <e>`. On a tracker `--severity` becomes the `severity::` label the next-work order ranks by.
   **Create or adopt the story BEFORE the first edit of the work.** If the work already exists, push it on a branch
   named `story-<N>` (or with commits carrying `Refs: #<N>`), then
   `story adopt <N> ... --work <that branch | commit | !MR>`: the story starts at Implementation. Work that is not the story's own is refused; `--work` needs the bridge's
   story stack and is refused on `story new`.
   Then fill the spec (`story requirements`): the user's **verbatim** request, Requirements (R1…), and checkable
   Acceptance Criteria in Given/When/Then, and `tasks.md`.
   **Write only items you can prove.** Every R, UC, FM, AC and RA item names, on its own line, the check that will
   prove it: a test file and the check label carrying the item's id, a tool receipt, or a review that names it (on a
   story with tests a review proves R, AC, FAIL and RA items; on a documentation, analysis or ops story, any item). A
   once-only observation in the real environment goes under `Target environment`; a wish or a person's judgement
   goes under `Out of scope` or the notes. Label each check with the ids it exercises (`UC3`, `FM2`, `FAIL-HARD`,
   `AC1`): the close credits an item only by its exact id.
   **Write only goals you can reach and scenarios you can reproduce:** achievable with the project's real tools and
   closed by this story alone; each use case and failure mode names a deterministic check (fake clocks or waits for a
   state, never a timing race). A design reviewer checks this (skill `ssdlc-adversarial-review`, "Design reviews").
   **Write the story for a person.** Open the description with two or three plain sentences: the problem, who has it,
   what changes when it is done. See the managed policy, "Write for people".
   **When the product is bound by a contract.** If the project declares a contract graph file (the Launcher's
   `KYKLOS_CONTRACT_GRAPH_FILE`; the bridge's answer to a move into Requirements or Design then reminds you), check the
   change against it with the skill `kyklos:contract-impact-check` during Requirements and Design: query the
   `contract_` verbs, put the obligations the change touches into the spec, and cite the node ids you relied on. The
   skill writes the story's `## Contract` section, one `CT<n>` line for each requirement; a requirement without one keeps
   the story in Requirements and is refused at close. A
   story whose Proof Discipline ticks **Contract** (every new story of such a project, unless the project sets
   `KYKLOS_CONTRACT_PROOF_SUSPENDED=1`) has a Contract row in its proof and cannot close while that row is open.
2. **Activate** — `story set <id> status=In-progress`. Keep exactly one actively worked In-progress story, except that
   a story only **awaiting CI** (phase Testing or Deployment, branch pushed) frees the slot: start the next story while
   the pipeline runs (`story check` prints the permission), and come back to close it. Opt-out:
   `KYKLOS_AWAITING_CI_SLOT_FREE=off`.
3. **Work** — tick `tasks.md` (`[ ]`→`[~]`→`[x]`, `[!]` blocked with a reason). Put verified assumptions in `design.md`
   (state what you verified and how); log decisions in `notes.md`.
   **Combine ready branches (advice).** When a story branch becomes ready (green build and tests, a clean independent
   review), ask the bridge's `train_plan` verb (`project`, optional `target`) before starting its merged-result check:
   it lists the ready merge requests whose files do not overlap, so one combined check proves them together. Run the
   combined check on a local scratch merge (a detached worktree, never pushed); each story still merges through its
   own merge request in the order given. Never push an integration branch that carries several stories' commits.
4. **Block** — `story block <id> --kind <issue|user|external> --on <target> --reason "<why>"` (the bridge's
   `story_block`), then move to the next tractable story. The status label names the kind
   (`status::blocked-on-issue`, `status::blocked-on-user`, `status::blocked-on-external`); a block without a kind is
   refused, and so is `story set <id> status=Blocked`.
   - `issue`: the target is an issue, story or merge request in any project (`#<n>`, `!<n>`, `group/project#<n>`,
     `group/project!<n>` or its link), open and readable.
   - `user`: the target is the link to the asking note (`#note_<n>`). Post the question with
     `story ask <id> --file <file> --searched "<what you looked at>" [--reason "<what it waits on>"]` (`--file -` reads
     standard input): it
     posts the note and blocks on it in one step, and prints the link last. The note must mention an owner account and
     hold a task-list box per option, or nothing is posted. If the block fails, the note is retired and
     the command fails. If it fails in transport, read the story's newest notes before retrying. Never post the
     question by a raw API call or the `AGENT_MSG_RAW_OK=1` escape; a question asked only in the terminal is refused at
     Stop (`kyklos-story-ask-guard.sh`, off-switch `KYKLOS_STORY_ASK_CHECK=off`). The reason needs a line
     `searched: <what you looked at first>`, for example
     `--reason $'which pilot project\nsearched: the sign-in fixture of the tests'` (bridge opt-out
     `Agile:Proof:AskSearchedRequired=false`). Retire an answered-in-words or wrong ask with `story_ask_retire` (`id`,
     `note`, `why`); a stale ask (`Agile:Asks:StaleAfterDays`, default 2) is listed once: ask again more clearly or
     retire it.
   - `external`: the target is the https link of what is awaited.

   The bridge records a `- **Blocked-On:**` header bullet, marks each open task `(waits on ...)`, sets the status and
   posts one `[status-blocked]` note. `story block <id>` alone re-checks: an issue or merge-request block lifts by
   itself once the target closes or merges; a user or external block is reported with its age. Leaving Blocked by
   hand drops the bullet. Never write a wait into task text: the continue-guard reads only the bullet (a Blocked story
   without one is open work; it re-checks blockers on every Stop and never fails a Stop it cannot judge). A legacy
   bare `status::blocked` is listed as "blocked, reason unknown": block it again with its kind. Opt-out:
   `KYKLOS_BLOCKER_CHECK=off`.
5. **Finish** — every `tasks.md` Verification box checked, then the [`ssdlc-story-proof`] gate: generate the table with
   `story proof <id> --write` (never hand-author rows), fill evidence until no dimension is `UNPROVEN`, then close. The
   `story-proof-guard` Stop hook blocks a Done story with UNPROVEN or missing dimensions; only the user may override.
   **Then SHOW the close in your reply**: the proof exactly as `story proof <id> --format text` prints it (also printed
   by `story close`) + its tally, and a one-line summary of the files and commits (see [`ssdlc-story-proof`] Closing
   rule).

### Closing the loop — commit → (push?) → monitor → close-on-green

> **Wrap-up comment at the close.** Right after `story close` succeeds, post one comment on the story (`story_note`)
> in this shape:
> - **What was done:** the change in two or three plain sentences, and where it landed.
> - **How to use it:** a few lines a newcomer can follow, with one short example where it helps.
> - **What is left:** anything set aside or moved, each with where it now lives.
> - **Next steps:** only when you know them.
>
> It is guidance, not a gate.

Whether you may push, and the monitor and close-on-green loop, are the managed policy's Tier 2 push policy; CI is read
through `hooks/lib/ci-access.sh`. What the story adds:

- Once pushed, the story is only awaiting CI: start the next open story while the pipeline runs (step 2).
- **green** → `story phase <id> Deployment --advance`, fill the Proof table, close the branch per its close mode
  (below). The `story-proof-guard` re-checks the pipeline and blocks a close that is not green.
- **red**, or **hung** → keep the story In-progress; fix and re-enter the loop, or tell the user. Never close on red.
- A close whose phase labels never entered Implementation is repaired by the bridge from evidence (a merged
  deliverable, a complete proof, an adversarial review newer than the work) and recorded as
  `Phase-History: reconstructed at close from evidence ...`; without that evidence it refuses and names what is missing.

### Branch close-mode — how a green feature/hotfix branch is actually closed

`FEATURE_BRANCH_CLOSE_MODE` and `HOTFIX_BRANCH_CLOSE_MODE` in `.claude/standards.env` set the close method;
`hooks/kyklos-branch-cleanup-guard.sh` (`_mode_hint`) prints the command for the project's mode and asks you to
interview the user when the setting is missing. Under `mr`/`mr-automerge` GitLab merges the request on green;
`hooks/kyklos-mr-hands-off-guard.sh` refuses a hand merge and an unarmed create. Arm an existing request with the
bridge's `mr_auto_merge`. A request closing several issues needs one `Closes #N` per line. An HTTP 405 when arming
means the CI creates merge-request pipelines that its `workflow:` rules must suppress.

### Flow-strip — show the user "where in the global flow" (at transitions only)

At a state transition (activate, committed, pushed, CI result, closed) show the generated one-line status strip;
never write it by hand or every turn:

```
flow-strip.sh STORY-nnn      # one story:  STORY-nnn  spec✓ code✓ commit✓ push✓ CI● merge· release·  pipeline <id> ▶ running
flow-strip.sh --all          # a checkpoint dashboard (one line per story) — use sparingly
```

`story set <id> status=…` and `story close` print it automatically: surface that line. Call `flow-strip.sh` yourself
only after a push or CI result, or for `--all`. Glyphs `✓ ● · ✗ ⛔` only; never wire it into a per-turn hook.

## Rules that carry over

- One story per task and branch; branches closed (merged and deleted) when done, per the managed policy, Tier 2.
- Keep the checklist and Status honest.
- Under `STORY_BACKEND=gitlab` GitLab is the source of truth and `Stories/` the generated mirror; on the FS backend
  `Stories/BACKLOG.md` is the index. Do not keep parallel task lists elsewhere.
- Acceptance criteria are failable and behaviour-anchored, the same bar as tests.

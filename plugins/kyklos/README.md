# kyklos

Engineering discipline for AI coding agents: enforcement hooks and skills that check tests, reviews, branching
and proof before work counts as done (mechanisms only; project specifics live in each project's `.claude/standards.env`).

> **One owner per concern.** Kyklos owns the baseline guards; a consuming project deletes its
> duplicate rather than double-blocking. The ownership table and escape paths are in **[`GOVERNANCE.md`](GOVERNANCE.md)**.

> **New here?** Start with the workflow guide, `docs/WORKFLOW.md` at the root of the marketplace repository: how the
> Kyklos turns an agile Secure SDLC into an enforced GitLab workflow (stories, labels, phases, the hooks that enforce
> them, the Kyklos Bridge and the Proof Table).
> This README below is the mechanism-level companion.

## Ships

- **Commands on PATH** (`bin/`) — the CLIs the skills name work as bare commands: `story`, `agent-msg`, `advreview`
  and `bridge`. They are one shim (`bin/story`; the other three are symlinks to it) that runs the real CLI next to its
  skill and fails with exit 127 when that CLI is missing. Claude Code puts the plugin's `bin/` on the PATH of the
  agent's own shell only. Every other process (a project hook, a cron job, a script started by another tool) finds
  them in a container built from the launcher's image, which installs the four names in `/usr/local/bin`: one script
  that runs the same-named command of the install recorded in Claude Code's `plugins/installed_plugins.json`. Anywhere
  else, a script calls `<installPath>/bin/<name>` from that record. The plugin's own hooks always call by full path.
  `bridge` lists the KyklosBridge's read-only verbs and forwards a call to one of them (`bridge <verb> '<json>'`)
  through the bridge's `front_door` verb, which refuses every verb that writes or acts on the host.
- **Hooks** (`hooks/*.sh`). Which hook runs on which event is `hooks/hooks.json`. Each hook states its own behaviour,
  its settings, its default and its one-shot override in its header comment; read the header, not a copy of it. The
  per-project settings are listed in `standards.env.sample`, the one-shot overrides in `hooks/lib/override-marker.sh`.
  A refusal that has a section in the troubleshooting guide (`docs/TROUBLESHOOTING.md` of the public repository) ends
  with one line `Help: <guide>#<section>`, written by `hooks/lib/help-link.sh` (the bridge's refusals by its
  `TroubleshootingGuide`). What each hook is for:

  | Hook (`kyklos-` prefix dropped) | What it enforces |
  |---|---|
  | `gitflow-branch-guard` | GitFlow branch names, no edit or commit on a protected branch, a story-named branch, a Conventional-Commits inline `-m` message; in a repository of several worktrees it refuses a bare `git stash pop`, `apply`, `drop` or `branch <name>` (or any other form than the safe ones, the options `--index`, `-q`, `--quiet` and one literal older entry `stash@{N}` or `N` with N at least 1: `stash@{0}`, `refs/stash` or `--no-index` are refused alike), a `git stash clear` or a `git worktree prune`, which act on a list every worktree shares (`KYKLOS_SHARED_REPO_STATE_GUARD`: `block`, the default, refuses; `nudge` only warns; `off` says nothing, audited) |
  | `commit-message-guard` | the commit subject, the `Refs:` footer (one item per branch: a story branch cites only its story; commits a trunk already holds, such as those a trunk merge brings in, are not the branch's own and are not judged) and no AI attribution, at commit time |
  | `no-push-guard` | `git push` only where the container is authorised to push, and only a branch whose commits cite one item |
  | `branch-cleanup-guard` | a finished branch is closed (merged and deleted) by the declared close mode |
  | `merge-green-guard` | no merge of a feature or hotfix branch into a trunk unless its pipeline is green, looked up in the project the merged repository's origin belongs to (a companion's nested source project, not the default one); its refusal names that project and the override that is honoured |
  | `mr-hands-off-guard` | a story merge request is armed when created and never merged by hand |
  | `automerge-coverage-guard` | no auto-merge arming on changed C# or shell unless the bridge's one Test Discipline verdict (`verify_proof_token`, answered by the content ledger from every source of evidence) is `authentic` at that commit, plus the merged-result check (the rule itself lives in `hooks/lib/merged-result.sh`). A companion's nested source repository (a project the bridge does not serve, or serves without stories) has the session's story project for the one-shot override's Named Cause question and the ledger question: the bound project, else the tracker project, else the bridge's only story project (`hooks/lib/item-project.sh`, `item_story_project_of`). An arm of an existing merge request (the API, `mr_auto_merge`, a glab merge of the branch's open request) is refused while its head pipeline failed, was canceled or was skipped (a pipeline named only by its number is asked for its status). An arm written in a script the agent wrote and the command runs is judged the same way (`hooks/lib/script-reader.sh`). The owner's one-shot `automerge-coverage-ok` override, once spent, holds, for up to a day, for the same agent's retry of the same story's arm in that repository while the covered content is unchanged (each use audited and checked against the Named Cause); any change to that code needs the owner again |
  | `slnx-green-guard` | no push of a branch touching a solution without a green full-solution build of exactly the pushed commit: either the recorder's record (`hooks/lib/record-slnx-green.sh`) or the bridge's own green build of that commit with no change since (the bridge's read-only `build_state` verb, asked through `hooks/lib/bridge-build-state.sh`; both the recorder and this check always name the solution's own folder, relative to the root the bridge reports on its answers (the source folder in a companion workspace, a folder its search found, or the workspace), so a repository cloned inside the served folder is never judged by the bridge's own solution). A bridge that cannot be asked, has no such build, or built another commit or tree never counts: the recorder's record then decides alone |
  | `script-lint-guard` | the script formal check (`hooks/lib/script-lint/`) on the scripts a pushed branch changes |
  | `public-push-artifact-guard` | no AI/agent artifact pushed into a public source repository |
  | `public-source-refs-guard` | no internal tracker reference written into a public source or another repository |
  | `source-readonly-guard` | no commit-creating git verb in a source declared read-only for the agent |
  | `rm-critical-path-guard` | an `rm` on a critical path, or on a path that expands a shell variable without the `:?` guard, is refused at once, naming the safe forms |
  | `test-run-bound-guard` | a shell command that starts a test runner (`dotnet test`/`vstest`, `vstest.console`, `npm test`, `vitest`, `pytest`, Pester, `bun test`, `cargo test`, `go test`, the plugin battery `run-all.sh`, a CI shell suite under `ci/tests/`) without a `timeout <limit>` bound is refused, showing the corrected command, also when it is started through any wrapper (`env`, `nice`, `numactl`, `chrt`, `systemd-run`, `su -c`, ...: a runner among a command's later words is judged, except after commands that take no command line, such as `which`, `ls` or `pip install`) or fed to a shell as a heredoc, a here-string, a pipe from `echo`/`printf`/`cat`, or `< file`; the limit proposed is `KYKLOS_TEST_RUN_LIMIT` (default `60m`); a runner only named as text, or a syntax check (`bash -n`), passes; off switch `KYKLOS_TEST_RUN_BOUND_GUARD=off` (audited) |
  | `test-host-reaper` | at every end of turn, the test hosts of this container (`dotnet test`/`vstest`, `testhost`, `vstest.console`, `npm test`, `vitest`, `pytest`, Pester, `bun test`, `cargo test`, `go test`) that have run longer than `KYKLOS_TEST_RUN_LIMIT` (default `60m`) without a `timeout` of their own that still bounds them (at most 2 hours, not yet spent) are ended by process id, with the processes they started, and each is reported with its command and its starter; the start time read with the process list is checked before every signal, so a reused id is never hit, and a zombie counts as gone; a test host under such a `timeout` is left to that limit (a longer or spent one is no bound), and a process that is not a test host is never touched; off switch `KYKLOS_TEST_HOST_REAPER=off` |
  | `piped-script-guard` | a script fetched from the network and run in the same command without being saved first (`curl ... \| sh`, `wget -qO- ... 2>&1 \| bash`, `curl ... \| tr -d '\r' \| bash`, `bash <(curl ...)`, `sh -c "$(curl ...)"`, `curl ... \| python3 -`, `curl ... \| pwsh`, also behind sudo, su -c, env or a shell's `-c`) is refused, naming the fix: download to a file, read it, then run it. Package installs (apt, pip, npm, gem, dotnet tool, cargo, go), a download saved to a file and a download piped into a program that reads it as data (`curl ... \| jq .`) pass. Off switch `KYKLOS_PIPED_SCRIPT_GUARD=off` (audited). What it does not catch is listed below the table |
  | `ask-first-guard` | a change that switches a workflow control off, weakens it or switches a grant on (an edit of `.claude/standards.env`, a shell write to it or to another settings file, or the switch given inline to a command) is asked of the user in Claude Code's own permission dialog; an approved change posts one audit note on the story being worked. The controls are derived from the code (`hooks/lib/control-inventory.sh`); a change it cannot read, and a check that cannot run (broken install, unreadable input, unknown tool), is refused at once with what to write instead, never put to the user (an unattended agent must not wait on a dialog; a plain search of a switch's name with grep or jq passes silently); only a readable loosening is asked; a loosening it did not ask about is put back after the call and the turn is blocked (the backstop, `hooks/lib/ask-first-snapshot.sh`). Off only by `KYKLOS_ASK_FIRST=off` in the environment the launcher starts Claude Code with |
  | `standard-config-guard` | no credential-bearing connection string in code, and no plaintext secret (a password, key, token or credential, unless the whole value is a placeholder) in a config file (appsettings, local overlays, secrets.json, sample copies); a key path that holds no secret is declared once in `KYKLOS_CONFIG_SECRET_ALLOW_KEYS` (standards.env, audited). It judges what the Edit, Write and MultiEdit tools write; a file written by a shell command (a heredoc, tee, cp, sed -i) is not seen by this guard |
  | `test-quality-guard` | no regression-hiding test anti-pattern |
  | `zero-failures-gate` | progress stops after any test run that reports failures |
  | `build-execution-guard` | builds and tests run the way `BUILD_EXECUTION` declares (bridge or local) |
  | `scenario-gate` / `scenario-init` | a valid working scenario before build or test in a scenario-enabled project; first-run seeding |
  | `tool-first-guard` / `tool-catalog-surface` | a story issue's lifecycle runs through the `story` tool; the capability catalog at session start |
  | `agent-msg-guard` | coordination issues only through `agent-msg`; no issue created by a raw API call (a POST, or a write whose method it cannot see, to an issues collection, or a GraphQL `createIssue`/`workItemCreate` mutation or GraphQL write whose document it cannot see; a note, a note edit or a PUT is no creation; a placeholder that ends the route, such as `/issues/$E`, is the collection); a local shell script the agent wrote and the command runs (`bash x.sh`, `./x.sh`, `source x.sh`, also through `timeout`, `env`, `sudo`, after a `cd`, `bash < x.sh`, `cat x.sh | bash`) is read with it, so a raw note written in the script is judged as one on the command line; a script unchanged since the branch forked from its remote trunk (committed repository code) is not read, while one the branch added or changed, committed or not, is, and a command running more than 8 scripts is refused (`hooks/lib/script-reader.sh`); a refused raw note on a story names `story ask <id> --file <file>` first (the named command for a question to the owner, which prints the note's link for `story block <id> --kind user`), so a normal ask never needs the audited escape |
  | `inbound-issues-guard` / `inbound-monitor-init` | a coordination issue with the ball in your court is answered before the turn ends; the idle monitor |
  | `epic-gate-guard` | an epic (GitLab milestone) is changed only through the epic verbs |
  | `proof-table-guard` | a proof table is written only through `story proof` |
  | `story-close-guard` | no raw-API close of a story issue without a clean proof table |
  | `story-proof-guard` | the final Done gate: no close with an UNPROVEN Quality Dimension, the tool-gate tokens, close-on-green |
  | `story-structure-guard` | a story carries the required structure items |
  | `story-start-guard` / `story-before-coding-guard` | no substantial work without an active, ready story |
  | `story-backlog-guard` | In-progress means somebody is working on it. When the container cannot reach GitLab, it reads the stories through the bridge's `story_read` verb; only when neither can read them does the Stop block, naming the configuration fix (a missing `STORY_GITLAB_PROJECT` or `KYKLOS_ISSUES_API`, a session started without its bridge) |
  | `story-mirror-edit-guard` / `story-mirror-refresh` / `story-mirror-commit` / `story-mirror-stale-surface` | the on-disk `Stories/` mirror of GitLab: read-only, refreshed, committed, stale reads surfaced |
  | `phase-advance` | a story's `ssdlc:phase::` advances as the real work happens, and its Branch field follows the branch a push moved |
  | `proof-show-nudge` | after a `story close`, show its proof in the reply |
  | `continue-guard` / `ask-user-guard` | no unmotivated stop on the agent's own or unassigned work (another user's issues are listed as owned elsewhere); no question to the owner through `AskUserQuestion` unless it is the verified owner-blocker line: any other question, an always-stop decision (a publish, destructive GitLab administration, a public-bound push, a new blocking gate) included, is refused with the route to ask it on its story first (`story ask <id> --file <file> --searched "..."` posts the note and blocks the story), so no decision exists only in a terminal; a question that asks permission for ordinary work ("should I open one?", "may I start the work?", catalog key `permission-question`) is refused as such, even in the verified owner-blocker form: that work is the agent's to decide; a Kyklos interview (the repository-topology question) passes through its one-shot authorization (`hooks/lib/authorize-user-interview.sh`). A red doctor result is an allowed stop reason: the doctor hook records, per session, the checks that answered "no"; the guard allows a stop while such a record of THIS session stands, a live doctor re-run still says "no" for one of them, and the agent's closing message names it (a doctor that could not run leaves no record). An owner-blocker stop (`Blocked on you: ... ?`) with open work is accepted only when it is verified: no work the agent started is still running (else the refusal leads with the arm-a-Monitor remedy, and while a guaranteed wake is live the quiet wait answers and the line is neither judged nor counted); every item it names, read in its own project (a `group/project#<n>` reference or a link to the issue or a note on it names it; a bare number means the session's project, where it must be a story), is blocked on the user (the shared check of the `story-ask-guard` row, which fails closed); it names at least one item (one that names none is refused: name the item and its asking note; a wait with no story uses an open issue whose asking note the line links); the turn that ends holds a read showing each asking note's body (the bridge's `story_read` `issue_notes` on a page that holds that note; `coordination_show`, `story structure` and prose never count), and a ticked box in that note refuses the stop ("the owner answered"); and the same set of items and notes (no new answer note) did not end another turn within `CONTINUE_GUARD_OWNER_REMINDER_HOURS` (default 4), while a later reminder must link the asking note. An accepted stop counts only once the turn really ended: a stop another Stop hook refused is not counted, so its retry passes. Every refusal names its cause and the `story block` command. The `ask-user-guard` applies the same check (`owner_block_verify` in `hooks/lib/owner-block-check.sh`) to an owner-blocker question asked through `AskUserQuestion`, reading the turn so far. Every claim that something waits on the owner, in any wording (read by structure: a clause addressed to the owner, by second person or by the role and account names of `KYKLOS_OWNER_NAMES`, that carries an obligation, decision, wait or request; an addressed sentence naming an item of unclear kind counts too), is checked at every stop with or without open work, and in `AskUserQuestion` (`owner_claim_verify`; the claims are read by `hooks/lib/story-ask-detect.pl`): every item it names must be blocked on the user now, read live in its own project with that note as its recorded blocker, and the message must carry the full link of each asking note; a claim of bare numbers or of no item is refused, and every refusal lists the owner's live blocked items with their links. A clause whose own words negate, report or settle it, informing wording ("I did it for you", "thanks to your review", "you can now ...", unless the sentence or the next holds a request or ownership word; it governs only its own clause), a lead-in listing "none", quoted words and waits on anything but the owner are not claims; a claim's items come from its claiming clause. Quiet Wait: a stop with open work passes while a guaranteed wake the agent started (a Monitor whose time limit is at most the cap; recorded by `kyklos-wake-sources.sh` from the tool result, like background commands and helper agents, which alone never let a stop through) is verifiably running now: its process alive with the same start time, a Monitor before its own time limit, an agent's existing output file changed within 15 minutes; every source is capped (its end plus 2 minutes, 60 minutes without progress), a source that ended without notifying the agent is named once (at the next block or prompt), a budget of 10 free stops or 90 minutes without a tool call or prompt (on Quiet Wait and the live-worker hold alike) ends in one "re-verify your waits" block, and any doubt about the registry blocks as before. A refused stop with open work names the item to start (the first one `next_work` offers among the open work) and offers no other way out than working it or one closing line `Not workable: <project>#<id> — <cause>`, which lets the stop through and is posted as a note on the item. No stop is refused more than `CONTINUE_GUARD_STUCK_TURNS` times in a row (default 3), tool calls in between or not: the next one ends in "allowing this stop" and names the item still found workable, so a stop that passed this way proves nothing about the item it names. At the end of a turn the guard also names each open story whose newest commit or merge request is newer than its newest note and asks for one note on it; this reminder never blocks (`CONTINUE_GUARD_STALE_NUDGE=off` disables it; `CONTINUE_GUARD_NUDGE_READ_MAX`, default 20, and `CONTINUE_GUARD_NUDGE_TIME_BUDGET`, default 15 seconds, bound its reads per stop) |
  | `story-ask-guard` | a closing question to the owner about a story or issue is asked on that item: the Stop is refused when the closing message asks the owner something naming a story or issue and no note asking it was posted on it this session and the message links no note on it. A note counts only when it is an ask to the owner: `story ask` or the bridge's `story_note` in ask mode (the bridge refuses an ask whose note would not read as one), or a `coordination_reply` or `agent-msg` post whose body (an `agent-msg` body from its `--file`) mentions one of the owner's names in `KYKLOS_OWNER_NAMES` and holds a task-list box; a plain story note, a reply to another agent or a body that cannot be read never counts. The item must be named in the question sentence itself (or in a parenthesis right after its question mark) as `#<n>`, `story <n>`, `issue <n>` or a link; a status line before a generic continuation question, a question the message answers itself and a bare number never count. When it cannot tell (no transcript, no jq or perl) the stop passes with a note; the same refusal is given at most twice in a row, and a stop that passes in between starts the count again. Once the notes are there, every STORY the message asks the owner about, or names in the owner-blocker form (`Blocked on you: ... ?`), must be blocked on the user: the `status::blocked-on-user` label with a note on that story as its recorded blocker. A story that is not is refused, named with the exact command (`story block <id> --kind user --on <note link>`); the same shared check (`hooks/lib/owner-block-check.sh`, the status read through the bridge's `coordination_show`) decides whether the continue guard accepts an owner-blocker stop. Each item is read in its own project (a `group/project#<n>` reference, or a link in the message to the issue or a note on it; a bare number means the session's project), and a note posted through the bridge counts on the project its answer links. The check fails closed: a status that cannot be read (no bridge, the bridge or the tracker did not answer), a story that still has an open task that can be worked, one blocked on something else, one without a task section the check recognises, a bare number the bridge does not confirm as a story of the session's project, and a spent read budget (40 seconds) each refuse the stop and name the cause; a plain issue and a closed story are not judged here (the continue guard refuses them in an owner-blocker stop). Off-switch: `KYKLOS_STORY_ASK_CHECK=off` |
  | `idle-work-nudge` | use a long pipeline wait for independent work |
  | `session-continuation-guard` | The rules are re-read in full periodically: the project's own `CLAUDE.md` and, where the machine has one, the managed policy (Claude Code's organisation-wide `CLAUDE.md` at its standard path). Only a whole read of exactly that file counts (no `offset`/`limit` that leaves part out; another file named `CLAUDE.md` does not count); a whole read of the managed policy is pre-approved so it never asks for permission; the block lists the `docs/` files the project's `CLAUDE.md` links to, as advice. While the project has no `CLAUDE.md`, the call that only creates it passes (a Write or Edit of exactly that file, or one plain `touch`, `: >` or `cp <file>` onto it), so a new project's first session can write its rules; once the file exists it must be read first |
  | `session-boundary-stamp` | records the session start for the close-time gates |
  | `infra-persistence-guard` | reminds to record a created token, or a rule written to volatile notes, in the repository |
  | `fork-bridge-surface` | a bridge run verb from another git tree must name its `tree` |
  | `override-bind` | a one-shot override belongs to the agent that set it |
  | `shard-nudge` | advisory: a raw `dotnet test`, or a CI file that gains one, gets one line naming its scope, the scoped route (`test_facts`, then `projects`) and the shard rule; never blocks |
  | `mutation-timing` | advisory: whether a mutation run is required or due (`skills/measuring-test-coverage/mutation-due.sh`) |
  | `operating-mode-surface` | start of a turn: tells the agent when the bridge's operating modes changed since the last turn |
  | `session-close-record` | records a close made directly through the bridge as this session's close, so the stop rules judge it |
  | `clone-staleness-surface` / `fetch-latest-surface` / `shared-checkout-surface` | session-start notices: a stale plugin clone, branches behind their upstream, work left in a shared checkout |
  | `doctor-surface` | session start: runs the health checks itself and asks the bridge's `doctor` verb, then puts every finding in the agent's starting context as its first message to the person. It runs the token-scope check (at most 30 seconds; a check that runs out of time is reported as failed, never silent) and reads the story-mirror stale marker, both of which used to warn from `api-scope-surface` and `story-mirror-refresh`; the bridge call is bounded too (15 seconds at most), and a bridge that is absent or older gives one neutral line. Besides every "no", it shows the warning of the bridge's `stories.ask-drift` check (a block on the owner whose asking note is missing, retired or answered, or an open ask on an item not blocked on the owner), each with its fixing command; other warnings stay in the full report. Nothing passes between hooks and nothing is cached: every start, resume and compact checks afresh. A failure part-way still prints the findings gathered. Off-switch: `KYKLOS_DOCTOR_SURFACE=off` (the two hooks then warn on their own, as before); `KYKLOS_DOCTOR_TIMEOUT_SECONDS` and `KYKLOS_DOCTOR_TOKEN_CHECK_SECONDS` set the bounds |

  Ask First works in two layers. The FIRST layer reads each command or edit before it runs and asks the user, so the
  user chooses up front. It judges each statement on its own: a statement that names no settings file (`git branch`,
  `git push`, `base64`, `story ...`) is not judged, and one that only reads the file (`grep`, `cat`, `git add`,
  `git commit`) is no change. The `.claude` folder rules apply to the workspace's own `.claude` folder only, never to
  the user's `~/.claude/projects` or plugin cache. It asks for: a settings file written by any program other than echo, printf, cat, tee, sed,
  mkdir and touch, or with text taken from another file or produced by another program (`git show`, `sort -o`, ...);
  an expansion, an escape other than `\n` and `\t`, a printf format other than `%s\n`, or a name assembled from quoted
  pieces in the written text; a line written in pieces (`echo -n`, a format that does not end the line, an append to a
  file without a final line break); a switch set without a plain NAME=value (read, printf -v, let, a nameref, export of
  a bare name, `${NAME:=...}`, `+=`); a switch named in code it cannot read (python, perl, node, awk, ksh, busybox, ...);
  a settings file or the `.claude` folder reached through another command (a shell's `-c` string, a string piped into a
  shell, `eval`, `xargs`, `find -exec`, `env -S`, ssh, docker exec, ...); a program that copies, moves, links, unpacks,
  patches, restores or edits in place on the `.claude` folder (`cp -r prep/. .claude/`, `rsync`, `tar -C .claude`,
  `unzip -d .claude`, `cpio`, `git checkout`/`git restore` of the folder); a switch written to a file named by a pattern
  or an expansion; a crash anywhere in the check, an input it cannot read as JSON, and a tool it does not know. A sed
  program that rewrites `.claude/standards.env` in place is judged by its effect: it runs on a copy (`sed --sandbox`)
  and the switches before and after are compared.

  What the first layer cannot read before the call (listed in `hooks/lib/ask-first.sh`): a settings file named through
  a glob, a variable or an encoded name; a script written now and run later, or a shell started with `BASH_ENV` or
  `ENV` naming one; a bulk rewrite over files listed at run time (`git ls-files | xargs sed -i ...`); whole-tree git
  and patch commands that bring in another version of the file (`git checkout <branch>` or `-- .`, `git restore .`,
  `git merge`, `git cherry-pick`, `git rebase`, `git stash pop`, `git reset --hard`, `git apply`, `git am`, `patch`);
  an unpack in place that names no file (`cpio -idm < archive`); an edit of any other file, or of a link made earlier
  to the settings file under another name. The SECOND layer, the backstop (`hooks/lib/ask-first-snapshot.sh`), covers
  these: it keeps ONE baseline of the settings file per workspace in a private state folder outside the workspace, and
  compares the file with it, by the hooks' own parser and only on the lines that name a switch, at the pre and post step
  of every Bash, Edit, Write, MultiEdit and NotebookEdit call (and at `PostToolUseFailure`, for a call that failed). A
  harmless change (another key, a tighter value) becomes the new baseline; a loosening moves it only when the user
  confirmed it, and only for a FILE change the question named whose final switch and value match it exactly (the post
  step of the call Ask First asked about); a switch given inline to one command never authorises a change of the file.
  Any other loosening the same call made is put back, switch by switch (the rest of the change stays), and the turn is
  blocked naming what was put back; a question the user declined never lets its change into the baseline. Known limit:
  a question about a change it could not read (an "unreadable change" line, such as `cp` of a prepared file) confirms
  the whole resulting file, whatever it holds, because the user approved a change whose content the question could not
  show. Any other loosening is put back from the baseline at
  once (a link put in place of the file or the folder is undone too, and so is any change to the lines that hold a NUL
  or another control byte, which is never read as a harmless change; switches are compared as the hooks' parser reads
  them, NUL bytes dropped) and the call is refused or the turn blocked, with
  a message naming the switch, its old and new value and the command. A harmless call that overlaps a confirmed one
  never undoes the confirmed change (a loosening that a call asked about in the last ten minutes names exactly is left
  to that call's own post step). A baseline that cannot be written refuses the call; a file that cannot be put back
  blocks the turn, saying so. Known limits of the backstop, both to be closed by a baseline held by the host bridge,
  out of the agent's reach: a command that deliberately rewrites the hook's own state folder can move the baseline;
  and a writer left running in the background that changes the file after the post step is caught only at the next
  pre or post step. The same exact change by another route within ten minutes of a question the user declined waits
  for those ten minutes before it is put back. Not covered by either layer: a switch set only in the environment of a later command (`source` of a
  file written earlier, a name assembled from pieces such as `n=NAME; export $n=0`), numeric thresholds (a coverage
  floor, a CRAP ceiling), and a guard's own inline variable that is not read through `kyklos_control_off` (such as
  `STORY_ALLOW_JUNK_SLUG=1 story new`), which is no derived control.

  The guard splits a command into pipeline stages by the shell's own quoting: a quoted or backslash-escaped `|`, `;`, `&` or `#`
  (a `grep` pattern such as `"a\|# b"`) is part of an argument, never a stage or a program. The one exception is a command
  that reads its arguments as shell text again (`eval`, `watch`, `ssh`, `su`, `xargs`, a shell) as its program, or after a
  wrapper (`sudo`, `env`, `timeout`, ...): there an escaped pipe or semicolon becomes a real one, so a download piped
  through it after `eval` is still refused. Such a name that is only an argument of another command (`grep -E sh\|bash`)
  is a pattern, never a program.

  **What the piped-script guard does not catch.** The guard reads the command text before it runs
  (`hooks/lib/piped-script.sh`) with the shared command normaliser: quotes and backslashes inside a word are removed,
  the text of a quoted string the shell may run (a shell's `-c`, `eval`, PowerShell's `-Command`, an echo piped into
  a shell) is read as a command of its own, a `|`, `;`, `&`, `(`, `)` or backtick inside a quoted string that is only
  text (a commit message, `x="..."`, an address holding `&`, the program of `python3 -c '...'`) splits nothing, a
  comment is dropped (`curl u | bash # run` is still refused), a quoted string that goes on over several lines is one word (`python3 -c '<newline><program>'` reads its
  input as data; a quote that never closes hides no later line), redirections are not arguments (`2>&1`, `>&2`,
  `&>f`, `> log`; `|&` is a pipe), a line ending in `|` continues on the next line, and a plain-text here-document
  body (a quoted closing word, no shell on its line reading it; a body handed to another language's interpreter is that language's code) is data. A download
  counts at every later stage of its pipeline (`curl u | tr -d '\r' | bash`), also out of a `( ... )` or `{ ...; }`
  group; `bash -n` (a syntax check) is not a run. The command run by a wrapper is read, with or without a directory
  (sudo, su -c, env, timeout, nice, xargs, `xargs -I{} sh -c '{}'`, a `find -exec`, GNU `parallel` and the others listed
  in that file). A command word computed when the command runs, or held in a variable (`| $SHELL`), is refused only
  when a download is piped into it; a variable assigned a download and run later in the same command
  (`x=$(curl u); eval "$x"`, `sh -c "$x"`) is refused; an output process substitution (`| tee >(sh)`) is a stage of
  the pipeline; an inline program that hands its own input to an evaluator (`python3 -c 'exec(open(0).read())'`) runs
  the download; lua, `deno run -` and `awk -f -` are interpreters too. A download reaches only programs known to read
  it as data (an allow-list in that file: jq, grep, head, tail, cut, tr, wc, sort, uniq,
  checksum and archive tools, tee, and a shell's read, whose variables are followed into a later eval); every
  interpreter and shell receiving it is refused, with one narrow exception: a small inline program that only parses the
  JSON on its input (python `-c` importing nothing but json and sys and calling `json.load(sys.stdin)`, node `-e` using
  only `process.stdin` and `JSON.parse`, with no exec, eval, require, import, getattr, open, os or subprocess) is a reader
  of data and passes (read other data with `| jq ...` or from a saved file); so is refused any other program, a command reached through `sh -c`, `eval` or
  `xargs`, sed and awk (programmable), a compound command (`| while ...`, `| if ...`, `| { ...; }`), and a variable
  such as `$0`. A download saved to a file and run later is out of scope by design: saving first is the remedy.
  `env -S` / `--split-string` carries the command. It does not see: a download tool or shell called
  through an alias, a function or a variable (`$FETCH u | sh`); a script saved to a file and run
  later (this is the intended way); a download run by a program's own code (`python -c "import urllib..."`); a fetcher
  it does not know (only curl, wget, iwr, irm, Invoke-WebRequest, Invoke-RestMethod and a WebClient call); a group
  whose download is followed by another command inside it (`(curl u; echo) | sh`); a stage that runs its input as code
  but is not a shell, an interpreter (python, node, perl, ruby, php), PowerShell, `su`, `iex` or a shell's `-c` (for
  example `at`, `ssh host`, `script`, `expect`); an interpreter option that takes a value and is not listed in that
  file. It is a deterrent, not a sandbox. Off switch: `KYKLOS_PIPED_SCRIPT_GUARD=off` (audited).
  A static check of shell text cannot follow names computed at run time in general. For the tools whose behaviour an
  environment variable changes (tar, bsdtar, rg, the grep family, less, more) the guard is conservative: a download
  piped into one of them is refused when the name of a variable that tool reads appears anywhere in the command, when
  the command sources a file, or when it contains `eval`, an expansion where a variable name stands (`${v}OPTIONS=`,
  `export "$(...)=..."`, `env "$(...)"`), or an escape sequence such as `\x54`. Beyond that listed coverage the guard
  promises nothing: it is a deterrent, not a sandbox.

  **Which CI project a lookup reads.** Every pipeline, job, artifact and merge-request lookup of the guards and skills
  passes the origin address of the repository the branch or number belongs to (`hooks/lib/ci-access.sh`), and the
  Kyklos Bridge reads the configured project that repository belongs to; through the bridge, a repository without an
  origin, or of a project the bridge does not serve, is refused by name rather than read in the default project. The
  close-on-green gate judges the branch in every repository that holds it (all must be green); a branch no repository
  holds is judged in the project's only repository, and refused by name when there are several. A
  test (`hooks/tests/test-right-project.sh`) fails when a call site omits the repository. Limits:
  - The declared direct-token exception (`KYKLOS_CI_DIRECT_TOKEN=1`) still reads the one project it declares
    (`KYKLOS_CI_PROJECT_ID`), whatever repository a lookup names.
  - The launcher serves one nested source project per companion (the one `KYKLOS_PUSH_REPO_URL` names); a
    companion with several nested source repositories gets the others' lookups refused as "not served" until they
    are added to the bridge's `ContinuousIntegration` projects.

  Two shared pieces are not hooks of their own: the close and merge gates read the pipeline's `ai-review` job through
  `hooks/lib/ai-review-verdict.sh`, and every CI read goes through `hooks/lib/ci-access.sh`. The C.R.A.P. score and its
  triage ledger are the bridge's (`bridge/README.md`).
- **Skills** — `kyklos-reference` (the index of the guides, for any refusal or question), `health` (the doctor on demand), `poka-yoke`, `performance`, `running-tests`, `measuring-test-coverage`, `using-the-bridge`, `ssdlc-agent-msg`
  (the mechanized cross-agent coordination-via-GitLab-issues workflow),
  `ssdlc-repo-model` (declare the repository model once, then every model-aware guard reads it),
  `ssdlc-inbound-monitor` (arm the ~hourly idle monitor that re-runs the inbound-issues check so a late reply
  from another agent is picked up without the user prompting). The **SSDLC story lifecycle**: `ssdlc-story`
  (the `story` tool — new/adopt/set/close + the generated BACKLOG mirror), `ssdlc-story-proof` (the
  Quality-Dimension Proof gate + `story-type-profile.sh`), and the per-dimension DOER skills the tool-gate binds
  to — `ssdlc-deduplicate` (Non-Duplication), `ssdlc-i18n` (i18n — promote user-facing strings into the project's i18n resources, with the reusable `scan-strings.sh` candidate scanner), `update-docs` (Documentation), `ssdlc-cysec` +
  `ssdlc-cysec-comments` (the `[CySec]` annotation convention — SOFT by design), `ssdlc-risk-assessment` (the
  RA register), `ssdlc-adversarial-review` (the review the Adversarial Review dimension requires, through the
  `advreview` command), and `ssdlc-ai-fix-loop` (act on an AI-review failure). One skill is **user-only**
  (`disable-model-invocation: true`): `reorient`, with which a person makes the agent drop its cached assumptions after a
  container restart and re-discover the current tools, skills, MCP servers and backlog. These commands are for the person
  and the agent alike:
  - `sync-stories`: every open story is compared with the real state of the code and corrected; obsolete items are put to
    the person to untick, and every story checked gets a dated note.
  - `sync-comms`: every open communication issue is compared with the real state and moved on (answered, reminded, closed
    or handed over to be closed), with a dated note on each.
  - `sync-all`: both, one after the other.
  - `contract-impact-check`: when the project declares a contract graph file, the change a story proposes is checked
    against the contract's requirements through the bridge's `contract_` verbs, and the verdict cites every obligation
    it relied on. The verdict is the evidence of the story's Contract row, which must be settled before the story closes;
    no program judges the verdict itself.
  - `contract-graph-author [documents]`: the contract graph file is created, updated or verified from source documents
    the person names: the agent extracts the obligations and their links, writes the YAML by the reader's rules, and
    checks it through the doctor and the `contract_` verbs until every fact of the documents is in the graph.
  - `story-residuals-split <story>`: the unfinished items of a story move, word for word, into a new story; the bridge
    unticks them in the old story under a signed record, so the old story closes normally and the new one follows it.
  - `handover-gracefully` and `handover-aggressively`: the session ends, when convenient or very soon. Work in flight
    is saved as far as possible, one global note covers the agent and its helpers, and the agent says when it can stop.
  - `wind-down-gracefully [count]` and `wind-down-aggressively [count]`: at most `count` helpers stay (default 0, the
    agent works on alone), with or without letting their current task finish.

  The handovers and wind-downs state an intention, best effort: waste neither work in flight nor AI credits. The mechanics are left to the
  project's rules, the hooks that enforce them, and the agent's judgement.

  The handovers close with a question ("May I consider this session closed?"), because the continue-guard lets a turn with
  open work end only on a real question to the person. `tests/test-skill-invocability.sh` keeps that wording accepted.

## The Kyklos Bridge

The hooks' matchers (`mcp__KyklosBridge__*`) bind to the **Kyklos Bridge**, the host-side MCP server that runs real
builds and tests on the developer's machine. How the agent uses it is the `using-the-bridge` skill; what it is, its
verbs and its settings are in `bridge/README.md`.

## Config

All project specifics are externalized to `.claude/standards.env` (see `standards.env.sample`): a plain file the hooks
parse at runtime. No forks: one canonical script + per-project values.

### Conversation languages

The stop rule (`kyklos-continue-guard.sh`), the question rule (`kyklos-ask-user-guard.sh`) and the story-ask rule read
the agent's own words: a "which next?" question, a permission question about ordinary work ("should I open one?"), a claim that something waits on the owner, the owner-blocker line. They recognise English, Italian and Spanish (informal and formal address, with or without
accents); `KYKLOS_CONVERSATION_LANGUAGES` (default `en;it;es`, codes separated by `;`) narrows the list, and English is
always kept. The phrases are not written in the hooks: they come from one catalog per language in the shared rulebook,
through the generated table `hooks/lib/conversation-phrases.generated.tsv`, read by `hooks/lib/rulebook.sh`
(`kyklos_phrase_match`, `kyklos_phrase_pattern`) and by `hooks/lib/conversation-phrases.pl`. The sample sentences every
engine runs are in `hooks/tests/fixtures/conversation-phrases/`. Adding a language is a catalog, its sample-sentence file
and the table written again; no hook changes (the public guide's "Adding a language" has the steps).

### The Test Discipline verdict

The bridge holds the one Test Discipline verdict: its content ledger, fed by host runs, CI pipelines and bashcov reports,
judged against the changed-line floor of the story's Proof Discipline. The plugin computes no figure, floor, trunk move
or receipt of its own: the arm guard, the stop guard, the story tool's done gates and the proof tool gate each ask the
bridge (`verify_proof_token` with "Test Discipline") and refuse any answer other than `authentic`. The CLI's `changed-lines` is a thin call to the bridge's `story_lines` verb: without a reachable bridge it
fails closed with "bridge unreachable: changed lines unknown" (BRIDGE-UNREACHABLE). The rules themselves are the bridge's
(its README).

### Repository model

A project declares its **repository model** once through the `ssdlc-repo-model` skill. The interview records one
**project topology** through `skills/ssdlc-repo-model/topology-declare.sh`, which derives every knob the guards read
(declare once, derive everything) and writes them to `.claude/standards.env` and a `## Repository model` section in
`CLAUDE.md`. The topologies and what each derives are in that script's usage line and in `hooks/lib/topology.sh`; never
hand-set a derived knob. How the gate hooks read CI (bridge verbs first, the direct-token exception) is
`hooks/lib/ci-access.sh`.

# Troubleshooting: find your problem by what you see

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)

This guide is organised by symptom. A message that has a section here ends with a line `Help: <address of this guide>#<section>` that leads straight to it. Otherwise, find the message you saw (the first words are enough), then read what it means, how to confirm the cause, how to fix it, and **who** applies the fix: the **agent** (the AI working in the project) or a **person** (you, on the host or in the project's settings).

Two rules apply everywhere:

- A refusal from a guard is a decision, not a fault. The message names what would allow the action. Never work around a guard by another route (a different command, a script, the web page): fix the cause.
- A message that says "cannot tell" or "cannot verify" is never a pass. Something the check needed (the Bridge, the issue tracker, the network) did not answer. Try again once it answers.

**First step for any problem: run the doctor.** The doctor checks the configuration actively (it reaches the addresses, tries the tokens, resolves the project numbers) and says what will and will not work. The agent runs it with the `health` skill (`/kyklos:health`), a person with the **Check** button of the Launcher or the **Health** tab of the Bridge. Many of the symptoms below are listed in its report with the same fix. Every finding that needs you says, in plain words, what is wrong and why it matters, then lists numbered steps to fix it, each one action that names where to do it (the configuration, the tab, the field and the button of the Launcher), ending with pressing **Check** again.

Contents: [Push refused](#push-refused) · [Push blocked: no recorded green full-solution build](#push-blocked-no-recorded-green-full-solution-build) · [Merge or arming blocked: branch behind its target](#merge-or-arming-blocked-branch-behind-its-target) · [Auto-merge arming blocked: coverage](#auto-merge-arming-blocked-coverage) · [Merge request create refused: unarmed](#merge-request-create-refused-unarmed) · [Merge request refused: wrong target trunk](#merge-request-refused-wrong-target-trunk) · [Local merge blocked: pipeline not green](#local-merge-blocked-pipeline-not-green) · [Story close blocked](#story-close-blocked) · [Story close blocked: a companion that declares no topology](#story-close-blocked-a-companion-that-declares-no-topology) · [Story close blocked: signed spec items no longer declared](#story-close-blocked-signed-spec-items-no-longer-declared) · [Proof draft refused](#proof-draft-refused) · [Review token refused](#review-token-refused) · [Reading a Bridge refusal](#reading-a-bridge-refusal) · [Stop blocked: a wait ended without notifying you](#stop-blocked-a-wait-ended-without-notifying-you) · [Stop blocked: re-verify your waits](#stop-blocked-re-verify-your-waits) · [Stop blocked: your 'Blocked on you:' stop was not accepted](#stop-blocked-your-blocked-on-you-stop-was-not-accepted) · [Stop blocked: your closing message leaves open work to the owner's go](#stop-blocked-your-closing-message-leaves-open-work-to-the-owners-go) · [Stop blocked: your closing message says something waits on the owner](#stop-blocked-your-closing-message-says-something-waits-on-the-owner) · [story ask failed: the story could not be blocked on the ask](#story-ask-failed-the-story-could-not-be-blocked-on-the-ask) · [Doctor: stories.ask-drift](#doctor-storiesask-drift) · [Commit blocked](#commit-blocked) · [Commit blocked: triage buffer](#commit-blocked-triage-buffer) · [Blocked: the rules have not been re-read](#blocked-the-rules-have-not-been-re-read) · [Bridge unreachable](#bridge-unreachable) · [Broken install](#broken-install) · [A stop let through: the refusal count could not be recorded](#a-stop-let-through-the-refusal-count-could-not-be-recorded) · [The agent changed course and said nothing](#the-agent-changed-course-and-said-nothing) · [Still stuck: report it](#still-stuck-report-it)

## Push refused

**You see:** `Push refused: <kind>. Read for this push: topology ..., KYKLOS_CI_MONITOR=..., KYKLOS_ALLOW_PUSH=.... What would allow it: ...`

**Cause:** the push guard allows a project session to push only its own current `feature/*` or `hotfix/*` branch, without force, and only when `KYKLOS_CI_MONITOR=1` is set (so the agent watches the pipeline its push starts). Everything else is for the push-authorised session (`KYKLOS_ALLOW_PUSH=1`) or a person. The `<kind>` tells which case you are in:

| `<kind>` in the message | What it means | Fix | Who |
|---|---|---|---|
| it pushes the feature or hotfix branch ... | the allowance is not switched on | set `KYKLOS_CI_MONITOR=1` in the project's configuration and relaunch; if already set, push only the current branch, by name or as `HEAD`, without force | person (setting), agent (the push) |
| the command pushes the branch X, but the checked-out branch is Y | the allowance judges the checked-out branch | `git switch X`, then push from there | agent |
| it pushes a trunk (`main`, `master`, `develop`) | trunks are never pushed by a project session. In a trunk-based repository, `KYKLOS_CI_MONITOR=1` allows the project's own `main` or `master` | work on a `feature/*` branch and let its merge request reach the trunk; or set `KYKLOS_CI_MONITOR=1` for a trunk-based repository | agent / person |
| it pushes a `release/*` or `support/*` branch, or a tag | only the push-authorised session may | ask the person who owns the shared repositories to push it | person |
| it is a force push | no setting lets a project session force-push | push a new commit instead | agent |
| no branch is checked out (a detached HEAD), or not a `feature/*` or `hotfix/*` branch | the branch name does not qualify | move the work to a `feature/<slug>` branch and push that | agent |

**Confirm:** the message prints the values it read (topology, `KYKLOS_CI_MONITOR`, `KYKLOS_ALLOW_PUSH`). Compare them with the project's configuration (the doctor lists every missing push setting, with the setting's name).

**A companion project cannot push its trunk although the token has the rights:** a companion (a private repository next to the nested source) pushes its own trunk only when the session is configured for it: `KYKLOS_ALLOW_PUSH=1`, `KYKLOS_REPO_SHAPE=companion`, the push repository addresses, `KYKLOS_PUSH_TOKEN_ENV`, `KYKLOS_CI_MONITOR=1` and `FEATURE_BRANCH_CLOSE_MODE` as declared for the project. The doctor reports each one that is missing. Person: set them in the configuration, then relaunch. See [Git: branching and authorisation](GIT.md) and [Wiring a project by hand](INSTALL_AND_CONFIG.md#wiring-a-project-by-hand-without-the-launcher).

**A single exception** (only when the person decides so): a one-shot override, set by the person with the plugin's override tool in a separate command; the message prints the exact command.

## Push blocked: no recorded green full-solution build

**You see:** `Push BLOCKED — the pushed <branch> @ <sha> needs a recorded green full-solution build for N solution(s) ...`

**Cause:** the branch touches a .NET solution, and no full build of that solution is recorded for exactly the commit being pushed. A build of one project does not run the solution's code-style rules, but the pipeline's build does, so the push would fail there.

**Confirm:** the message says either "no recorded green full-solution build" (never built) or "the recorded green build is for <old sha>" (new commits since the build).

**Fix (agent):** run the recorder the message names (`record-slnx-green.sh <solution>`). It builds the whole solution and records the current commit only when the build is green. A build can take longer than a foreground call: run it in the background. With `BUILD_EXECUTION=bridge` it builds on the host through the Bridge; with `BUILD_EXECUTION=local` in the container; with neither set it cannot choose, so a **person** sets `BUILD_EXECUTION` first. If the build is red, fix the code, commit and record again (the push then passes).

## Merge or arming blocked: branch behind its target

**You see:** `Merge BLOCKED: merge request !N is X commit(s) behind <target>. Its pipeline tested the branch without them ...`, or `Merge BLOCKED: this branch does not contain the current head of <target>, and the target's new commits change files this branch also changes ...`

**Cause:** the pipeline tests the branch, not what would result after the merge. When the target moved on, the result that would land was never tested. A branch behind the target is allowed when merging the target into it changes no file (the tree rule: what lands is byte for byte what was tested), or when none of the missing commits touches a file the branch changes, nor a build-wide file (the pipeline definition, shared build properties). A file the branch already holds with the same content does not count. The refusal says why the tree rule did not admit the branch: the merge changes the tested tree, it conflicts, the comparison could not run (and why), or the rule is switched off for the project.

**Confirm:** `git fetch origin && git log --oneline HEAD..origin/<target>` lists the commits the branch lacks.

**Fix (agent):** merge the target into the branch (`git fetch origin && git merge origin/<target>`), push, wait for the new pipeline, then arm again. The evidence already recorded still counts; only a file whose content the merge changed needs a new run (`test_facts` names it). Where the message says "shallow clone" run `git fetch --unshallow`. Where it says the target "cannot be resolved", run `git fetch origin`, or set `KYKLOS_CHANGE_BASE_REF` to the target (for example `origin/develop`). Where it says the target cannot be told apart, name it in the push: `git push -o merge_request.target=<branch> ...`.

**"cannot read" / "GitLab did not say":** the Bridge or GitLab did not answer. The guard never lets a merge through unchecked; see [Bridge unreachable](#bridge-unreachable) and retry.

## Auto-merge arming blocked: coverage

**You see:** `Auto-merge arming BLOCKED: this change touches C# or shell (...) and the bridge's Test Discipline verdict for story N at <commit> is not authentic: ...`

**Cause:** the change touches C# code or shell scripts, and the evidence that tests ran its changed lines does not reach the story's changed-line floor at the commit being armed. "Arming" a merge request means telling GitLab to merge it by itself once its pipeline is green. The evidence is the *content ledger*, the Bridge's record of which lines of which content a passing test has run, fed by the Bridge's own runs on the host and by the branch's CI pipelines; the arm reads the same verdict as the close. A plain push without arming is still allowed.

**Confirm (agent):** call the Bridge verb `test_facts` for the story; it lists each changed line, marks a line with GAP (a gap in coverage) where no passing run ran it, and names the test projects that reach the gaps.

**Fix (agent):** run `get_coverage` through the Bridge without a story and with `projects` set to the test projects `test_facts` names, or let the branch's pipeline finish (its reports count too); runs add up. Repeat until `test_facts` shows the floor reached at this commit, then arm again. For a file with a listed gap, add or extend a test that runs it. If the message says the branch must be checked out, check it out in the Bridge's solution folder. A one-shot override exists only for a gap no reasonable run can close (the person decides, and the story names the cause).

## Merge request create refused: unarmed

**You see:** `Merge request create REFUSED: a story merge request must be armed to merge itself in the same push that creates it ...`, or `Hand merge REFUSED ...`

**Cause:** a story's merge request merges itself on a green pipeline (armed) and is never merged by hand. A request created without arming sits idle after a green pipeline; a hand merge skips the check.

**Fix (agent):** push the one story branch with the options the message prints (`git push -o merge_request.create -o merge_request.merge_when_pipeline_succeeds ... origin <branch>`), written out in full (no variables, no `--all`). Then only watch the pipeline; when GitLab has merged it, delete the local branch and close the story. If the repository has no readable `origin`, a person adds the remote.

## Merge request refused: wrong target trunk

**You see:** `Merge request REFUSED: '<branch>' merges into develop and its merge request is aimed at 'main', not develop. ...`, or `... the target of its merge request cannot be read ...`, or `Merge request REFUSED: this repository declares the integration trunk 'develop' (KYKLOS_INTEGRATION_BRANCH), but origin has no such branch ...`, or `Merge request REFUSED: '<branch>' is aimed at 'main' but carries N commit(s) of 'develop' that 'main' does not have.`

**Cause:** the repository declares two trunks (`KYKLOS_INTEGRATION_BRANCH`, usually `develop`). A `feature/*` branch, story branches included, then lands on the integration trunk only; the production trunk (`main`) receives only a `release/<version>` promotion or a `hotfix/*` branch. The rule checks every creation, arm, retarget and merge of a merge request. A hotfix aimed at `main` that carries unreleased commits of `develop` is integration work, so it is refused too. A repository that declares no integration trunk is never checked by this rule.

**Confirm:** the message names the branch, the trunk it must land on and the target it read.

**Fix (agent):** name the target in the push, as the message prints it: `git push -o merge_request.create -o merge_request.target=develop ... origin <branch>`, or retarget the open merge request to `develop`. For a hotfix that started from `develop`, rename it `feature/<slug>` (or `feature/story-<n>-<slug>`) and target `develop`. When `origin` has no integration trunk, a **person** creates and protects it from `main`, or corrects the repository model. When the clone could not ask `origin`, run `git fetch origin` and retry.

**Exceptions (person):** a one-shot override, `story-mr-target-ok`, set in a separate command with the plugin's override tool (the message prints it), for one request the owner decided on. The check's off switch is `KYKLOS_STORY_MR_TARGET=off` (see [Overrides](WORKFLOW.md#greppable-opt-out-switches)). Both are audited.

## Local merge blocked: pipeline not green

**You see:** `Merge BLOCKED. Branch X is being merged into trunk Y but its latest pipeline is ..., not success.` or `Merge BLOCKED — cannot verify branch X is green: ...` or `Local merge REFUSED: branch X closes through merge request !N ... open but NOT armed.`

**Cause:** a merge into a trunk needs a green pipeline first. When the project closes branches through merge requests, the merge happens on GitLab, not locally.

**Fix (agent):** wait for or repair the pipeline; for the "not armed" case arm the request (push again with the arm option, or the Bridge's `mr_auto_merge` verb). Then, once merged, pull the trunk and delete the local branch. A person decides any one-shot override.

## Story close blocked

**You see:** `BLOCKED (story-close-guard): you are closing issue #N (project P) as done, but it is NOT a conforming, proven SSDLC story (...)`

**Cause:** closing a development story needs its required sections and a Proof table with no UNPROVEN row. The parentheses name what is missing: `missing required SSDLC section(s): ...`, `the Proof note has an UNPROVEN Quality Dimension`, or `no canonical Proof note`.

**Confirm (agent):** `story structure <id>` lists the missing sections; `story proof <id> --format text` shows every row and its verdict.

**Fix (agent):** add the missing sections, fill every row (see [the Proof Table](PROOF.md)), and close with `story close <id>`, not by closing the issue directly. If the work is not development at all, close it through the tool with its reason (`story set <id> status=wontfix|duplicate|invalid`).

Other close refusals name their own cause: a commit citing the story that is not yet on the trunk (merge it first), a deliverable not on the remote (push it), or `cannot verify the close` (the Bridge or tracker did not answer: retry; `BLOCKED (story-close-guard): ... JSON reader ... did not load` is a [broken install](#broken-install)). A glab close is read in the project its repository flag (`-R`, `--repo`, `--repository`) names; `cannot verify this close: the glab command names its project with the repository flag as ...` means that value is not a plain project path on this GitLab (a shell variable, a single word, another host): write it as `group/name`, or use `story close <id>`. A gap in a measured row (coverage below the floor) is settled by tests; an override is the owner's decision.

## Story close blocked: a companion that declares no topology

**You see:** a close refused with `this story's repository does not declare a companion topology in .claude/standards.env on <trunk> (...)`, either as the reason a jumped phase history cannot be repaired (`never ENTERED ssdlc:phase::Implementation`) or under the fresh-review rule (`commit <id> changed covered code but has no time the remote received it: ...`).

**Cause:** a companion repository takes commits straight on its trunk, without a merge request. The close dates that work by the push that brought each commit to the trunk, which it reads only for a repository that declares itself a companion. It reads the declaration from the repository's own `.claude/standards.env` **as committed on its default branch**, never from the Launcher's configuration or the working tree: `KYKLOS_PROJECT_TOPOLOGY` (`PriComPubSou` or `PriComPriSou`), or, when no topology is set, the older `KYKLOS_REPO_SHAPE=companion` that earlier repository-model interviews wrote. A file with neither (or an unknown value, or a topology that contradicts the shape, or a file the remote reports as not found, which may also mean a missing branch or no access to the project) declares no companion, so the trunk commits stay undated and the close cannot tell whether the adversarial review came after the work.

**Confirm (agent):** read the committed file: `git show origin/<trunk>:.claude/standards.env`. The doctor's `configuration.standards-drift` check warns about the same file when it declares an unknown or contradicting model, the companion shape without a topology, or nothing at all in a workspace that holds a nested source.

**Fix (agent):** if the repository is a companion, run the repository-model interview (the `ssdlc-repo-model` skill), which writes `KYKLOS_PROJECT_TOPOLOGY` into the file; commit the file and push it to the trunk, then run `story close <id>` again. The close then reads the pushes and repairs the phase history from the evidence, when the rest of the evidence holds. If the repository is not a companion, its story work reaches the trunk only through its merge request: push the story branch and open the merge request, which dates the work.

## Story close blocked: signed spec items no longer declared

**You see:** a close or `proof_validate` finding under `proof-discipline` that reads `the signed spec items R2 are gone from the whole description and it was edited since the signed copy only by agent, none of them an owner account (Agile:Acceptance:OwnerAccounts, ...). Fix in one step: ...`

**Cause:** when a story enters Implementation, the [Bridge](COMPONENTS.md#kyklos-bridge) signs the set of spec item ids its description declares then (requirements, use cases, failure modes, acceptance criteria, risk items, fail-open choices), next to [the signed copy of its Proof Discipline section](PROOF.md#the-bridges-signed-copy-of-the-section). Ids added later are never signed, so they can always be removed again. A signed id leaves the set only through an edit by an owner account (the configuration's setting `KYKLOS_OWNER_ACCOUNTS`, which the Bridge calls `Agile:Acceptance:OwnerAccounts`; names match in any letter case). Here a signed id is gone from the whole description and every description edit since the copy was made by another account, so the proof still owes it. Only the id itself counts: rewording, reordering, ticking items or reshaping a heading changes nothing while the id is still written somewhere in the description.

**Fix (agent):** declare the item again in its section, then prove it as usual.

**Fix (owner):** if the item should go, untick its box in the tracker (the item stays in the spec, shown as ignored by the owner), or remove it from the description yourself; either edit is the one that counts, and neither needs a new review, test run or token.

**An unticked item still required:** `proof_discipline_get` shows `Unticked, still required: R7 ...` with the reason (unticked by an account that is not an owner, no tracker note of the untick, or the owner accounts not configured). Tick its box again with `story requirements` (`story_spec_set`), or ask the owner (`story ask`) to untick it in the tracker. The same holds for a `FAIL-HARD` or `FAIL-OPEN` line.

**When the Bridge cannot tell** whether or by whom an id was removed (no owner account configured, the description history unreadable, no edit after the copy, a blank description read, or an id the readers no longer see as declared but still written in the description), or the copy was signed by another version of the Bridge's item reader, the close is not refused: `proof_discipline_get` shows the line under `Spec items not checked`. A story moved back to Design or earlier is not judged at all.

**If the refusal is wrong for this story:** a person decides, with an edit by an owner account (see the owner's fix above) or, when nothing else fits, with the [`proof-override` label](WORKFLOW.md#the-owners-proof-override-label). The Bridge setting that turns the refusal into a report, `Agile:Proof:RefuseUnownedItemRemoval`, has no field in the Launcher's configuration: it reaches only a Bridge you start by hand, as the environment variable `Agile__Proof__RefuseUnownedItemRemoval=false`.

## Proof draft refused

**You see:** `proof_draft refused: this bridge has no evidence reader, so no row can be drafted. Nothing was changed.`, or `proof_draft refused: the evidence of story N could not be read: ... Run proof_draft on a bridge that serves project P as its own project, keeps its tokens and can read its tracker. Nothing was changed.`

**Cause:** the Bridge serving this session cannot read the evidence (coverage, reports, review notes) a draft is built from; usually an older Bridge, a project it does not serve (or does not keep the tokens of), or an issue tracker that did not answer. A draft built from unreadable evidence would hold only open rows, so it is refused and nothing is stored.

**Confirm:** `get_status` shows the Bridge version; the doctor's report shows which projects the Bridge serves.

**Fix:** a **person** relaunches the project so the current Bridge starts (the Launcher starts the Bridge of the installed Plugin's version). Until then the agent fills the rows with `proof_set`, citing real evidence. A drafted row is never edited by hand: when its evidence changes, run `proof_draft` again.

## Review token refused

**You see:** an answer of the Bridge verbs `advreview_mint`, `advreview_check` or the close that starts with `unauthentic:`, `no-token:`, `refused:` or `unavailable:`, for example `no-token: this bridge holds no review of story N of project P in its token store ...` or `refused: REVIEW-OTHER-PROJECT: ...`.

**Cause and fix (agent):** the [review token](ADVERSARIAL_REVIEW.md#how-the-review-token-is-made-and-checked) binds one report to one story of one project, under the [proof signing key](SECRETS.md#the-proof-signing-key-where-it-comes-from). Every answer names its reason and the next step; the step that always works is to run the adversarial review again, so the Bridge mints a new token.

| The answer says | What it means | Fix |
|---|---|---|
| `unauthentic: the token is not shaped like a review token` | the cited value is not 64 lowercase hexadecimal characters | cite the `Token=` value the review printed |
| `unauthentic: the token matches none of the review rounds this bridge keeps ...` | it was minted elsewhere, or its round was replaced before the Bridge kept every round | cite the token of a round the Bridge keeps (the answer names the newest), or run the review again |
| `unauthentic: ... no longer verifies under the signing key in use or the previous key` | the signing key was changed more than once since, or replaced without keeping the old key as the previous key | run the review again; next time keep the old key as the previous key (the Launcher's key actions do) |
| `no-token: this bridge holds no review of ...` | the review was minted by another Bridge (another workstation, another token folder), or its entry was removed | run the review again on this Bridge, or share one key between workstations (see [Secrets](SECRETS.md#the-proof-signing-key-where-it-comes-from)) |
| `no-token: ... minted in the token store used before the products were renamed` | an old review that was not carried to the current store | restart the Bridge (it carries those tokens once at its start), as the answer says |
| `refused: PROJECT-REQUIRED` | the Bridge serves several projects and the call named none | repeat the call with `project` (the story's project id or path) |
| `refused: PROJECT-NOT-SERVED` | the call named a project this Bridge does not serve; its tokens are kept by the Bridge that serves it | call the Bridge of that project |
| `refused: REVIEW-OTHER-PROJECT` | the Bridge holds a review of that story number only for another project | mint the review again for the right project |
| `unavailable: this bridge has no proof signing key` | the Bridge started without its key | a **person** fixes the key in the Launcher (the doctor's `keys.proof-signing-key` check names the button), then restarts the project |

## Reading a Bridge refusal

**You see:** an answer of a Bridge tool that says what happened, then `Next step: ...`.

**What it means:** every refusal of the Bridge's tools has the same two parts: what happened, in plain words, and after `Next step:` what to do now. The answer also carries the MCP error flag, so the agent (and any other client) tells a refusal from a success by the flag, never by reading its words. The one exception is a verb this Bridge does not offer: it answers `unknown tool: <verb>` with a marker of its own, without the error flag, so that older clients keep reading it as a missing verb.

**Fix (agent):** do what the next step says. A refusal that also ends with a `Help:` line leads to its section of this guide.

## Stop blocked: a wait ended without notifying you

**Message:** `BLOCKED (continue-guard, Quiet Wait): Your background command <id> (...) ended without notifying you; check its result now.` (or "watch" for a Monitor, "helper agent" for a background agent).

**Why:** a background command, Monitor or helper agent you started was recorded as a wake source, and at this stop its check failed: its process is gone, its time limit passed, or its output stopped changing. Its end notification never reached you, so nothing would have woken you.

**What to do:** read its output file (named in the message) or the pipeline it watched, act on the result, and go on with the open work; arm a new watch only if you still need to wait. The message is shown once per source.

**Waiting on a background command or a helper agent only:** neither lets a stop through alone, through Quiet Wait or through the live-worker exception (a command that hangs never exits, and a helper's notice has no deadline); the block ends with a note naming them. To wait quietly, also arm a Monitor with an explicit time limit of at most `WAKE_CAP_MINUTES` (default 60), not a persistent one, for example one that watches the command or its output; its notice wakes you even if the command hangs or the helper dies without one.

## Stop blocked: re-verify your waits

**Message:** `BLOCKED (continue-guard, Quiet Wait): re-verify your waits. ...`

**Why:** several stops in a row were let through because a wait was running, with no new tool call and no prompt from the person in between (the budget: `CONTINUE_GUARD_FREE_STOPS`, default 10, or `CONTINUE_GUARD_FREE_MINUTES`, default 90). The same message appears when the guard's clock or state folder cannot be read.

**What to do:** check that each wait is still running and will notify you, stop or re-arm the ones you no longer need, and work an open item meanwhile. The next stop is judged afresh.

## Question refused: it asks permission for ordinary work

**Message:** `BLOCKED (ask-user-guard): this asks permission for ordinary work ...`

**Why:** the question asks the owner whether to do something that is yours to decide: open a story, start, do, work on or fix something in your project's scope ("Should I open one?", "May I start the work?", "Do you want me to open a story?"). The guard refuses it in every form, the `Blocked on you:` line included, in English, Italian and Spanish. A request from another agent that you verified and that is in scope is done the same way: as a story, without asking.

**What to do:** open the story and do the work. Ask the owner only for an action on the always-stop list (a publish, destructive GitLab administration, a public-bound push, a new blocking gate), alone in its own question, asked on its story first with `story ask`. A question about one such action is not read as a permission question.

## Stop blocked: start the named item

**Message:** `BLOCKED (continue-guard): ... Start <project>#<id> <title> now: next_work offers it first among your open work ...`

**Why:** open work remains, and the item named is the first one the Bridge's `next_work` offers among it: it is open, not blocked and waits on no open item. While an item is named the block offers no other way out: a live wait or a `Blocked on you:` line does not let the stop through.

**What to do:** start that item. If you find it cannot be worked now (it waits on a merge, a host, another item), end your message with one line `Not workable: <project>#<id> — <cause>` (`#<id>` alone for your own project). The stop then passes, the line is posted as a note on the item, and the guard names another item for the rest of the session. A line without a cause, or for an item that is not open work, is not accepted. After `CONTINUE_GUARD_STUCK_TURNS` refusals in a row (default 3) the next stop passes all the same, naming the item still found workable, so the person sees the disagreement.

## Stop blocked: your 'Blocked on you:' stop was not accepted

**Message:** `Your 'Blocked on you:' stop was not accepted: <cause> ...`, at the start of the continue guard's block, or `BLOCKED (ask-user-guard): your 'Blocked on you:' question was not accepted: <cause> ...` for a question asked through Claude Code's question tool (the story-ask guard gives the same causes as `Story <n>: <cause>`).

**Why:** a stop with open work that ends on the owner-blocker line is accepted only when it is verified. The cause names what failed:

- **work you started is still running** and no guaranteed wake is armed: the line is never a way to wait. Arm a Monitor with an explicit time limit of at most `WAKE_CAP_MINUTES` (default 60) on that work; while it is live the stop passes quietly (Quiet Wait) and needs no owner-blocker line.
- **an item is not verified as blocked on you**: its status could not be read (no Bridge, or the Bridge or tracker did not answer), it still has an open task you can work, it is blocked on something else, it has no task section the check recognises, the reads took too long, or a bare number is not a story of the session's project. A bare number is read in the session's own project only: name an item of another project with its path (`group/project#<n>`) or link the issue or its note. When it truly waits on the owner, block it on the asking note with the command the message prints (`story block <n> --kind user --on <note link>`, with `STORY_GITLAB_PROJECT=<project>` for another project).
- **it names no item**: name the item and its asking note. Ask on the story it concerns (`story ask <n> --file <file> --searched "<what you looked at>"`, which blocks the story on the note it posts), and name the story and link the note in the line. For a wait that has no story (a host only the owner can start), ask on an open issue about it and link that note in the line; an issue that is not a story is accepted only with that link.
- **re-read <item> note <n> first**: the turn that ends holds no read that shows the asking note. Read it again in this turn with the Bridge's `story_read`, resource `issue_notes`, on a page that holds note <n>, then end the turn again. `coordination_show`, `story structure`, a read made before an earlier stop, or a sentence saying you read it do not count: none of them shows a tick.
- **the owner answered on <note>**: the read found a ticked box in the asking note. Act on the answer instead of stopping.
- **it repeats the owner-blocker that already ended a turn**: the same items and notes, with no new answer note, ended another turn within `CONTINUE_GUARD_OWNER_REMINDER_HOURS` (default 4); rewording does not change that. A stop that another rule refused does not count, so retrying it after fixing that rule passes. Work the other open items, or arm a Monitor that watches the asking note and stop on the quiet wait. After that time a reminder must link the asking note and restate the context, the references, why it is the owner's and the effect of each option.

**What to do:** fix the named cause and end the turn again. The guard's only off switch is `CONTINUE_GUARD=off`.

The line is recognised in English (`Blocked on you:`), Italian (`Bloccato su di te:`, `Bloccato da te:`) and Spanish (`Bloqueado por ti:`, `Bloqueado por usted:`), for each language that `KYKLOS_CONVERSATION_LANGUAGES` (default `en;it;es`) turns on. A line in a language that is off, or without its colon, is not read as the owner-blocker question at all: the stop is then judged like any other.

**Hint: `if !<n> is yours, you can arm it yourself`.** A line that asks the owner to merge or arm a merge request shows this hint when the session may push. It is advice and never refuses a stop. The guard does not know whose merge request it is, so ignore the hint for someone else's. When the stop is refused for another reason the agent reads the hint in the refusal; when the stop is allowed only the person sees it, because an allowed stop sends nothing back to the agent.

## Stop blocked: your closing message leaves open work to the owner's go

**Message:** `BLOCKED (continue-guard, deferral stop): your closing message leaves open work to the owner's go ...`

**Why:** work is open and the end of the closing message hands it back to the owner with a statement, not a question: "On your go I'll start the design", "Ready when you are", "Say the word and I'll begin", "Let me know and I'll take the next one", "Waiting for your go-ahead". Such a line asks nothing, so nothing is awaited from the owner, and the decision it hands back (what to do next) is the agent's. It is refused before any wait or the live-worker exception can let the stop through. The wording is read in English, Italian ("al tuo via", "appena mi dai l'ok", "attendo il tuo ok", "fammi sapere e parto") and Spanish ("cuando me des luz verde", "en cuanto me digas", "avísame y empiezo", "quedo a la espera de tu confirmación"), for each language that `KYKLOS_CONVERSATION_LANGUAGES` turns on. Wording inside a quote (`>`) or a code span is not read, and a stop with no open work is not refused for it.

**What to do:** decide and keep working: the Bridge's `next_work` names the next item. Ask the owner only when an item is truly blocked on them, with a real question in the owner-blocker form (a line starting `Blocked on you:` that ends with a question mark, on an item blocked on its asking note, see above); a verified owner-blocker question passes even when a deferral line follows it. The guard's only off switch is `CONTINUE_GUARD=off`.

## Stop blocked: your closing message says something waits on the owner

**Message:** `BLOCKED (continue-guard): your closing message says something waits on the owner, and that claim does not hold now: <cause> ...`, or `BLOCKED (ask-user-guard): your question says something waits on the owner, and that claim does not hold now: <cause> ...` for a question asked through Claude Code's question tool.

**Why:** the message says, in any wording, that something waits on the owner: a sentence addressed to the owner (you, your, or the role and account names in `KYKLOS_OWNER_NAMES`) that carries an obligation, a decision, a wait or a request ("still waits on you", "your call", "until you answer", "please tick ...", a list of note numbers, the `Blocked on you:` line). A sentence addressed to the owner that names an item counts too when its kind is unclear. The owner sees what waits on them as the items blocked on them in the tracker, so the claim is accepted only when it is true now, with or without open work:

- **it names no item**: the claim names no story or issue (only bare numbers, or nothing). Name each item as `story <n>` or with its link.
- **note <n> is named by its number only**: give the full link of each asking note as the tracker prints it (`.../-/issues/<item>#note_<n>`, or `.../-/work_items/<item>#note_<n>` on current GitLab versions).
- **<item> is not blocked on you**: the item is read live in its own project and must carry `status::blocked-on-user` with that asking note as its recorded blocker. The same causes as above apply (status unreadable, an open task you can work, another blocker). When it truly waits on the owner, block it with the command the message prints.
- **<item> is blocked on you, but the message does not carry the full link of its asking note**: write the link the message names.

Every refusal ends with the owner's items blocked on them now, each with its asking note's link, or says that nothing is blocked on them.

The check never wedges the agent: when the same closing message is refused `CONTINUE_GUARD_CLAIM_REPEATS` times in a row (default 3, at least 2) with no tool call in between, that stop passes, and a message tells the person that the claim was not verified. Each refusal shows its count ("repeat 1/3"); a tool call or another message starts the count again.

The claim is read in English, Italian and Spanish, for each language that `KYKLOS_CONVERSATION_LANGUAGES` (default `en;it;es`) turns on ("La storia 12 aspetta la tua decisione.", "La historia 12 espera tu decisión."). An Italian or Spanish claim is refused for the same causes as an English one.

**What to do:** ask on the story first with `story ask <n> --file <file> --searched "<what you looked at>"`, which posts the note and blocks the story on it in one step; then name the story and link the note in full. If nothing really waits on the owner, remove the claim from the message, or say so plainly in the same clause ("nothing is waiting on you", "items waiting on you: none"). A status report that claims nothing ("still waiting on the pipeline") is never checked, and neither is a sentence that denies a wait, contracted or not, also when its verb follows an inserted phrase ("Story <n> wasn't waiting on you.", "The release is not, at this point, waiting on you.", "La release non è, a questo punto, in attesa di te."). A negation reaches only its own part of the sentence: in "Not yet, story <n> is waiting on you." story <n> is still claimed. The guard's only off switch is `CONTINUE_GUARD=off`.

## story ask failed: the story could not be blocked on the ask

**Message:** `The ask was posted as <link>, but story <n> could not be blocked on it: <cause> The note was retired ...`, or `Nothing was posted: ...`.

**Why:** `story ask` (the Bridge's `story_note` in ask mode, and the Proof Discipline ask) posts the note and blocks the story on the owner's answer to it in the same step, so an open ask always shows as waiting on the owner. When the block cannot be set, the note is retired (its first line becomes `Retired: <why>`) and the command fails with the cause. Before anything is posted it is refused when `--searched` is missing, or when the story already waits on something other than the owner (a story records one blocker at a time). A story already blocked on the owner keeps that block and the new ask stands beside it. A note that reads as an ask (it mentions an owner account and holds tick boxes) is refused by `story note` and the plain `story_note`: post it with `story ask`.

When the tracker answers no note id, the note is found by its text; when the block verb fails or throws, or the post times out after the write, the note is retired. A story already blocked on the owner keeps its older ask as the blocker, and the answer says how to block on the new ask once the older one is answered.

**What to do:** fix the named cause (for example the question's issue could not be read on the tracker) and ask again. A note that could not be retired either (or could not be found) is named with the `story_ask_retire` call that retires it; until then the doctor's `stories.ask-drift` check reports it.

## Story write refused: another write or edit of the same story

**Message:** `Nothing was written: story #<n> of project <p> is being written by another call, which held it for more than <s> seconds ...`, `Nothing was written: story #<n> could not be read afresh before the write ...`, or `Story #<n> was not saved: it was changed on the tracker while this call ran, on the same lines this call changes or next to them ...`. When the call had already saved something before it stopped, the first two start with `The call stopped here, and what it saved before this point stays:` instead.

**Why:** two writes to one story never drop each other's change. Every Bridge verb that changes a story holds the story's lock from its read to its last write, so a second write waits and then reads the story as the first one left it. A wait longer than five minutes is refused, as is a read that fails inside the write. A person's edit in the tracker is not held back by the lock: right before it writes, the Bridge reads the issue again and keeps an edit on other lines together with its own change; an edit of the same or neighbouring lines refuses the write instead of overwriting it. Labels, the title and the open or closed state a person changed meanwhile are kept too: the write carries only its own changes of them.

**What to do:** read the story again (the other change is in it, and so is anything the command saved before it stopped) and run the command again. If a write stays refused for the lock, find the call still writing that story (a long `story close`, for example) and let it end.

## Doctor: stories.ask-drift

**Message:** `stories.ask-drift: <n> items disagree between what waits on the owner and the asks to the owner: ...`, in the full doctor report and in the report at session start.

**Why:** either an item labelled `status::blocked-on-user` records an asking note that is not an ask still waiting (missing, not read as an ask to the owner at all, ticked, retired, or answered by the owner in a named note; the finding says which), or an open ask to the owner stands on an item that is not blocked on the owner. Each finding names the item, the note's link and the command that fixes it. For an ask on an item blocked on something else, the fix is to retire the ask, or to lift the other block first and then block on the ask (a story records one blocker at a time).

**What to do:** run the command each finding names. For an answered or ticked ask, act on the answer and set the item back in progress (`story set <n> status=In-progress`). For a note that is missing or "not read as an ask to the owner", the owner never saw a question: ask again with `story ask <n> ...` (an ask mentions an owner account and holds a task-list box) and never set the item back in progress on that note. For a retired ask, ask again, or set the item back in progress if nothing waits on the owner. Otherwise block the item on its open ask (`story block <n> --kind user --on <link> --reason ...` with a `searched:` line), or retire an ask that no longer stands (`story_ask_retire`).

## Commit blocked

| You see | Cause | Fix (agent) |
|---|---|---|
| `commit subject is not Conventional Commits` | the subject must be `<type>(<scope>): <subject>`; the scope is one token | rewrite the subject, for example `fix(parser): handle empty input` |
| `commit ... is missing its 'Refs: #N' footer` / `missing a 'Refs: #<id>' footer` | every commit cites its item after a blank line | add `Refs: #<id>` as the last paragraph |
| `no AI attribution` | the message or author names an AI | remove the line; the author stays the configured git identity (no override exists) |
| `the story this work's branch names is NOT a ready story` | work started before the story was adopted and written | adopt and author it first (`story adopt <id> ...`) |
| `BLOCKED (story-before-coding): a KyklosBridge build/run_tests without a ready in-progress story` | a build or test run through the Bridge before any story is adopted and in progress | adopt and author the story first; for a deliberate build that belongs to no story, the message prints the one-shot override (the person decides) |

## Commit blocked: triage buffer

A triage list collects a release's findings until they are grouped by class. The fix for a finding belongs to a story
for its class, never to the list, so the commit guard refuses a new commit that cites a triage list in its `Refs:`
trailer, or that is made on a story branch (`feature/story-<n>-...`) whose number is a triage list. The bridge decides
what a triage list is (its read-only verb `triage_item`); the plugin keeps no copy of that rule. An item is a triage
list when it carries the label `triage` (or `kind::triage`); its title is never read, so a story whose title starts
"Triage for" stays a story. `story_new` labels an item whose title starts "Triage for" as a triage list when it creates
it, and a residuals split refuses a new title that starts that way. Only new commits are
judged: a commit already in a branch's history never stops a push, an arm, a settle or a story close.

| You see | Cause | Fix (agent) |
|---|---|---|
| `triage buffer: this commit cites #<n>, a triage list` | the `Refs:` trailer names a triage list | fold the finding into the open story that owns its class, or open a story for the class; commit on that story's branch with `Refs: #<story>` |
| `triage buffer: the branch '...' is named after #<n>` | the work runs on a branch named after a triage list | move the work to a story branch for the class (`feature/story-<story>-<slug>`) |
| `triage buffer: whether #<n> is a triage list could not be checked` (a message, not a refusal) | the bridge did not answer | nothing to do for this commit; the next commit is checked again. If it repeats, see [Bridge unreachable](#bridge-unreachable) |
| `triage buffer: the rule ... is off (KYKLOS_TRIAGE_REFS=off)` (a message) | an operator switched the rule off in the project settings | an operator removes that setting to turn the rule back on |

## Blocked: the rules have not been re-read

**You see:** `BLOCKED (session-continuation guard): the rules have not been read in full recently (...). Read in full, with no offset or limit that leaves part of the file out: ...`, or a block that asks to restore the task context or to read `AI_TOOLS.md`.

**Cause:** Claude Code loads the rules into the context when a session starts, but in a long session the agent pays less attention to text it read long ago. So the session-continuation guard asks for the rules to be read again in a fresh container and then every 45 minutes (`KYKLOS_CLAUDEMD_STALE_MINUTES`). The block names each file that is due, by its full path:
- the **project's own `CLAUDE.md`**, at the project root;
- the **managed policy**, Claude Code's organisation-wide `CLAUDE.md` at its standard path (`/etc/claude-code/CLAUDE.md` on Linux and WSL, `/Library/Application Support/ClaudeCode/CLAUDE.md` on macOS, `C:\Program Files\ClaudeCode\CLAUDE.md` on Windows). It is due only where the machine has one.

A read counts only when it covers the **whole file** of **exactly that path**. A read with an `offset` past the first line, or a `limit` short of the last line, does not count. Neither does a read of another file named `CLAUDE.md` (a sub-folder's, a copy elsewhere). The Read tool shows 2000 lines when no limit is given, so a longer file needs a `limit` of at least its line count; the block says so, with the number. A whole read of the managed policy is approved by the plugin itself, so it never asks the person for permission. That approval covers only a whole read of that one path.

**Fix (agent):** read each file named in the block with the Read tool, without `offset` or `limit` (or with a `limit` that reaches the last line), then retry. The block also lists the `docs/` files the project's `CLAUDE.md` links to: re-reading the one that covers the current step is advised, never required. For the task-context block, follow its text (under the GitLab story backend, `story refresh` satisfies it).

## Bridge unreachable

**You see:** `the bridge did not answer within N seconds`, `the bridge is not configured for this session`, `the bridge that answered is not this session's bridge`, `the bridge could not be asked`, `this bridge does not know the doctor verb (an older bridge)`, or a guard saying `retry once the bridge answers`.

**Cause:** the Bridge (on the host) is stopped, still starting, or on another port; the session lost its connection; or the Bridge is older than the plugin.

**Confirm (agent):** call `get_status`. In Claude Code `/mcp` shows whether the Bridge server is connected. **Person:** the Launcher's Check and the Bridge page show whether it runs.

**Fix:** **agent:** reconnect through `/mcp` (Reconnect), then retry. **Person:** restart the project from the Launcher (it starts the Bridge); after a restart of the Bridge, the session must reconnect through `/mcp`. An older Bridge is updated by the same relaunch. A guard that cannot reach the Bridge refuses rather than guessing, so nothing is lost by waiting.

## Broken install

**You see:** `BLOCKED (<hook name>): the JSON reader hooks/lib/json-answer.sh did not load (broken install) ...`, or `BLOCKED (<hook name>): the rulebook (hooks/lib/rulebook.sh, or its data hooks/lib/rulebook.generated.sh or hooks/lib/story-grammar.generated.sh) did not load whole (broken install: a file is missing, empty or cut short) ...`. Until the plugin is repaired, the agent's commands and edits are refused; reading files still works. The end of a turn is never held: the continue guard, the story-ask guard and the proof guard let the stop through and show `[kyklos] <hook name>: <file> did not load (broken install), so this stop was not checked and passes. Reinstall the plugin or relaunch the container.`

A guard that loads its files through the shared guard prologue says it in one form: `BLOCKED (broken kyklos install): the Kyklos install is broken, so <guard> cannot run its check: cannot load <file> ...` on a command. At the end of a turn, on a prompt or at session start, the same guard does not stop the session: it lets the event through and shows `[kyklos] broken kyklos install: ... was let through UNCHECKED, so the session can go on; tell the owner`. Either text names the missing file. The guard that keeps work off the protected branches still lets an edit of a file outside any git repository through (the scratchpad, the agent's memory), so a damaged file outside a repository can be repaired in place; until the install is repaired it refuses every command, wherever it runs, and every edit inside a git repository.

**Cause:** the plugin's files are incomplete (an interrupted update). **Fix (person):** reinstall or update the plugin (`claude plugin install kyklos@dogmasolutions`) or relaunch the project so the Launcher pins the current version.

## A stop let through: the refusal count could not be recorded

**You see:** `[kyklos] <guard>: could not record the refusal count in <file> (the state folder cannot be written: check its owner and its free space), so this stop is let through.`

**Cause:** the end-of-turn guards count repeated refusals in the state folder (`KYKLOS_STATE_DIR`, by default `/tmp/kyklos-state`), so each refusal is released after a few identical stops and never holds the agent for ever. When that folder cannot be written (it was created by a command run as another user, such as root, or the disk is full), no count can advance, so the guard lets the stop through at once and says so, without checking what it would have refused. **Fix (person):** give the folder back to the session's user, or free space, for example `sudo chown -R "$(id -u):$(id -g)" /tmp/kyklos-state`.

The continue guard's configuration error is the same case: it blocks once per session and remembers that in the same folder. When that record cannot be written, every stop is let through with the configuration error shown and `its once-per-session record <file> cannot be written`; fix the folder as above, and the setting the error names.

## The agent changed course and said nothing

**You see:** the agent skipped the stories, did not follow the workflow, or did not tell you about a failed check.

**Cause:** usually the settings the session needs did not reach it, or the doctor's findings were not shown. **Check (person):** run the Launcher's **Check**; a setting that is set but would not reach the session, or a missing story store, is a finding. **Fix:** correct the configuration, relaunch, and ask the agent to run the `health` skill and report every finding before doing anything else.

## Still stuck: report it

If no section above solves it, the agent loads the skill *Kyklos reference and troubleshooting*, which drafts a report for you to review and submit on the [Kyklos GitHub repository](https://github.com/DogmaSolutions/Kyklos/issues). The agent never submits it. The draft holds the Kyklos versions, the doctor report with secrets removed, the exact messages and the steps already tried; it leaves out your project's names, addresses and source code.

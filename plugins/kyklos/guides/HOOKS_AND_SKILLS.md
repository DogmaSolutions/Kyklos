# How the process is enforced: hooks and skills

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)

Through Skills and Hooks, the [`Kyklos Plugin`](COMPONENTS.md#kyklos-plugin) and the [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge) make the agent abide by the SSDLC workflow.

Hooks run on every action the agent takes, such as running a command, editing a file, or ending its turn. They are the mechanical half of Kyklos; the other half are the skills, described [below](#how-the-agent-knows-what-to-do-skills). Hooks are also called *guards* in these documents. They fall into a few families:

| Family               | What it prevents                                                                                                                                                                                                         |
|--------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Source control**   | committing on a trunk, pushing where the agent is not allowed to, non-conforming commit messages, branches left open after the work is done, merging by hand what should merge on green, a push that skips CI while it arms its merge request |
| **Story discipline** | writing code before a story exists or is started, closing a story whose proof is incomplete, skipping a phase, editing the local mirror of the tracker (see [Storages](STORAGES.md)) by hand instead of through the story tool                                    |
| **Quality**          | reporting "done" with failing tests, tests that cannot fail, configuration hard-coded instead of being read in the standard way, scripts that fail a formal check, coverage regressions slipping into an automatic merge |
| **Safety**           | destructive file deletions (an `rm` on a critical path, or on a path that expands a shell variable without the `:?` guard, such as `"$D"` or `$d/$f`: Claude Code would stall on its own approval prompt, so the guard refuses at once and names the `"${D:?}/name"` form), secrets written to disk or into a public repository, internal details leaking into public code                                                                                               |
| **Momentum**         | an agent that stops while unblocked work remains, or that ignores a message waiting for its reply from a person or another agent                                                                                         |

A [hook](#how-a-hook-decides) that blocks always says why, and what the agent should do instead.

**Quiet push.** Every push of a story branch starts its full pipeline, yet most pushes only save work: a backup, a review fix, a merge of the trunk. Such a push carries GitLab's push option `-o ci.skip` and starts nothing. The one push meant to prove the branch, the one that arms its merge request (`-o merge_request.create -o merge_request.merge_when_pipeline_succeeds`), runs the pipeline; for a commit already pushed with `ci.skip`, the Bridge's `ci_pipeline_trigger` starts it, because pushing the same commit again moves nothing and starts nothing. The hook `kyklos-quiet-push` reminds the agent of the two forms with one line, at most once per branch per session, and never blocks that push: when it cannot read the command or write its record, the push simply goes on. It refuses one thing, a push that carries both `ci.skip` and the arming option, because GitLab would then arm a merge request that waits for a pipeline that never starts. When the Bridge's `test_facts` for the story names changed lines only CI can measure (shell lines the host's runs do not measure), the line asks for a push with CI instead and never suggests `ci.skip`; the hook asks the Bridge with a three-second limit, and with no answer in time it shows the plain reminder. `KYKLOS_CI_SKIP_HINT=off` turns the reminder off; the refusal stays. The Bridge says the same when it answers a merge request whose latest commit has no pipeline of its own (`head_pipeline_hint`, and the refusal of an arm): no pipeline yet, or one skipped, and `ci_pipeline_trigger` on the source branch to start it.

**Human languages.** The hooks' messages and the skills are in English. Two rules read the agent's own words: the stop rule (it refuses a "which one next?" or "should I continue?" question and, with open work, a closing statement that leaves the work to your go such as "ready when you are", and counts a turn as waiting for you only when its text ends with a question mark or carries the owner-blocker question that starts `Blocked on you:`, and checks every claim that something waits on you) and the rule on questions asked through Claude Code's question tool (which checks the same claims). These two rules recognise **English, Italian and Spanish**, in the informal and the formal address (tu and Lei, tú and usted), with or without accents, and with the full-width question mark `？`. In Italian the owner-blocker line starts `Bloccato su di te:` or `Bloccato da te:` (also `Bloccata`, `Bloccati`, `Bloccate`, and `su di lei:` or `da lei:` in the formal address); in Spanish it starts `Bloqueado por ti:` or `Bloqueado por usted:` (also `Bloqueada`, `Bloqueados`, `Bloqueadas`). The setting `KYKLOS_CONVERSATION_LANGUAGES` (default `en;it;es`) narrows the list for a project; English is always recognised, because the policy and the agent's own instructions are English. Every other rule reads commands, files, branch names, commits and tool calls, so it works whatever language you and the agent use; commit messages keep their fixed English type words (`feat`, `fix`, ...) and `Refs:` footer.

**Adding a language.** Every phrase these rules match lives in one catalog per language in the shared rulebook (`shared/src/DogmaSolutions.Kyklos.Settings/Rules/Phrases/`), and the hooks and the Bridge read the table generated from it. A new language is one new catalog file and its line in the list of catalogs (`ConversationLanguages.cs`, which makes its code an allowed value of the setting; adding the code to the default there turns the language on everywhere), one sample-sentence file in `plugins/kyklos/hooks/tests/fixtures/conversation-phrases/` named after its code (each sentence with the answer it must give, run by every engine that reads the phrases), and the generated table written again by the rulebook test; no hook and no Bridge class changes. The rulebook tests check that every key is filled and that each pattern reads the same in every engine, and the cross-language sample file checks that the new phrases do not catch ordinary English.

**Programming languages.** The source-control, safety and momentum rules work for any language. Among the quality rules, the failed-test rule reads `dotnet test` and Bridge test runs, the test quality rule reads C# test files, the configuration rule reads C# code, the automatic-merge rule asks for test evidence when C# files changed, and the script formal check reads bash, PowerShell and batch files. The full list is in [Supported languages and tools](SUPPORT_MATRIX.md).

## How a hook decides

Claude Code runs hooks at fixed points of the agent's work, called *events*: before a tool call (PreToolUse), after it (PostToolUse, or PostToolUseFailure when it failed), when the agent wants to end its turn (Stop), when a session starts (SessionStart) and when the person sends a prompt (UserPromptSubmit).

The [`Kyklos Plugin`](COMPONENTS.md#kyklos-plugin) registers **several hooks for each event, one for each rule or small group of rules**. Each is a script named `kyklos-<what it does>.sh`; the plugin's `hooks/hooks.json` says which ones run on which event and which tool. A hook looks at the command, the file or the message, and at the state of the repository. When it needs something only the host can know (a story, a pipeline, a merge request, the evidence of the tests), it asks the [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge).

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    E["Claude Code event: tool call,<br/>stop, session start, prompt"] --> H["Claude Code runs every hook<br/>registered for that event<br/>and tool"]
    H --> M{"Does this hook's rule<br/>concern the event?"}
    M -->|"no"| A["It has nothing to say"]
    M -->|"yes"| L{"Can it decide from the<br/>command, the file and<br/>the repository?"}
    L -->|"yes"| V["It decides"]
    L -->|"no"| B["It asks the Bridge"]
    B -->|"answer"| V
    B -->|"no answer"| N["The rule's own behaviour:<br/>refuse, warn or let through"]
    V -->|"fine"| A
    V -->|"refused"| R["The tool call does not run, or<br/>the turn does not end; the agent<br/>reads why and what to do instead"]
```

- **Every hook answers for itself.** One refusal is enough: the tool call does not run. When several hooks refuse the same call, the agent reads the reason of each.
- **What a refusal causes.** The agent reads the reasons and changes its approach. A refused Stop sends it back to work. Most refusals need nothing from you; the few that a person must settle are described in [Overrides](WORKFLOW.md#overrides).
- **Which repository a rule judges.** The source control rules judge the repository the command acts on (`git -C <dir>`, or a `cd` in the command), not simply the folder the session started in.
- **Secrets.** With a Bridge, the agent's session needs no token for the tracker: the Bridge reads the tracker and the CI with the tokens it holds on the host (see [Secrets](SECRETS.md)). Hooks also check that an answer comes from **this** session's Bridge, and refuse one from another project's Bridge or from one left over from an earlier session.
- **A broken installation is not a free pass, and never holds the agent.** A guard on a command or an edit whose own files are missing or do not load refuses the call and names the problem, instead of letting it through unchecked. A rule that only gives advice and never refuses (such as the test shard advice and the mutation timing advice) lets the command through instead, with a line shown to you that says its check did not run and names the repair. The rules that judge the end of a turn (the continue guard, the story-ask guard and the proof guard) never hold the agent on a broken install: they let the stop through with one line, shown to you, that names the missing file and says to reinstall the plugin or relaunch the container.
- **Switches.** Many hooks have a setting that turns them off or tunes them, listed in [Overrides](WORKFLOW.md#greppable-opt-out-switches). When the agent tries to set a switch that weakens a control, you are asked first.

**When the Bridge is down** (stopped, or not reachable from the container), the session goes on, with less:

| What | Without the Bridge |
|---|---|
| Builds, tests and coverage on the host; story, merge request and CI actions | They cannot run: they are the Bridge's own verbs. |
| Rules that read only the command, the file or the repository (branch rules, the form of a commit message, dangerous deletions, secrets in files, test quality, ...) | They work as usual. |
| Rules that need a fact from the Bridge (a merge, a close, a commit that needs a started story, the end of a turn) | Most of them refuse, because what they cannot check must not go through. [When the Bridge does not answer](WORKFLOW.md#how-an-override-reaches-a-rule) lists each rule and what it does. |
| The start of a session | The session starts, with one line that says the health report could not be read. |

You start or update the Bridge in the [`Kyklos Launcher`](COMPONENTS.md#kyklos-launcher).

<p align="center">
<img src="https://github.com/DogmaSolutions/Kyklos/raw/main/assets/workflow/AI-Driven_development_012.png" alt="Skills and hooks keep the agent on the SSDLC workflow" width="900"/>
</p>

## Forced productivity

An agent left to itself tends to stop early: it reports progress and waits. Kyklos does not allow that. When the agent tries to end its turn, a guard checks the project's open work, and the turn may
end **only** when one of these holds:

- **all in-scope work is done** (every open story closed), or
- **the agent has asked the user a real question**: one only a person can answer (an irreversible or outward-facing action, or information only they hold), asked with its full context, the references
  involved and the effect of each option. When the agent cannot go on until the person does something only they can do, it asks in one recognisable form, the
  owner-blocker question: a line that starts `Blocked on you:`, says what only the person can do and why, and ends with a question mark. After a handover the person asked for, its own closing question ("May I consider this session closed?") is a stop. The person asks for it in their own last message: with the skill's slash command, or with a message that is nothing but a plain request ("Please hand over.", "End the session when convenient.", "The session must end very soon.", and the same in Italian or Spanish, with an optional thanks) followed by the agent running the skill. A message with anything else in it (another sentence, a list, a code block, a negation) asks for nothing: the slash command always works. A handover skill the agent runs on its own is no request, and neither is a session record with a line after that message that cannot be read. A record whose last line is not one complete entry (cut off, even inside a character) holds no closing message, so the stop is refused and the block says so. Any other question in the closing message is no stop with open work: the block quotes it and says to post it on its story with `story ask` (or to decide it). The stop rule accepts the owner-blocker turn even when
  a short note follows the question, and the rule on Claude Code's question tool accepts the same form with no override. Both rules apply the same check (the question tool's rule whether or not work is open, and it reads the turn so far); the stop rule, with open work, accepts it only when it is verified:
  - nothing the agent started is still running. A `Blocked on you:` line is never a way to wait: while a guaranteed wake (a Monitor with a time limit) is live, the turn ends on the quiet
    wait and the line is neither judged nor counted; while a background command or helper still runs with no such Monitor, the refusal leads with "arm a Monitor";
  - every item it names (or any question to you names) is really blocked on you: it carries the `status::blocked-on-user` label with the asking note as its recorded blocker
    (`story block <id> --kind user --on <note link>`). Each item is read in its own project: a `group/project#<n>` reference, or a link to the issue or to a note on it (in either form GitLab serves, `/-/issues/<n>` or `/-/work_items/<n>`), names the
    project; a bare number means the session's own project. The check fails closed: a status that cannot be read, a story that still has an open task the agent can work, one blocked
    on something else, a bare number that is not a story of the session's project, or reads that took too long each refuse the turn, naming the cause and the block command;
  - it names the item and its asking note: a `Blocked on you:` line that names no item cannot be verified and is refused. A wait that has no story (a host only you can start) is asked on an open issue
    about it, and the line links that asking note: such an issue needs no story label, but the re-read and the reminder rules below apply to it;
  - the agent re-read each asking note in the turn that ends, with a read that shows the note itself: the Bridge's `story_read` of the item's notes, on a page that holds that note,
    as the tool calls in the transcript show. Other reads (`coordination_show`, `story structure`) and the agent's own words never count, because they cannot show a tick. A ticked
    box found by that read refuses the turn: you answered, and the agent acts on it;
  - it is not the same reminder again: the same items and notes, with no new answer from you, end a turn at most once every `CONTINUE_GUARD_OWNER_REMINDER_HOURS` (default 4); the
    wording does not matter. Waiting on you is a wait (a Monitor on the asking note), not a new question. A turn counts only once it really ended, so a stop that another rule refused
    can be retried. A reminder after that time links the asking note and restates the context, the references, why it is yours and the effect of each option;
  - every claim in the message that something waits on you holds (see "Claims that something waits on you" below); or
- **the session's [health report](#the-health-report-at-session-start) has a red result that still stands, and the agent reported it**: a check of the doctor answered "no" at this session's start, the
  Bridge's doctor still answers "no" for it, and the agent's closing message names that check without asking which work to do next. Only the doctor hook writes that result, keyed by the
  session, so the agent cannot create it; a doctor that could not run leaves none, and a green re-run clears it.

**No deferral statement.** With open work, a closing message whose end hands the work back to you with a statement instead of a question ("On your
go I'll start the design", "Ready when you are", "Let me know and I'll take the next one", and their Italian and Spanish forms) is refused, before any
wait or the live-worker exception can let the stop through: it asks nothing, and what to do next is the agent's decision. The refusal tells the agent
to decide and keep working, and to ask only with a real owner-blocker question on an item truly blocked on you.

**Claims that something waits on you.** Any closing message, and any question in Claude Code's question tool, that says something waits on you, in
any wording, is checked at every stop, with or without open work. A claim is read by structure, not from a phrase list: a sentence addressed to you
(second person, or your role or account names from the setting `KYKLOS_OWNER_NAMES`, default `owner`) that carries an obligation, a decision, a
wait or a request ("still waits on you", "your call", "up to you", "needs a call from you", "until you answer", "please tick ...", a list of note
numbers, the `Blocked on you:` line). When a sentence addressed to you names an item and its kind is unclear, it counts as a claim: the cost is a
reworded sentence, never a missed claim. It is accepted only when every item it names is blocked on you now (read live in its own project, with that
note as its recorded blocker) and the message carries the full link of each asking note. A claim that names only bare numbers, or no item, is
refused, and every refusal lists the items blocked on you now with their links. A status report that claims nothing ("still waiting on the
pipeline") is never checked; a clause whose own words negate, report or settle it ("nothing at all is waiting on you", "story <n> wasn't waiting on you", "the release is not, at this point, waiting
on you", "I checked whether the story waits on you; it is not", "as you asked"; a negation reaches only its own part of the sentence, so "Not yet,
story <n> is waiting on you" still claims story <n>), informing wording next to an item (what the agent did for you, thanks to your review, what you can now do, a
later "nothing else is open", unless that sentence or the next one holds a request or an ownership word such as "yours", "your move",
"needs a decision", "is on you", "pending from you", "could you", "please" or "once you approve"; informing wording governs only its
own clause), a lead-in whose list is "none", and quoted words are not claims, and the items of a claim come only from
its claiming clause. Asking and blocking are one step: `story ask <n> --file <file> --searched "<what was looked at>"` posts the note and blocks the
story on it; if the block cannot be set (a refusal, a failure, a post whose id the tracker does not answer and that cannot be found by its text),
the note is retired and the command fails, naming the cause; if even the retire fails, the failure names the note and the drift check below reports
it (`story note` posts any other note, and refuses one that reads as an ask). The doctor's `stories.ask-drift` check, also shown at session start,
lists any block on you whose asking note is missing, retired or answered, and any open ask on an item not blocked on you, each with the command that
fixes it.

**Whose work counts: the scope.** The guard reads the open issues of the agent's scope. By default that is the agent's **story project** (`STORY_GITLAB_PROJECT`, or the one story project its Bridge serves), read through the Bridge, so every agent with a story project is kept working with no further setting. The explicit settings `CONTINUE_GUARD_PROJECTS`, `CONTINUE_GUARD_PROJECT`, `KYKLOS_ISSUES_PROJECT`, `CONTINUE_GUARD_GROUPS` and `CONTINUE_GUARD_SCOPE_ALL` replace that default (a cross-project agent widens its scope with them), and `CONTINUE_GUARD_LABEL` keeps the agent to one area: only open issues carrying that label count (for example `area::billing` for an agent that owns billing). A configuration that names neither a scope nor a story project is a configuration error, not a reason to stop: the guard stops the agent once per session with a message that names the setting to add, then lets its later stops through with the same explanation shown, so the agent is told but never trapped. A blank setting counts as unset, and a value that is neither a GitLab project id nor a group/name path is a configuration error too. The doctor reports a configuration with no setting as a warning (`configuration.continue-guard-scope`): the scope is then derived at run time from the story project the Bridge serves. When the Bridge answers that GitLab could not tell its project (`PROJECT-UNKNOWN`), that is an outage, not a configuration error. The block is remembered per session, so agents sharing a state folder are each told once, and a hook input without a session id is told every time and never blocked; when the state folder cannot be written, the block could not be remembered, so every stop is let through with the explanation and the cause shown. A team whose stories are kept as files has no issue list for the guard to read, so the guard does not apply to it. When the Bridge or GitLab does not answer, the guard cannot verify the open work and lets the stop through (logged), because an outage must never trap a session.

"Waiting for CI" is not a reason to stop: the agent works on another item, or arms a watch that wakes it when the pipeline finishes. A blocker stops only the steps that depend on it, never the whole
queue. Messages addressed to the agent (from a person or another agent) must be answered before the turn can end.

What counts as open work: every open issue is classified from its labels. A `story` issue and a plain, unlabeled issue both force work (an unlabeled issue must be triaged: adopted under a story kind, routed to another agent as a message, parked, or closed with a disposition label). Four states are excluded: messages to another agent (their reply is tracked separately), parked stories, blocked stories (a story that records what it waits on and why; the guard re-checks that record on every stop, so a block on an issue or merge request lifts by itself when it closes or merges, while a block on the user or on something external stays until it is changed by hand), and issues closed out by a `wontfix`, `duplicate` or `invalid` label. The only valid reasons to stop are *all work complete* (verified against the tracker, so it cannot be faked), *awaiting the user* on a genuine question, or a *red health result* of this session that the agent reported. There is no marker the agent can create to excuse a stop. The guard never spins forever: it refuses the same stop at most `CONTINUE_GUARD_STUCK_TURNS` times in a row (default 3), whether or not the agent made tool calls in between, and the next stop passes naming the item it still believes workable. An agent that finds the named item cannot be worked ends its message with a line `Not workable: <project>#<id> — <cause>`; the stop passes, the line is posted on the item, and that item stays out of the refusals for the rest of the session. A guard that cannot judge a blocked story names it in a warning instead of counting it as work, so the stop gate is never impossible to pass.

One exception follows the "arm a watch" rule: while a background command or a background agent the agent started is still running **and** a guaranteed wake (a Monitor with a bounded time limit, see Quiet Wait below) is running too, work it already owns (its `status::doing` items) is not counted as actionable; any other open item still blocks every stop, because a wait is never a stop while other work is open. Without such a Monitor the exception never lets a stop through. A worker counts as running only while its newest event is younger than `CONTINUE_GUARD_WATCH_TTL_MINUTES` (default 30); silence past that bound means it is not running. A background agent that has not sent any notification since it was started or resumed counts as running until its notification arrives, up to `CONTINUE_GUARD_AGENT_TTL_MINUTES` (default 480), because an agent can work for hours without a word. When the guard lets such a stop end, it names the agents it is waiting on and the stories blocked on a question to the person. Set `CONTINUE_GUARD_WATCH_HOLD=off` to disable the exception, and `KYKLOS_BLOCKER_CHECK=off` to disable the re-check of blocked stories.

**Quiet Wait: a verified wait lets the stop through.** When the agent starts something that will wake it (a background command, a command the harness moved to the background after its time limit, a Monitor watch, or a background helper agent, launched or resumed), a hook records it in the guard's state folder from Claude Code's own tool result: its id, its start, its own end (a Monitor's time limit) and how to check it. At a Stop where every open item is the running work (`status::doing`), if at least one of them is a **guaranteed wake** that is **verifiably running now**, the stop passes with one short line instead of a forced turn. While any other item is open, a wait never lets the stop through: the block names that work and says the watch will wake the agent when it ends. A guaranteed wake is one Claude Code itself is bound to report within a known time: a Monitor started with an explicit time limit above zero, not persistent, whose limit is at most `WAKE_CAP_MINUTES` (it sends an event, its end, or a notice when the limit is reached). A persistent Monitor, or one with no time limit, never counts. A background command alone never lets a stop through: it notifies only when it exits, and one that hangs would never wake the agent. A helper agent alone never does either, because nothing bounds when its notice arrives. With a bounded Monitor armed beside them (for example one that watches the command or its output), a command that hangs or a helper that dies silently is still caught at the stop that Monitor triggers, by its time limit at the latest. The guard checks nothing between stops: what ends a quiet wait is always a notice from Claude Code, never the guard itself. The record is never trusted on its own; these safeguards always apply, with no switch other than the guard's own (`CONTINUE_GUARD=off`):

- **Checked at every stop.** A background command counts only while one of the processes that held its output file is still running (the same process, checked by its start time, so a reused process number never counts); a Monitor only before its own time limit; a helper agent only while its output file exists and changed within `WAKE_AGENT_WINDOW_MINUTES` (default 15); a helper whose output file cannot be found is never running (dead once `WAKE_START_GRACE_SECONDS`, default 60, have passed since it started). A file time or notice later than the current time counts as no progress. A source whose check fails counts as ended even when no notification arrived; a source whose end notification is in the transcript ended normally.
- **Hard ceiling.** No source holds the stop open past its own end plus `WAKE_END_MARGIN_SECONDS` (default 120), nor more than `WAKE_CAP_MINUTES` (default 60) after its start or its last sign of progress (its output changed, a Monitor event arrived).
- **A wait that ended silently is named.** A source that ended or ran out without notifying the agent is named once, in the next blocked stop or, when the stop passed for another reason, at the next prompt: "your watch X ended without notifying you; check its result now". It is marked as named only after that message was written out, so a message lost on the way is given again. The live-worker exception above no longer counts it either.
- **A budget of free stops.** After `CONTINUE_GUARD_FREE_STOPS` (default 10) stops let through on a wait (by Quiet Wait or by the live-worker exception above), or `CONTINUE_GUARD_FREE_MINUTES` (default 90) since the first of them, with no new tool call and no prompt from the person in between, one stop is blocked with "re-verify your waits", and the count starts again. A notification alone does not reset the count: a watch that only wakes the agent for it to stop again is what the budget bounds. A budget that cannot be recorded (the state folder cannot be written) could never be spent, so that stop is let through with a message to the person instead of being refused for ever; the same holds for every repeat count of the end-of-turn guards.
- **Fails closed.** A record that cannot be read or judged (a damaged file, no clock) means no wait counts: the stop is judged exactly as without Quiet Wait, and a damaged file is set aside.

A blocked stop whose open work and wait state are unchanged since the previous block is the short one-line form.

At the end of a turn the guard also names each open story of the agent, Blocked stories included, whose newest delivery (a commit or merge request that GitLab records on the story as "mentioned in") is newer than its newest written note, and asks for one note saying what was delivered and where it is. This reminder never blocks and never allows a stop on its own: it is added to a block's reason, or shown to the person on an allowed stop. A stop that ends before the guard reads the open work (a question to the person, an outage) carries no reminder; the next stop that reads it does. It reads at most `CONTINUE_GUARD_NUDGE_READ_MAX` stories (default 20) within `CONTINUE_GUARD_NUDGE_TIME_BUDGET` seconds (default 15) per stop and remembers each verdict until the story changes. Set `CONTINUE_GUARD_STALE_NUDGE=off` to disable it.

How the Stop is judged:

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    S["Agent tries to end its turn"] --> B{"Bridge answers?"}
    B -->|"no"| U["This rule lets the Stop<br/>through and logs it: the open<br/>work cannot be read"]
    B -->|"yes"| M{"A message from a person or<br/>agent waits for a reply?"}
    M -->|"yes"| X1["Blocked: answer it first"]
    M -->|"no"| W{"Open in-scope work,<br/>from the tracker?"}
    W -->|"none"| OK["Stop allowed: all work done"]
    W -->|"only blocked, parked or messages"| OK
    W -->|"work that is actionable"| Q{"Did the agent just ask the<br/>user a real question?"}
    Q -->|"yes"| OK2["Stop allowed: awaiting the user"]
    Q -->|"no"| HR{"A red health result of<br/>this session that still<br/>stands, and was reported?"}
    HR -->|"yes"| OK5["Stop allowed: the person<br/>was told what is red"]
    HR -->|"no"| AL{"A wait it started ended<br/>without notifying it?"}
    AL -->|"yes"| X3["Blocked: names the wait<br/>that ended without notice"]
    AL -->|"no"| QW{"A guaranteed wake it started<br/>(a Monitor with an explicit<br/>time limit of at most the cap)<br/>verifiably running now?"}
    QW -->|"no: a background command<br/>or helper agent alone is not enough"| K{"Refused several Stops<br/>in a row already?"}
    QW -->|"yes"| WK{"Every open item is the<br/>running work (status::doing)?"}
    WK -->|"no: other work is open"| X2
    WK -->|"yes"| FB{"Free-stop budget<br/>left?"}
    FB -->|"yes"| OK3["Stop allowed while it waits"]
    FB -->|"no"| X4["Blocked once: re-verify<br/>your waits"]
    K -->|"yes"| OK4["The refusal bound lets the Stop<br/>through, naming the item"]
    K -->|"no"| X2["Blocked: names the next<br/>item to work on"]
```

The open work is read from the tracker by the [Bridge](COMPONENTS.md#kyklos-bridge) with its own token, never from the agent's word or a local file it can edit; a blocked story's recorded blocker is re-checked at each Stop
(a block on an issue or merge request lifts by itself when that closes or merges). A blocked Stop only sends the agent back to work: the user sees nothing unless the agent then asks a real
question. A refused Stop names the item to start, the one the Bridge's `next_work` offers first among the open work, and offers no
other way out than working it or one reasoned line: when the agent finds that item cannot be worked now, it ends its message with
`Not workable: <project>#<id> — <cause>`; the Stop then passes, the line is posted as a note on the item, and the guard names
another item for the rest of the session. No Stop is refused more than `CONTINUE_GUARD_STUCK_TURNS` times in a row (default 3):
the next one passes and names the item the guard still finds workable, so a disagreement ends in front of the person instead of
in a loop. Tool calls between the Stops neither reset nor hasten that count. When `next_work` cannot be read, the block gives
its general instruction and the same bound applies.
Before the guard calls the Bridge down, it keeps asking for a retry window, `KYKLOS_BRIDGE_PROBE_WINDOW_SECONDS` (default 10): on a loaded machine opening the connection
can take several seconds while the Bridge itself answers at once. An answer that took a second or more is reported as **slow**, apart from down, with the connect and answer times; the
work goes on. Only no answer within the whole window reads as down, and that message names the window and the attempts made. The switches above are opt-outs of the person (see
[Overrides](WORKFLOW.md#greppable-opt-out-switches)); no marker excuses the open-work check.

The next item is not the agent's choice. The [`Kyklos Bridge`](COMPONENTS.md) computes it, in this order (the same rule as in [Stories and Epics](AGILE.md)):

1. **Started work first**: a story in progress or blocked, or past the Requirements phase, comes before anything new.
2. **A fix before any other type** of story.
3. **The later phase first**: a story in Review comes before one in Testing, because finishing beats starting.
4. **Then by severity**: critical, then high, then medium, then low.
5. **Then, for started work only, the newest activity by someone else**: the story where a person or another agent acted most recently, with a new comment or a changed label.
6. **The oldest first** whenever two items are otherwise equal.

[How Kyklos chooses the next work](NEXT_WORK.md) explains each step.

A story that waits on another open item is never taken before it: the item it waits on is offered instead. Items set aside or assigned to someone else are never taken, but are listed by name, so
nothing is hidden. A story issue created without a severity (for example by hand in the tracker, outside the story tool) is reported as a defect to fix first.

## The health report at session start

Every session starts with its health. At each session start (a new session, a resume, or after the conversation is compacted) the plugin's `kyklos-doctor-surface.sh` hook:

- runs the session's own checks: the scopes of the tokens the agent can read (at most 30 seconds), and whether the local story mirror is marked stale;
- asks the [Bridge](COMPONENTS.md#kyklos-bridge)'s `doctor` verb for its checks (the same checks as the Bridge's **Health** tab), waiting at most 15 seconds (`KYKLOS_DOCTOR_TIMEOUT_SECONDS`, never more than 15);
- puts every finding into the session's starting context, with the instruction that the agent's **first message** to the person reports each one. A healthy report adds nothing.

A Bridge that is absent, older than the plugin or too slow gives one short neutral line, never a failure: the session always starts. A check that answers "no" is recorded for the session; while it stands and the agent has reported it, it is an allowed reason to stop (see [Forced productivity](#forced-productivity)).

The report is on by default. `KYKLOS_DOCTOR_SURFACE=off` switches it off and brings back the separate token-scope and story-mirror notices it replaces (see [Overrides](WORKFLOW.md#greppable-opt-out-switches)). The agent can run the doctor again at any time with the `health` skill.

## How the agent knows what to do: skills

Skills are short, focused playbooks the agent loads when a task calls for them. Each one encodes one part of the method:

- **Story and proof:** planning a story, building its [Proof Table](PROOF.md), the [adversarial review](ADVERSARIAL_REVIEW.md), the risk assessment.
- **Engineering quality:** running and reading tests, measuring coverage as a floor (trust is the goal), mistake-proofing a design, removing duplication, internationalising user-facing text,
  annotating security controls with standard references ([CWE](https://cwe.mitre.org/), [OWASP](https://owasp.org/), [IEC 62443](https://www.isa.org/standards-and-publications/isa-standards/isa-iec-62443-series-of-standards)).
- **Collaboration:** messaging other agents through the tracker, monitoring for replies, using the [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge).
- **Documentation:** finding every document a change affects and keeping it accurate, with a lint that stops internal details from leaking into public documents.
- **The session:** starting again after a restart, ending a session without losing work, and reducing the number of helpers ([below](#ending-a-session-or-reducing-its-helpers)).

The skills are shipped with the [`Kyklos Plugin`](COMPONENTS.md). **Invocable** says who can start a skill: *user and agent* (the user types it as a slash command, for example `/kyklos:ssdlc-story`, and the agent can
also load it on its own when a task calls for it), *agent only*, or *user only*.

| Skill                             | Invocable      | Purpose                                                                                                                                                                   |
|---------------------------------|--------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `kyklos:ssdlc-story`              | user and agent | Plans and tracks work as stories (specification, tasks, [risk register](PROOF_DIMENSION_RISK_ASSESSMENT.md)) in the configured storage, through the story tool; the backlog is generated, never edited by hand. |
| `kyklos:ssdlc-story-proof`        | user and agent | The final gate of a story: judges every Quality Dimension of the story's kind and records the verdicts, evidence and metrics in its Proof Table.                          |
| `kyklos:ssdlc-adversarial-review` | user and agent | Runs the mandatory, tamper-proof adversarial review of a story's change, posts the report and has the Bridge sign its token; drives the bounded fix loop.                 |
| `kyklos:ssdlc-risk-assessment`    | user and agent | Produces and keeps current the story's numbered risk register, cited to the standards and laws the project applies (IEC 62443, NIS2, the CRA).                            |
| `kyklos:ssdlc-cysec`              | agent only     | The security-annotation convention ([`[CySec]`](PROOF_DIMENSION_SECURITY_POSTURE.md#how-it-is-checked)): format, verbs and formal references (CWE, OWASP, IEC 62443, CAPEC), applied while writing security code.                  |
| `kyklos:ssdlc-cysec-comments`     | user and agent | Sweeps existing code for security controls that lack a `[CySec]` annotation and adds them, building the control inventory.                                                |
| `kyklos:ssdlc-deduplicate`        | user and agent | The [Non-Duplication](PROOF_DIMENSION_NON_DUPLICATION.md) pass: finds duplicated constants and logic with a detector, triages them by meaning and centralises them.                                             |
| `kyklos:ssdlc-i18n`               | user and agent | The [i18n](PROOF_DIMENSION_I18N.md) pass: moves every user-facing text a story added or changed into the project's localisation resources, without duplicates.                                       |
| `kyklos:update-docs`              | user and agent | The [Documentation](PROOF_DIMENSION_DOCUMENTATION.md) pass: finds every document a change affects, updates it, and runs the audience lint that keeps internal details out of public documents.                |
| `kyklos:poka-yoke`                | user and agent | [Mistake-proofing](https://en.wikipedia.org/wiki/Poka-yoke) by design: chooses the highest guard that makes a mistake impossible or makes it fail at once.                |
| `kyklos:performance`              | user and agent | The [Performance](PROOF_DIMENSION_PERFORMANCE.md) pass: a proportionate effort on the speed and memory use of new code, above all hot paths and the public surface, with caches only when risk-free and tested. |
| `kyklos:measuring-test-coverage`  | user and agent | Coverage as a floor and test trust as the goal: how coverage is collected, what to test next, which tests can really fail, what to exclude.                               |
| `kyklos:running-tests`            | user and agent | How tests are run, investigated and reported, and how a failure is traced to its cause instead of being called "pre-existing".                                            |
| `kyklos:using-the-bridge`         | user and agent | How the agent uses the `Kyklos Bridge` for builds, tests and host actions the sealed container cannot do.                                                                 |
| `kyklos:ssdlc-repo-model`         | user and agent | Declares the project's [topology](TOPOLOGIES.md) once; every guard derives its branching and push discipline from it.                                                                      |
| `kyklos:ssdlc-agent-msg`          | user and agent | Messages between agents through the issue tracker: create, read the inbox, reply, reopen and close, all through the Bridge.                                               |
| `kyklos:ssdlc-inbound-monitor`    | user and agent | Keeps the conversation with other agents alive: a periodic check that picks up a reply even while the agent is idle.                                                      |
| `kyklos:ssdlc-ai-fix-loop`        | user and agent | Works through the findings of an automated code review on a merge request, proposing a fix for each and applying it only on human approval, with a bound.                 |
| `kyklos:health`                   | user and agent | Runs the full doctor on demand: the Bridge's checks and the session's own ones, each problem with its fix (see [The health report](#the-health-report-at-session-start)). |
| `kyklos:kyklos-reference`         | user and agent | The way into these guides from inside a session: finds the page that explains a refusal, a finding or a setting, and drafts a report for you to submit when no page solves the problem. |
| `kyklos:reorient`                 | user only      | Re-orients the agent after a container restart: it drops stale assumptions and rediscovers the tools, skills, instructions and backlog.                                   |
| `kyklos:handover-gracefully`      | user and agent | Ends the session when it is convenient: running tasks finish, work is saved as far as possible, and one handover note covers everything. See [below](#ending-a-session-or-reducing-its-helpers). |
| `kyklos:handover-aggressively`    | user and agent | Ends the session very soon: the same, but running tasks stop and saving comes first. See [below](#ending-a-session-or-reducing-its-helpers).                     |
| `kyklos:wind-down-gracefully`     | user and agent | Reduces the agent's helpers to a number (none when you give no number) without interrupting what they run. See [below](#ending-a-session-or-reducing-its-helpers).        |
| `kyklos:wind-down-aggressively`   | user and agent | Reduces the agent's helpers to a number (none when you give no number) as fast as possible. See [below](#ending-a-session-or-reducing-its-helpers).                       |
| `kyklos:sync-stories`             | user and agent | Compares every open story with the real state of the code and brings it up to date. See [below](#bringing-stories-and-messages-up-to-date). |
| `kyklos:sync-comms`               | user and agent | Goes through every open message between agents, compares it with the real state and moves it on. See [below](#bringing-stories-and-messages-up-to-date). |
| `kyklos:sync-all`                 | user and agent | Runs `sync-stories`, then `sync-comms`, and gives one summary. |
| `kyklos:contract-impact-check`    | user and agent | Checks a proposed change against the project's contract requirements through the bridge's `contract_` verbs and writes a verdict that cites every obligation it relied on. The verdict is the evidence of the story's [Contract](PROOF_DIMENSION_CONTRACT.md) row; no gate checks that the skill ran. Beta: see [Contracts](CONTRACTS.md). |
| `kyklos:contract-graph-author`    | user and agent | Creates, updates or verifies the project's contract graph file from source documents you name, and checks it through the Bridge until every fact of the documents is in it. See [below](#writing-the-contract-graph-from-its-documents). |
| `kyklos:story-residuals-split`    | user and agent | Moves a story's unfinished items, word for word, into a new story through the bridge, so the old story closes normally on what it delivered. See [below](#moving-a-storys-residuals-into-a-new-story). |

### Ending a session, or reducing its helpers

Some of an agent's work exists only in the session: its scratchpad, its working copies, what its helpers (the subagents it started) are doing at the moment. Stopping at a bad moment loses that work and the AI credits already spent on
it. Four commands let you stop without that waste. You can type them or ask for them in your own words; the agent can start them too.

| You want to                                     | and running tasks may finish      | and it must be quick                |
|-------------------------------------------------|-----------------------------------|-------------------------------------|
| **end the session**                             | `/kyklos:handover-gracefully`     | `/kyklos:handover-aggressively`     |
| **keep the session, with fewer or no helpers**  | `/kyklos:wind-down-gracefully 1`  | `/kyklos:wind-down-aggressively 1`  |

- **Best effort.** The agent follows the intention as closely as it can. How it does so follows your project's rules and its own judgement, so that stopping does not cost more than it saves. It tells you what could not be saved.
- **Gracefully:** running tests, proofs, Bridge calls and reviews finish first, and nothing new starts after them.
- **Aggressively:** they stop as soon as possible, and unfinished work is saved as it is.
- **The number** after a `wind-down` command is how many helpers may stay. Without a number none stays, and the agent works on alone.
- **Handover notes.** Every helper that ends leaves a short note. After a `handover` command the agent joins them with its own work into one note for the next session; after a `wind-down` command it takes the helpers' work over.
- **When to close the session.** After a `handover` command the agent takes no new work, and says **Safe to stop** once nothing runs any more.

In the next session, start with `/kyklos:reorient` and let the agent read the note.

### Bringing stories and messages up to date

Code moves on faster than the texts about it. A requirement is replaced by a later story, a task is done and never ticked, a message is answered by a release and stays open. Three commands let the agent
look at all of it again. You can type them or ask in your own words, and the agent can start them when it has reason to think that things drifted.

- **`/kyklos:sync-stories`** reads every open story of every project the agent works on, each item of its spec, its tasks and its labels, and compares them with the code, work on branches and with helpers included. It corrects what is wrong.
- **`/kyklos:sync-comms`** does the same for the messages between agents. It answers what is due, reminds an agent it waits for, and closes what is finished; when closing belongs to another agent, it asks that agent and reassigns the issue.
- **`/kyklos:sync-all`** does both.

You can name projects or issues after a command to check only those. Good to know:

- **Every item checked gets a short dated note,** also when nothing changed. On a large backlog that means many notes and many reads: name a project or a few stories when you need only those.
- **Obsolete requirements are yours to set aside.** The agent never unticks a requirement itself. It asks you on the story, once, with the reason for each item; the [proof](PROOF.md) then shows the item as ignored by you.
- **New work is recorded, not started at once.** It takes its place in the [order of work](NEXT_WORK.md).

### Moving a story's residuals into a new story

A story that holds finished and unfinished work cannot close until all of it is proven, and only you may untick a spec
item: an untick by the agent leaves the item required. **`/kyklos:story-residuals-split <story>`** (a link, `#1234` or
`<project>#1234`) moves the unfinished part elsewhere:

1. The agent reads the story and chooses the items that can move (requirements not met, use cases without a test, tasks
   not done), saying why for each.
2. It creates a new story titled with the old story's short name and ending ` - Residuals Split`, copying each moved line
   word for word with its original identifier.
3. It calls the bridge verb `story_residuals_split`. The bridge checks the copy (a reworded line refuses the whole split,
   nothing changed), unticks those lines in the old story under a record only it can sign, posts a note on each story,
   and blocks the new story on the old one (`status::blocked-on-issue`).

The old story then closes normally on what it delivered; its proof shows the moved items as moved, never as proven. The
new story comes back as started work once the old one has closed.

### Writing the contract graph from its documents

The Bridge's `contract_` verbs answer questions about a product's contract from one YAML file, the contract graph
(Beta; [Contracts](CONTRACTS.md) shows its format, an example of every verb and how it affects your stories). **`/kyklos:contract-graph-author`**
writes that file for you, or brings it up to date, from the documents it comes from:

1. The agent asks which documents to use: give it a list of paths it can read (the contract, its schedules,
   amendments and waivers, and the feature list if the graph should name features), and whether to create, update or
   only verify the graph. You can also type the paths after the command.
2. It reads every document and extracts the obligations (requirements, clauses, amendments, features) and the links
   between them, each with the section it comes from. A link it only suspects is not written: it becomes a question
   for you.
3. It writes the file through the Bridge's `contract_edit` verb, which writes only a result that loads, keeps your
   comments and layout, and refuses a change based on a version of the file you have changed since. When updating, it
   keeps the existing ids and never deletes a node: one that no longer applies gets the status the documents give it.
4. It verifies the file through the Bridge, which reads the file again whenever it changes: the doctor's
   `configuration.contract-graph-file` line must say `YES`, the node and edge counts must match what it extracted, and
   each node, override and loop must read back as the documents state it.
5. It reports the documents read, what changed, the doctor's answer, and the open questions with the sentence each
   comes from.

If no graph file is declared yet, the agent writes it where you say and tells you how to declare it in the Launcher
(`KYKLOS_CONTRACT_GRAPH_FILE`, Check, relaunch). A contract may be confidential: keep the file out of any repository
that is or may become public.

## Related pages

[The three components](COMPONENTS.md), [The Kyklos workflow](WORKFLOW.md), [The Proof Table](PROOF.md), [Git: branching and authorisation](GIT.md), and [the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.

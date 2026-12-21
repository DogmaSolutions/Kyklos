# Scenario 2: A project with CI, where a person pushes

[← Back to the WORKFLOW](WORKFLOW.md) · [README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)

> Before we explore the workflow and rules of this specific scenario, this is a memento of [the cardinal rules of the Kyklos SSDLC workflow](WORKFLOW.md):
> - Rule 1: The deliverable is on the remote, and merged
> - Rule 2: No commit of the story is left behind
> - Rule 3: Every source of evidence adds up
> - Rule 4: The review saw the finished code
> - Rule 5: A merge request merges itself, and only on the merged result



## Scenario 2 - High-level workflow
The agent works exactly as above but cannot push. A person pushes the story branch, and the merge request is created armed in that push (or the agent creates and arms it through the [Bridge](COMPONENTS.md#kyklos-bridge) once
the branch is on the remote).  
Until that push the story **cannot close**: the deliverable is not on the remote (rule 1), the story's commits are not on the trunk (rule 2), and the four remote rows stay open. The agent marks the
story as waiting on a person and works on something else.

The push should carry the **story branch with its merge request**, not a trunk the agent merged locally: a code commit that reaches the trunk without a merge request has no recorded arrival time,
and the close refuses it (rule 4).  

The diagram below is also available in [Yed GRAPHML format](https://github.com/DogmaSolutions/Kyklos/raw/main/assets/workflow/AI-Driven_development_013-2-ci-person-push.graphml).  


<p align="center">
<img src="https://github.com/DogmaSolutions/Kyklos/raw/main/assets/workflow/AI-Driven_development_013-2-ci-person-push.png" alt="Closing flow: project with CI, a person pushes" width="800"/>
</p>

## How the checks work in this scenario

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    C["Agent commits on the story branch<br/>and measures on the host"] --> P{"Agent tries to push"}
    P --> X1["Refused: this session may not push"]
    X1 --> B["Agent records the story as<br/>blocked on the person, and<br/>takes other work"]
    B --> H["A person pushes the<br/>story branch with its<br/>armed merge request"]
    H --> PL{"Pipeline"}
    PL -->|"red"| C
    PL -->|"green"| M["GitLab merges the request"]
    M --> CL{"story close: rules 1 to 5,<br/>evidence from every source"}
    CL -->|"pass"| D["Closed"]
    CL -->|"fail"| X2["Refused, findings listed"]
```

- **Files and resources.** As in [Scenario 1](WORKFLOW_SCENARIO_1.md); the push comes from the person's machine or from the [push-authorised session](INFRASTRUCTURE_SESSION.md).
- **Secrets.** The container holds a push credential only if one is configured; the push rule refuses the push anyway while [`KYKLOS_CI_MONITOR`](WORKFLOW.md#greppable-opt-out-switches) and `KYKLOS_ALLOW_PUSH` are unset. The person
  pushes with their own credential.
- **Signatures.** The evidence is recorded on the host before the push (and by the pipeline after it) and read at the close; a person's push, or a trunk that moved meanwhile, does not change it unless the story's files change.
- **When the checks run.** The push rule at the agent's attempt; the close only after the merge.
- **What a failure causes.** The story cannot close before the person's push and the merge (rules 1 and 2); the remote rows stay open. A blocked story does not stop the agent's turn: the blocker
  is recorded on the story and re-checked at every Stop.
- **Impact on the user.** The person pushes each finished story branch with its merge request (never a trunk merged locally). A one-time exception is the [`push-override`](WORKFLOW.md#the-push-override-and-merge-override-labels) label
  (see [Overrides](WORKFLOW.md#the-push-override-and-merge-override-labels)).

## Related pages

The other scenarios: [Scenario 1](WORKFLOW_SCENARIO_1.md) · [Scenario 3](WORKFLOW_SCENARIO_3.md) · [Scenario 4](WORKFLOW_SCENARIO_4.md) · [Scenario 5](WORKFLOW_SCENARIO_5.md). See also [The Proof Table](PROOF.md) and [CI](CI.md).

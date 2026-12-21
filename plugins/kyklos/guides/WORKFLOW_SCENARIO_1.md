# Scenario 1: A project with CI, where the agent pushes (the closed loop)

[← Back to the WORKFLOW](WORKFLOW.md) · [README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)  

> Before we explore the workflow and rules of this specific scenario, this is a memento of [the cardinal rules of the Kyklos SSDLC workflow](WORKFLOW.md):  
> - Rule 1: The deliverable is on the remote, and merged
> - Rule 2: No commit of the story is left behind
> - Rule 3: Every source of evidence adds up
> - Rule 4: The review saw the finished code
> - Rule 5: A merge request merges itself, and only on the merged result



## Scenario 1 - High-level workflow

This is the ideal scenario; a complete and autonomous CI-driven workflow:

1. The agent commits on `feature/story-<id>-<slug>`, builds and tests on the host through the [Bridge](COMPONENTS.md#kyklos-bridge), and records the [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md) evidence in the content ledger (the branch's pipeline adds its own), the duplication report and the
   documentation pass.
2. It pushes its own branch and creates the merge request in the same push, **armed**. If arming is refused (rule 5), the request is created unarmed and armed once the reason is fixed.
3. The [adversarial review](ADVERSARIAL_REVIEW.md) runs on the pushed change (rule 4). A finding sends the work back; the fix is pushed and reviewed again.
4. The agent watches the pipeline. Red: it fixes, commits, pushes and loops. Hung: the story stays open and the agent tells the people involved, instead of waiting in silence.
5. Green: the server merges the request. The agent deletes its local branch, has the Bridge draft the proof from the merged state, fills the judgement rows, and closes.  

The diagram below is also available in [Yed GRAPHML format](https://github.com/DogmaSolutions/Kyklos/raw/main/assets/workflow/AI-Driven_development_013-1-ci-agent-push.graphml).  

<p align="center">
<img src="https://github.com/DogmaSolutions/Kyklos/raw/main/assets/workflow/AI-Driven_development_013-1-ci-agent-push.png" alt="Closing flow: project with CI, the agent pushes" width="800"/>
</p>

## How the checks work in this scenario

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    C["Commit on the story branch: Refs<br/>footer, story in progress"] --> T["Bridge runs builds, tests and<br/>coverage on the host"]
    T --> K["Bridge records the evidence<br/>in the content ledger<br/>and signs the tokens"]
    K --> P{"Push: own feature or hotfix<br/>branch, KYKLOS_CI_MONITOR=1,<br/>armed merge request admitted?"}
    P -->|"no"| X1["Push refused, or request created<br/>unarmed with the reason"]
    P -->|"yes"| R["Adversarial review on the<br/>pushed change, token signed"]
    R --> PL{"Pipeline"}
    PL -->|"red"| C
    PL -->|"green"| M["GitLab merges the armed request"]
    M --> CL{"story close: rules 1 to<br/>5, tokens re-computed,<br/>ledger verdict read"}
    CL -->|"pass"| D["Closed"]
    CL -->|"fail"| X2["Refused, findings listed"]
```

- **Files and resources.** The story branch in the agent's repository; the host's copy of the project, where the [Bridge](COMPONENTS.md#kyklos-bridge) builds, tests and measures; the story, its notes and the merge request
  on GitLab; the pipeline of the merge request.
- **Secrets.** The container holds only the write-only push credential. The Bridge holds the story and CI tokens and the [proof signing key](PROOF_DIMENSION_TEST_DISCIPLINE.md#signatures-the-key-and-when-they-are-checked) on the host (see [Secrets](SECRETS.md)).
- **Signatures.** The [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md) evidence, the [Non-Duplication](PROOF_DIMENSION_NON_DUPLICATION.md) and [Documentation](PROOF_DIMENSION_DOCUMENTATION.md) tokens and the [review token](ADVERSARIAL_REVIEW.md#how-the-review-token-is-made-and-checked) are keyed hashes (HMAC-SHA256) over what was measured; they are made by the Bridge
  and checked again at the close (see [The Proof Table](PROOF.md)). The test evidence is keyed by content, so a trunk that moved meanwhile asks for no new run.
- **When the checks run.** At each commit and push (the [hook rules](HOOKS_AND_SKILLS.md)), at the arm, at the close, and at every Stop.
- **What a failure causes.** A refused push or arm, a red pipeline, or a refused close sends the agent back to the step that failed; the story stays open.
- **Impact on the user.** None in the normal flow: this is the scenario where the agent closes on its own. A hung pipeline is reported, and only a genuine exception needs a person
  (see [Overrides](WORKFLOW.md#overrides)).

## Related pages

The other scenarios: [Scenario 2](WORKFLOW_SCENARIO_2.md) · [Scenario 3](WORKFLOW_SCENARIO_3.md) · [Scenario 4](WORKFLOW_SCENARIO_4.md) · [Scenario 5](WORKFLOW_SCENARIO_5.md). See also [The Proof Table](PROOF.md) and [CI](CI.md).

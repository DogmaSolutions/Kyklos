# Scenario 3: A project with no CI pipeline

[← Back to the WORKFLOW](WORKFLOW.md) · [README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)

> Before we explore the workflow and rules of this specific scenario, this is a memento of [the cardinal rules of the Kyklos SSDLC workflow](WORKFLOW.md):
> - Rule 1: The deliverable is on the remote, and merged
> - Rule 2: No commit of the story is left behind
> - Rule 3: Every source of evidence adds up
> - Rule 4: The review saw the finished code
> - Rule 5: A merge request merges itself, and only on the merged result



## Scenario 3 - High-level workflow

With no pipeline, an armed merge request would never merge, because no pipeline ever succeeds. So the merge request is created **unarmed**, and the agent merges it through the [Bridge](COMPONENTS.md#kyklos-bridge) as soon as the
server reports it mergeable. The merged-result rule (rule 5) still applies.

The close works as in scenarios 1 and 2: the merge request must be merged (rule 1), and the [Completeness](PROOF_DIMENSION_COMPLETENESS.md) row is drafted without a pipeline. What the project cannot prove is any **independent
build**: there is no run of the merged result on a clean machine, so all test evidence comes from the host runs recorded in the [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md) content ledger. That is enough: the host is one complete source of evidence.  

The diagram below is also available in [Yed GRAPHML format](https://github.com/DogmaSolutions/Kyklos/raw/main/assets/workflow/AI-Driven_development_013-3-no-ci-pipeline.graphml).  

<p align="center">
<img src="https://github.com/DogmaSolutions/Kyklos/raw/main/assets/workflow/AI-Driven_development_013-3-no-ci-pipeline.png" alt="Closing flow: project without a CI pipeline" width="800"/>
</p>

## How the checks work in this scenario

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    C["Commit and measure on the host"] --> P["Push the branch, merge<br/>request created unarmed"]
    P --> Q{"GitLab reports the request<br/>mergeable, and the branch holds<br/>the trunk's head or no overlap?"}
    Q -->|"no"| W["Agent merges the trunk into<br/>the branch, or waits"]
    W --> Q
    Q -->|"yes"| M["Agent merges it through the Bridge"]
    M --> CL{"story close: rules 1 to 5,<br/>no pipeline evidence"}
    CL -->|"pass"| D["Closed"]
    CL -->|"fail"| X["Refused, findings listed"]
```

- **Files and resources.** The story branch, the host's copy where all tests run, and the merge request on GitLab. There is no pipeline to read.
- **Secrets.** The merge is made by the [Bridge](COMPONENTS.md#kyklos-bridge) with the token it holds on the host; the container never holds an API token.
- **Signatures.** The facts the host runs recorded are the only test evidence; the close reads their verdict for the story's changed lines.
- **When the checks run.** At the push, at the merge (the merged-result rule), and at the close.
- **What a failure causes.** A merge refused for a moved trunk needs the trunk merged into the branch; only the files whose content that merge changed need a new run, and `test_facts` names them.
- **Impact on the user.** None in the normal flow. The project accepts that no independent build on a clean machine exists; adding a pipeline moves it to [Scenario 1](WORKFLOW_SCENARIO_1.md).

## Related pages

The other scenarios: [Scenario 1](WORKFLOW_SCENARIO_1.md) · [Scenario 2](WORKFLOW_SCENARIO_2.md) · [Scenario 4](WORKFLOW_SCENARIO_4.md) · [Scenario 5](WORKFLOW_SCENARIO_5.md). See also [The Proof Table](PROOF.md) and [CI](CI.md).

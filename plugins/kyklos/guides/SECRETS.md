# Secrets: the agent uses them without knowing them

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)

Both the [`Kyklos Launcher`](COMPONENTS.md#kyklos-launcher) and the [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge) (see [the components](COMPONENTS.md)) integrate with the [**Windows Credential Manager**](https://support.microsoft.com/windows/accessing-credential-manager-1b5c916a-6a16-889f-8581-fc16e8165ac0) to read and write secrets. A launch configuration names the secrets a project needs; the values
stay in the credential store. The agent reaches the outside world (the issue tracker, CI, a package registry) **through the Bridge**, which reads the secret at the moment it is needed and uses it on
the agent's behalf, so the agent never has to know a secret in advance, and never sees most of them at all.

The way the agent reaches secrets through the `Kyklos Bridge` is modelled on the [IEC 62443](https://www.isa.org/standards-and-publications/isa-standards/isa-iec-62443-series-of-standards) principles of "Zones" and "Conduits":

<p align="center">
<img src="https://github.com/DogmaSolutions/Kyklos/raw/main/assets/workflow/AI-Driven_development_007.png" alt="Zones and conduits: how the agent reaches secrets through the Bridge" width="900"/>
</p>

The agent is assumed to be a valid user inside the project it works on, but some operations cross project or infrastructure boundaries that the agent's own identity cannot easily be configured for. For those, the `Kyklos Launcher` hands the agent specific, purpose-built tokens (for example to push to Git, or to read and interact with CI) instead of broad permissions that would reach into other security boundaries. This is the [Principle of Least Privilege](https://en.wikipedia.org/wiki/Principle_of_least_privilege).

The credentials are deliberately **split by purpose**:

- **The Git push credential** lets the container push branches, and nothing else (see [Git](GIT.md)). The Launcher asks GitLab what each credential can do before every launch, and **refuses to start** a project whose
  dedicated push credential could also call the API.
- **GitLab API tokens stay on the host.** A token that can call the GitLab API is never forwarded into the agent's container: the Bridge keeps it and uses it for the story, CI and messaging actions it
  performs, each one checked against the rules first. So the agent cannot use a token of its own to edit a label, close a story, merge a request or skip a check behind the workflow's back.
- **The [proof signing key](PROOF_DIMENSION_TEST_DISCIPLINE.md#signatures-the-key-and-when-they-are-checked)** (see the [Proof Table](PROOF.md)) is created on first use, stored in the Credential Manager (or read from a shared secrets manager, see [below](#the-proof-signing-key-where-it-comes-from)) and handed only to the Bridge process. It never reaches the container, nor the builds and
  tests the Bridge runs: they start with a clean environment.
- **Secrets on demand.** With `KYKLOS_SECRETS_MODE=bridge` (see [below](#how-the-other-secrets-reach-the-container-kyklos_secrets_mode)), when the agent needs a secret for its own work (for example a token for a third-party service named in the project's settings), it asks the Bridge, which returns the
  current value without ever saying where it is stored; a value changed in the credential store is picked up without restarting the container.

## How the other secrets reach the container: `KYKLOS_SECRETS_MODE`

A project's configuration lists, in `KYKLOS_SECRETS`, the names of the secrets its agent may use. The setting `KYKLOS_SECRETS_MODE` decides how their values reach the agent:

| Value | What happens | When to use it |
|---|---|---|
| `env` (the default) | at launch, the Launcher copies the value of each listed secret that cannot call the GitLab API into the container as an environment variable. A token that can call the API still stays on the host, for the Bridge | a project without the story workflow, or one that has not moved to `bridge` yet |
| `bridge` | no value enters the container: the agent asks the project's Bridge for a secret when it needs it, and the Bridge reads the current value from the credential store | every project that uses the story workflow (`KYKLOS_SSDLC_MODE`): the story stack needs it, and the launch is refused without it |
| `both` | the Bridge serves the secrets and the values are still copied, for a short move from `env` to `bridge` | only during that move |

The values are never written to a file in either mode. A value served by the Bridge is read again at each request, so a changed secret is used at once; a value copied with `env` is the one read at launch, until the next launch.

## The proof signing key: where it comes from

The proof signing key signs every proof and review token. Two settings of the project's configuration (in its Bridge section) decide where the Bridge takes it from:

- **`KYKLOS_PROOF_KEY_SOURCE`**: `host` (the default) uses the key the Launcher keeps in this computer's credential store, created on the first launch. Evidence signed on this computer is verified only here. `secrets-manager` reads the key from the secrets manager the Bridge is configured with, so every computer that reads the same entry signs and verifies with the same key. A Bridge set to `secrets-manager` that cannot read the key refuses to start. Use this source only for a Bridge you start yourself: a Bridge started by the Launcher has no access to the shared entry. With the Launcher, keep `host` and press **Import from the secrets manager** on each computer: a story proven on one of them can then close on another (see section 4.5 of [Installing and configuring Kyklos](INSTALL_AND_CONFIG.md#45-the-proof-signing-key-and-sharing-it-between-workstations)).
- **`KYKLOS_PROOF_KEY_SECRET_NAME`**: the name of the shared entry in the secrets manager (default `PROOF_SIGNING_KEY`). Use the same name on every computer that shares the key.

**The previous key.** When a key is replaced, the old one is kept as the *previous key* (`KYKLOS_PROOF_HMAC_KEY_PREVIOUS` in the credential store, or the shared entry's name followed by `_PREVIOUS` in the secrets manager). Tokens signed with it still verify, so a new key does not invalidate them at once; nothing new is signed with it.

**Changing the key.** The Launcher's configuration page has a **Proof signing key** panel. It shows the keys only by their fingerprint (a short code: two computers that show the same fingerprint hold the same key), never the key itself, and each action asks before it changes anything:

- **Set a new key**: a new random key in this computer's credential store; the current key becomes the previous key.
- **Export to the secrets manager**: copies this computer's key into the shared entry; the key the entry held becomes its previous key.
- **Import from the secrets manager**: copies the shared entry's key into this computer's credential store; this computer's key becomes the previous key.
- **Retire the previous key**: deletes the previous key from this computer's credential store, after a key may have leaked (set a new key first, then retire the previous one).

A Bridge reads the key when it starts, so a change takes effect at its next start. The Bridge's doctor reports which key it signs with and where it comes from (the `keys.proof-signing-key` check).

## How the secrets travel, and where they are checked

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart LR
    CM[("Credential store: Windows<br/>Credential Manager, or a<br/>secrets manager or the<br/>encrypted vault on Linux")] --> L["Kyklos Launcher, at every launch"]
    L --> C1{"Push credential: GitLab<br/>asked what it can do"}
    C1 -->|"api scope, or expired"| X1["Launch refused"]
    C1 -->|"write-only, valid"| CT["Agent's container: the<br/>push credential only"]
    L --> C2{"Other served tokens: can<br/>they call the API?"}
    C2 -->|"yes, or scope<br/>unconfirmed"| BR["Kyklos Bridge process on the host"]
    C2 -->|"KYKLOS_API_TOKEN_IN_CONTAINER=allow<br/>with a reason"| CT
    C2 -->|"not a GitLab token, listed in<br/>KYKLOS_SECRETS_NOT_GITLAB"| CT
    L -->|"proof signing key,<br/>created on first use"| BR
    L -->|"local authentication token"| BR
    BR -->|"story, CI and message<br/>actions, each checked<br/>against the rules"| GL["GitLab"]
    CT -->|"git push of its own branches"| GL
```

- **Where the values live.** Only in the credential store. A launch configuration and the [Bridge](COMPONENTS.md#kyklos-bridge) settings name a secret (for example `KYKLOS_PUSH_TOKEN_ENV` names the push credential),
  never hold it. The value is read at launch, used, and never written to a file, a log or a message.
- **When it is checked.** At every launch, before anything starts. For each GitLab token the [`Kyklos Launcher`](COMPONENTS.md#kyklos-launcher) asks GitLab what the token can do. A dedicated push credential with the `api` scope,
  or an expired one, stops the launch with the reason; a token about to expire gives a warning. A served token that can call the API, or whose scope GitLab does not confirm, is kept on the host
  for the Bridge; a served secret the launcher cannot classify as "not a GitLab token" stops the launch.
- **The [proof signing key](PROOF_DIMENSION_TEST_DISCIPLINE.md#signatures-the-key-and-when-they-are-checked).** `KYKLOS_PROOF_HMAC_KEY` signs every proof and [review token](ADVERSARIAL_REVIEW.md#how-the-review-token-is-made-and-checked) with HMAC-SHA256 (see [The Proof Table](PROOF.md)). It is created on first use, stored in the credential
  store, and set only in the Bridge process's environment; the builds and tests the Bridge runs start with a clean environment, so the code under test cannot read it. When the credential store
  cannot keep the key, the Bridge refuses to start, unless the person sets [`KYKLOS_ALLOW_UNPERSISTED_HMAC`](WORKFLOW.md#launcher-opt-outs), which runs it with a temporary key whose tokens do not survive a restart.
- **The Bridge's own authentication.** Every Bridge verb that acts is protected by a local token, `KYKLOS_BRIDGE_AUTH_TOKEN`, which the launcher stores in the credential store and gives to the
  Bridge and to the session's MCP settings; a missing one refuses the start (`KYKLOS_BRIDGE_REQUIRE_AUTH`, on by default).
- **What a failed check causes.** A refused launch starts nothing: no container, no Bridge, and the message names the token and what to fix (usually: create a new token with only
  `write_repository`, and store it under the same name). Nothing reaches the agent until the launch passes.
- **Impact on the user.** Creating and storing tokens is the person's job, once, and again when a token expires. The two opt-outs, `KYKLOS_API_TOKEN_IN_CONTAINER=allow|<reason>` and
  `KYKLOS_ALLOW_UNPERSISTED_HMAC`, are the person's decision and are shown at launch (see [Overrides](WORKFLOW.md#launcher-opt-outs)).

## Related pages

[The three components](COMPONENTS.md), [Installing and configuring Kyklos](INSTALL_AND_CONFIG.md), [Git: branching and authorisation](GIT.md), [CI](CI.md), and [the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.

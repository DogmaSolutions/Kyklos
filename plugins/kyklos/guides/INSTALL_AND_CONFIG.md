# Installing and configuring Kyklos

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)

> **Want your agent to do it?** This page is written for people. [Installing Kyklos with an agent](AGENT_INSTALL.md) gives the same procedure, in the same order, as numbered steps with a check after each one, so that an agent running on the host can follow it and stop to ask you wherever only a person can act.

## Current scope

Kyklos is young. Today it works with one stack, and it is proven mainly on one platform:

- **AI agent:** [Claude Code](https://code.claude.com/docs).
- **Issue tracker and CI:** [GitLab](https://about.gitlab.com/) (GitLab.com or self-managed, Community Edition included). A standalone or offline project can keep its stories in plain files instead (see [Storages](STORAGES.md)); the CI features then stay off.
- **Projects the [Bridge](COMPONENTS.md#kyklos-bridge) builds and tests on the host:** .NET (the .NET SDK on the host).
- **Host operating system:** Windows is the primary platform. The Bridge also runs on Linux (x86-64); the Launcher's Linux support is in development. macOS is not supported.
- **Programming languages:** C# on .NET gets every check: builds and tests on the host (NUnit, xUnit or MSTest), line coverage (coverlet or Microsoft's code-coverage extension), the CRAP score and mutation testing (Stryker.NET). Bash scripts get line coverage (bashcov, in the agent's container) and the script formal check, which also covers PowerShell and batch files. Other languages, F# and Visual Basic included, get only the checks that do not depend on the language, and their code is not measured. The full list per check is in [Supported languages and tools](SUPPORT_MATRIX.md).
- **Human languages:** English, with Italian and Spanish for the two rules that read the agent's words. The engineering policy, the [skills](HOOKS_AND_SKILLS.md#how-the-agent-knows-what-to-do-skills) and the messages of the [hooks](HOOKS_AND_SKILLS.md#how-a-hook-decides), the Bridge and the Launcher are in English. The two rules that read the agent's own words (the stop rule and the rule on questions the agent asks you) recognise English, Italian and Spanish; the setting `KYKLOS_CONVERSATION_LANGUAGES` (default `en;it;es`) narrows the list, and English is always recognised. Stories and the [Proof Table](PROOF.md#the-proof-table-1) keep fixed English headings and words; what you write under them, and everything the other rules check (commands, files, branch names, commit messages beyond their fixed type words such as `feat` or `fix`), may be in any language. Details in [Supported languages and tools](SUPPORT_MATRIX.md#human-languages).

The table shows each component and its main features per host operating system. ✅ supported · 🚧 in development (it may already be in the release, but it is not yet proven to the same standard as Windows) · ❌ not supported. Where a feature works differently on a platform, the cell says how.

| Component | Feature | Windows | Linux (x86-64) | macOS |
|-----------|---------|---------|----------------|-------|
| **🚀 [Launcher](COMPONENTS.md#kyklos-launcher)** | Runs, with its control panel in the browser | ✅ (signed program) | 🚧 a bundle is released, best effort, not signed (check it against `SHA256SUMS.txt`) | ❌ no build |
| | Container engine | Docker Desktop (WSL 2 backend) | 🚧 Docker Engine 20.10 or later, no Docker Desktop needed | ❌ |
| | Credential store for tokens and for the control-panel login | Windows Credential Manager | 🚧 a self-hosted secrets server or an encrypted file vault, named in the Launcher's settings (see section 4.4 below); the process environment is read only when neither is configured, and then the login cannot be set up | ❌ |
| | One isolated development container per project, with the [`Kyklos Plugin`](COMPONENTS.md#kyklos-plugin) and the wiring to the `Kyklos Bridge` | ✅ | 🚧 (the container reaches the Bridge through Docker's host gateway) | ❌ |
| | Checks a configuration before launch (settings, folders, tokens' scopes, Bridge settings) | ✅ | 🚧 | ❌ |
| | Downloads the `Kyklos Bridge` and checks it | ✅ checksum; the code signature too when [`Launcher:Bridge:RequireAuthenticode`](WORKFLOW.md#launcher-opt-outs) is on (off by default) | 🚧 installed from its NuGet.org package, whose signature is checked against the pinned NuGet.org certificate ([`Launcher:Bridge:NuGetSignerFingerprints`](#on-linux-the-bridge-comes-from-nugetorg)); needs the .NET 10 SDK | ❌ |
| | Opens the agent's session | ✅ in a new console window | 🚧 in the configured terminal, else the first of `x-terminal-emulator`, `gnome-terminal`, `konsole`, `xterm`; without a desktop session, the page shows the command to attach | ❌ |
| | Unlocks BitLocker-encrypted drives a launch needs (workspace, extra mounts, drives you name) before the launch, then mounts them into Docker Desktop's virtual machine (see [Encrypted and extra drives](#encrypted-and-extra-drives-windows-only)) | ✅ you type the password in Windows' own elevated prompt | not applicable (skipped) | not applicable |
| | PowerShell script fallbacks for the launch steps | ✅ | ❌ native steps only | ❌ |
| **🔀 Bridge** | Real builds, tests and coverage on the host | ✅ | ✅ | ❌ built, never run or tested |
| | Proof tokens, Proof Table checks, coverage facts, story and [epic](AGILE.md) actions | ✅ | ✅ | ❌ built, never run or tested |
| | Issue-tracker, merge-request and CI actions | ✅ GitLab | ✅ GitLab | ❌ |
| | Secret providers | Windows Credential Manager, a self-hosted secrets server, an encrypted file vault | ✅ a self-hosted secrets server, an encrypted file vault | ❌ |
| | Stops the processes it started when it ends | ✅ bound to the Bridge's lifetime (Windows job object) | ✅ each run leads its own process group; leftovers of a killed Bridge are ended at its next start | ❌ |
| | Builds documents and takes screenshots of a running app ([`doc_build`](PROOF_DIMENSION_DOCUMENTATION.md#manuals-built-by-the-bridge-the-doc_build-receipt), `host_app_screenshot`) | ✅ Microsoft Edge | ✅ Microsoft Edge, Google Chrome or Chromium | ❌ |
| | Installed by the Launcher from the Kyklos releases page | ✅ | 🚧 | ❌ |
| | Installed as a .NET tool from NuGet.org (`DogmaSolutions.Kyklos.Bridge`, see [Getting the Bridge from NuGet.org](#getting-the-bridge-from-nugetorg)) | ✅ | ✅ | ❌ the Bridge is not tested on macOS |
| **🔌 Plugin** | Hooks and skills inside the agent's session | ✅ | 🚧 (follows the Launcher) | ❌ no Launcher |

The Plugin always runs inside the development container, which is Linux on every host, so its own code does not depend on the host's operating system. Its platform support follows the Launcher and the Bridge.

Also in development or planned:

- **In development:** a two-tier CI model (a fast integration branch, a full release check); the document builder as a standalone .NET tool on a public feed, for developers and CI; a small local model that helps the Bridge read long logs (advisory only).
- **Planned:** support for other agents and other issue trackers and CI systems. No macOS work is scheduled today.

The components are distributed through the Kyklos marketplace, published in the [Kyklos GitHub repository](https://github.com/DogmaSolutions/Kyklos).

## About this guide

This guide takes you from nothing to a working agent on a small "Hello World" .NET project kept in GitLab, with its CI. It follows the order in which you make the decisions:

| Part | What you settle there |
|------|-----------------------|
| [1. Where Kyklos comes from](#part-1-where-kyklos-comes-from) | the machine's prerequisites, the [Launcher](COMPONENTS.md#kyklos-launcher), and where it takes the [Bridge](COMPONENTS.md#kyklos-bridge) and the [Plugin](COMPONENTS.md#kyklos-plugin) from |
| [2. The policies](#part-2-the-policies) | the rules every agent session loads: the Kyklos policy, your organisation's layer, the project's own file |
| [3. The project and its topology](#part-3-the-project-and-its-topology) | which repositories the project has, and how they sit on disk |
| [4. Where the work lives, and its credentials](#part-4-where-the-work-lives-and-its-credentials) | the backlog in GitLab, the access tokens, the agent's own name, and the credential store |
| [5. The agent](#part-5-the-agent) | the agent program, how it is started, and the identity it uses |
| [6. The container](#part-6-the-container) | the project's configuration in the Launcher and the Bridge settings |
| [7. Build and test](#part-7-build-and-test) | how builds and tests run on the host, and what coverage is measured |
| [8. CI, and how the agent pushes](#part-8-ci-and-how-the-agent-pushes) | the pipeline, the runner, and the push settings for each topology |
| [9. The first launch and the final check](#part-9-the-first-launch-and-the-final-check) | the launch, the checks that prove the whole set-up, and the first story |

Each setting is explained where you set it, with its purpose and its effect. The [appendix](#appendix-every-project-setting) lists every setting of a project configuration, as the Launcher's configuration page shows them.

The example project uses the **[Private Companion + Public Sources](TOPOLOGIES.md#private-companion--public-sources)** topology (see [Project topologies](TOPOLOGIES.md)): a private *companion* repository holds the agent's instructions and the backlog, and the public source repository is cloned inside it. It is the most complete set-up; the other topologies need a subset of the same steps, and each part says where they differ. Throughout the guide, `gitlab.example.com` stands for your GitLab address, `hello` for your GitLab group, `hello-world-sources` for the public source project and `hello-world-companion` for its private companion.

## What you will end up with

| Where | What |
|-------|------|
| **In GitLab** | a group with two projects (the companion, private, and the source, public), the labels and first milestone the backlog uses, a few purpose-built access tokens whose bot user carries the agent's name, and a runner for the CI |
| **On your machine** | Docker, Git, the .NET SDK, the Dev Containers CLI, the [`Kyklos Launcher`](COMPONENTS.md#kyklos-launcher) with your organisation's settings, a local clone of the companion with the source nested inside it, and the tokens in the credential store |
| **Running** | a development container with the agent and the [`Kyklos Plugin`](COMPONENTS.md#kyklos-plugin), connected to the `Kyklos Bridge` on the host, ready to take its first story |

---

## Part 1: Where Kyklos comes from

<a id="part-2-your-windows-machine"></a>

### 1.1 Prerequisites on the machine

Install, in this order (on Linux, the [agent procedure's step 2](AGENT_INSTALL.md#step-2-check-the-prerequisites) lists the equivalents):

1. **WSL 2** (Windows Subsystem for Linux), which Docker Desktop uses: in an administrator PowerShell, `wsl --install`, then restart.
2. **[Docker Desktop](https://www.docker.com/products/docker-desktop/)**, with the WSL 2 backend. Start it once and wait until it reports that the engine is running.
3. **[Git for Windows](https://git-scm.com/download/win)**.
4. **The [.NET SDK](https://dotnet.microsoft.com/download)** your project targets. The [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge) builds and tests your code on the host, so the SDK must be here, not only in the container. The container image carries the .NET SDKs Microsoft still supports (10 and 11); if your `global.json` pins an older SDK, the agent is told at every start, and the fix is a pin on one of these with a `rollForward` policy.
5. **[Node.js](https://nodejs.org/)** (the LTS version), then the **Dev Containers CLI**: `npm install -g @devcontainers/cli`. The [Launcher](COMPONENTS.md#kyklos-launcher) uses it to build and start the development container.
6. **[PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows)** (recommended; the Launcher falls back to Windows PowerShell for the few steps that need a script).

To check them all at once, run the commands of [step 2 of the agent procedure](AGENT_INSTALL.md#step-2-check-the-prerequisites), which also says what each one must print.

### 1.2 The Kyklos Launcher

1. Download `kyklos-launcher-win-x64.zip` from the [Kyklos releases page](https://github.com/DogmaSolutions/Kyklos/releases/latest). To check the download, compare `Get-FileHash kyklos-launcher-win-x64.zip` with its line in `SHA256SUMS.txt` on the same page; the programs inside are signed by Dogma Solutions.
2. The self-contained bundle needs nothing else installed (no .NET runtime): unzip it into an empty folder of its own, for example `C:\Tools\Kyklos`. Keep the folder intact: the program needs the files beside it.

Do not start it yet: it first reads the organisation settings below.

<a id="25-the-organisation-settings"></a>

### 1.3 Where the Plugin and the Bridge come from (the organisation settings)

The Launcher reads a few values from the settings files next to its program (`DogmaSolutions.Kyklos.Launcher.exe` on Windows, `DogmaSolutions.Kyklos.Launcher` on Linux). `appsettings.json` holds the defaults and ships with every release, so **an update replaces it: never put your settings there.** Put them in `appsettings.Production.json` in the same folder (create it if it does not exist); it holds only the keys you change, in the same layout, and its values win over the defaults. No release ever carries that file, so an update keeps it. (The name follows the .NET convention `appsettings.<environment>.json`: the environment is `Production` unless the .NET variable DOTNET_ENVIRONMENT or ASPNETCORE_ENVIRONMENT names another; when both are set, ASPNETCORE_ENVIRONMENT wins.) If you edited `appsettings.json` for an earlier release, copy the keys you changed into `appsettings.Production.json` before you update. A Launcher that starts with your changes still in `appsettings.json` copies them into `appsettings.Production.json` once and says so, but an update that has already replaced the file cannot bring them back. These values are not secrets: addresses, folders and the **names** under which tokens are stored (part 4), never the token values. The first two keys below are explained in [part 2](#part-2-the-policies); the marketplace is explained here.

```json
{
  "Launcher": {
    "Projects": {
      "PolicyOrganisationLayer": "C:\\KyklosSettings\\CLAUDE.org.md",
      "SettingsRoot": "C:\\KyklosSettings"
    }
  }
}
```

| Setting | Purpose | Effect |
|---------|---------|--------|
| `Launcher:Marketplace:RepositoryUrl` | optional: the clone address of the marketplace the `Kyklos Plugin` is installed from; leave it empty to use the public Kyklos marketplace (`https://github.com/DogmaSolutions/Kyklos.git`), the built-in default | at every launch, the container installs the Plugin from there; set it only for a marketplace of your own; a project may name another one with `KYKLOS_MARKETPLACE_URL` |
| `Launcher:Marketplace:TokenName` | optional: the name of the token that clones a private marketplace (for example a marketplace of your own on a GitLab server) | the Launcher reads that token from the credential store and gives it to the Plugin install only; leave it out for the public marketplace |
| `Launcher:Projects:PolicyOrganisationLayer` | your organisation layer (part 2) | composed into every container's policy |
| `Launcher:Projects:SettingsRoot` | your organisation's settings folder, outside every workspace | a relative `Launcher:Projects:PolicyOrganisationLayer` is taken from it, and the Launcher looks there for a retired Bridge settings file (part 6) |

**Where the `Kyklos Bridge` comes from.** The Launcher downloads it from the [Kyklos releases page](https://github.com/DogmaSolutions/Kyklos/releases), checks it against the checksum published with the release, and needs no token and no setting for it (`Launcher:Bridge:ReleaseUrl` holds that address). To use a GitLab package registry instead (for example to try a build that is not released yet), set `Launcher:Bridge:GitLabUrl` (the GitLab address), `Launcher:Bridge:PackageProjectId` (the number of the project whose package registry publishes the Bridge) and `Launcher:Bridge:TokenName` (the name of the token that reads that registry).


The same releases page carries Bridge builds for Windows, Linux and macOS (Apple silicon). Of these, only the Windows Bridge program and the Windows Launcher program inside `kyklos-launcher-win-x64.zip` carry a code signature from Dogma Solutions; the other builds are not signed, so check them against `SHA256SUMS.txt` on the same page.

Write paths as **absolute** paths (in JSON, every `\` is written `\\`). A relative `Launcher:Projects:SettingsRoot` is read from the Launcher's own folder, and a relative `Launcher:Projects:PolicyOrganisationLayer` from the settings root (or from the Launcher's own folder when no settings root is set). A path written for Windows is taken as it is written on every operating system: on a Linux host it is reported as missing, naming the path exactly as you wrote it.

**How the Launcher checks the Bridge it starts.**

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    S["Launch needs Bridge version V"] --> C{"Cached copy of V?"}
    C -->|"yes"| H{"Its SHA-256 equals the<br/>published checksum?"}
    H -->|"yes"| SIG
    H -->|"no"| D
    C -->|"no"| D["Download, hashing while it<br/>streams into a temporary file"]
    D --> P{"Release publishes a checksum?"}
    P -->|"no"| E{"Launcher:Bridge:AllowUnverifiedBinary<br/>on?"}
    E -->|"no"| X1["Refused"]
    E -->|"yes"| W["Kept, with a warning in the log"]
    P -->|"yes"| Q{"Hash equals it?"}
    Q -->|"no"| X2["Refused: the file is<br/>never moved into place"]
    Q -->|"yes"| K["Moved into the cache,<br/>hash kept beside it"]
    K --> SIG{"Launcher:Bridge:RequireAuthenticode<br/>on, on Windows?"}
    W --> SIG
    SIG -->|"yes, and the code<br/>signature is not valid"| X3["Refused"]
    SIG -->|"no, or valid"| R["Bridge started"]
```

A launch that cannot reach the release page uses the cached copy only when its hash still equals the one recorded beside it. A truncated, changed or planted file is never run. The code signature check is an extra layer you switch on with [`Launcher:Bridge:RequireAuthenticode`](WORKFLOW.md#launcher-opt-outs) (off by default). A refused Bridge means no launch: download the release again, or report a checksum that does not match.

#### On Linux, the Bridge comes from NuGet.org

On Linux the code signature of the release's Bridge program cannot be checked, so the Launcher takes the Bridge from its signed NuGet.org package instead. The version is still the one the release names. For each new version the Launcher:

1. checks that the .NET 10 SDK is installed (`dotnet --list-sdks`); without it the launch stops and says so;
2. downloads only the package file from NuGet.org into its cache folder;
3. runs `dotnet nuget verify --all` with the certificate fingerprints of `Launcher:Bridge:NuGetSignerFingerprints` (by default NuGet.org's repository certificate, `1F4B311D9ACC115C8DC8018B5A49E00FCE6DA8E2855F9F014CA6F34570BC482D`). A package signed by another certificate is refused with `NU3034`, naming the certificate it carries; any other failed check is refused with its NuGet code. The refused file is deleted;
4. installs the tool with `dotnet tool install` from that verified file alone: the only package source is the folder that holds it, and the install uses its own package folder;
5. records the hash of the installed files and starts the Bridge from there.

Both SDK commands always run with `DOTNET_NUGET_SIGNATURE_VERIFICATION=true`; if your environment sets it to anything else, the Launcher's log says once that it was overridden. A later launch reuses the install, also when NuGet.org cannot be reached, only while its files still match the recorded hash; a changed install is installed again, or refused when offline. If NuGet.org cannot give the package of the version the release names (for example a release published a few minutes ago), the newest older install that still matches its recorded hash is started, and the launch says so in its warnings; a package whose signature is refused is never replaced by an older install. The Launcher never falls back to the release's program on Linux. If NuGet.org ever signs with a new certificate, add its fingerprint to `Launcher:Bridge:NuGetSignerFingerprints`, separated by `;`.

#### Getting the Bridge from NuGet.org

The [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge) is also published on NuGet.org as the .NET tool package `DogmaSolutions.Kyklos.Bridge` (command name `kyklos-bridge`), the same version as the public release. It needs the .NET 10 SDK, no feed and no token. NuGet.org signs every package it serves (check it with `dotnet nuget verify --all`), and the Bridge's own assemblies inside it carry Dogma Solutions' code signature.

```powershell
dotnet tool install --global DogmaSolutions.Kyklos.Bridge
```

Or run it without installing, with the .NET 10 `dnx` command:

```powershell
dnx DogmaSolutions.Kyklos.Bridge --port <port> --solution <solution>
```

`kyklos-bridge --help` lists the commands the tool understands, and `kyklos-bridge --version` prints its version. The Launcher does not need this package: it keeps taking the Bridge from the public release. Use the package to run the Bridge yourself, for example where you wire a project by hand ([below](#wiring-a-project-by-hand-without-the-launcher)).

#### Encrypted and extra drives (Windows only)

A launch needs every drive its container binds: the workspace drive, the drive of each extra mount, and any drive you list in `Launcher:Launch:AlwaysUnlockDrives`. On Windows, the [Launcher](COMPONENTS.md#kyklos-launcher) prepares them before it starts anything, in two phases:

1. **Unlock**, before Docker is checked, so that Docker Desktop's virtual machine starts with the drives open. A drive that is already open is left alone. A drive that is locked with BitLocker gets an unlock in Windows' own elevated prompt, where **you** type the BitLocker password: the Launcher never reads, stores or logs it. One drive at a time, up to `Launcher:Launch:BitLockerUnlockAttempts` tries. The drive Windows runs from is never unlocked, because it is always open.
2. **Mount**, after the Docker engine is up: each drive is mounted into Docker Desktop's virtual machine with writable file metadata, so that Git can change file modes. A failed mount is retried.

A drive that stays locked, is missing, or cannot be mounted **stops the launch** before any container starts, naming the drive and why the launch needs it. On Linux there is nothing to unlock or mount: both phases report "not applicable on this host" and the launch goes on.

| Setting (in `appsettings.Production.json`) | What it is | Default |
|---------|------------|---------|
| `Launcher:Launch:AlwaysUnlockDrives` | Drive letters to unlock and mount on every launch even when no project path names them, for example `D` when Docker's data or your tools live on an encrypted drive | empty (none) |
| `Launcher:Launch:BitLockerUnlockAttempts` | How many times the elevated unlock is offered for one drive | `3` |
| `Launcher:Launch:DriveMountAttempts` | How many times a failed or empty mount is retried | `5` |
| `Launcher:Launch:DriveMountRetryDelaySeconds` | The wait between two mount attempts, in seconds | `3` |

If Docker Desktop never comes up and no drive was unlocked first, check whether Docker keeps its data on an encrypted drive that nothing names: add that letter to `Launcher:Launch:AlwaysUnlockDrives`.

### 1.4 Life-cycle of the settings files

Four kinds of file hold settings. No project launch writes any of them. Each has one place where your own changes survive an update:

| File | Who creates it, and when | At a launch | At an update of the Launcher | Your own changes go |
|------|--------------------------|-------------|------------------------------|---------------------|
| `appsettings.json` next to the Launcher program | ships with every release | read, never written | replaced by the new release's defaults | never here |
| `appsettings.Production.json` next to the Launcher program | you, when you first change a Launcher setting (the Launcher also writes it once when it finds values you had changed in `appsettings.json`) | read, never written by a launch; the Launcher writes it only at its own start, once per change it has to carry over (your changed values from `appsettings.json`, a setting moved to a new name), keeping every value you already set there; a change you make takes effect at the next Launcher start | kept: no release carries it | here, for every Launcher setting |
| one file per project configuration, in the Launcher's configurations folder (on Windows `%APPDATA%\KyklosLauncher\configs`) | the Launcher, when you create the configuration on its page | read, never written; it is rewritten only when you save the configuration (the previous version is kept as a `.bak` file) | kept: it lives outside the Launcher's folder | the configuration's page |
| `projects/<project name>/appsettings.Production.json` in the settings folder (section 6.1) | nobody any more: every Bridge setting is a setting of the project's configuration. A file left from an earlier version was written by you; the Launcher never writes it. The same holds for a file under the former name `bridge.appsettings.json` | no longer applied: it is read only to find entries the configuration lacks, and such an entry stops the project's launch | kept: no release carries a `projects` folder; delete it once the import has moved its entries | the project's configuration (section 6.1) |

A list setting never has a non-empty default in the shipped `appsettings.json`: its default lives in the code that reads it and applies when the setting is missing or empty, so the list you write in `appsettings.Production.json` replaces the default whole (.NET merges lists element by element, so a shipped list could never be shortened). The Bridge follows the same standard .NET stack: its own `appsettings.json` holds its defaults, is built into the Bridge program and is replaced with every Bridge version; environment variables, which the Launcher sets from the project's configuration, come after it. No release of the Launcher or the Bridge carries an `appsettings.Production.json` or an `appsettings.Development.json`, and the release checks fail if one would. The environment name comes from `ASPNETCORE_ENVIRONMENT`, then `DOTNET_ENVIRONMENT`, and is `Production` when neither is set; in another environment the file is `appsettings.<environment>.json`. One more file is not yours to edit: the dev-container definition the Launcher renders for a project (`<data folder>\projects\<project name>\definition`) is rendered again from the configuration at every launch, so a hand edit there is lost.

**How the Launcher's settings look over time.** At the first launch there is only `appsettings.json` and no change is needed for the public Kyklos marketplace. When you later need the organisation settings of section 1.3, you create `appsettings.Production.json` beside it with only those keys:

```json
{
  "Launcher": {
    "Projects": {
      "PolicyOrganisationLayer": "C:\\KyklosSettings\\CLAUDE.org.md",
      "SettingsRoot": "C:\\KyklosSettings"
    }
  }
}
```

**Updating the Launcher.** While `Launcher:Update:Check` is on (the default), the Launcher asks the Kyklos releases page for a newer release and shows a notice on its page when there is one. Press **Update now** in the notice, or run the updater by hand: close the Launcher, then start `update-kyklos-launcher.bat` (Windows) or `./update-kyklos-launcher.sh` (Linux; it needs `curl`, `unzip`, `sha256sum` and `flock`) from the Launcher's folder. The updater downloads the latest release, checks it against the release's `SHA256SUMS.txt` and changes nothing when the check fails; it closes the Launcher, copies every file it is about to replace to `.update-backup/<date-time>/`, and puts the new version in place. It does not start the Launcher again: start it yourself.

- **When Update now is not offered or does not start:** the notice says why and how to update by hand. The update is refused while a launch is running, and no new launch starts while it is under way.
- **Options:** `-Version <tag>` (`--version <tag>` on Linux) installs a given release; `-Force` (`--force`) installs the same version again.
- **What changes on disk:** `appsettings.json` is replaced with the new defaults; `appsettings.Production.json` stays as you wrote it, and its values still win. Every file the release does not contain stays, and your project configurations are not touched.

---

## Part 2: The policies

Every agent session loads one managed policy: the rules it must follow, composed by the Launcher at every launch from up to three levels (see [Policy levels](POLICY_LEVELS.md)):

| Level | What it holds | Where you set it |
|-------|---------------|------------------|
| **0, Kyklos** | the generic engineering rules and the step-by-step operating manual ("How a story is worked, step by step") | ships with the Plugin; nothing to set |
| **1, Corporate** | your organisation's facts: who may push for the organisation, which repositories exist, which names must never be disclosed | `Launcher:Projects:PolicyOrganisationLayer` (a file), or a Git repository (`KYKLOS_CORPORATE_POLICY_URL`, with `KYKLOS_CORPORATE_POLICY_BRANCH`, `KYKLOS_CORPORATE_POLICY_PATH` and `KYKLOS_CORPORATE_POLICY_TOKEN_NAME`) |
| **2, Project** | what is specific to this project: its domain rules, its data, its tools | the project's own `CLAUDE.md`, at the root of the workspace |

1. **Create the settings root** (for example `C:\KyklosSettings`) as a Git repository with a remote, for example a private project in your GitLab group. Keep it outside every project's workspace folder: the agent's container must not be able to write it. It holds the organisation layer.
2. **Start the organisation layer** from the sample the marketplace ships, `dist/CLAUDE.org.sample.md`, saved as `CLAUDE.org.md` in the settings root, and fill in your organisation's facts. Commit and push it.
3. **Keep the project's `CLAUDE.md` to the project.** The Kyklos policy already says how a story is worked, how tests run through the Bridge, how the agent pushes and how it asks you questions. The project file adds only what is specific: domain rules, data sources, tools, the project's own vocabulary. It never repeats or softens a Kyklos rule; a project that needs a rule changed does it in the Corporate level, where every change is marked with its reason.

---

## Part 3: The project and its topology

### 3.1 Choose the topology

A project declares one [topology](TOPOLOGIES.md); it decides which repositories exist, which one holds the source, and which workflow each one follows:

| Topology | Repositories | Workflow |
|----------|--------------|----------|
| [Private Standalone](TOPOLOGIES.md#private-standalone) | one private repository | GitFlow |
| [Private Companion + Public Sources](TOPOLOGIES.md#private-companion--public-sources) | a private companion, with the public source nested in `Repo` | companion trunk-based, source GitFlow |
| [Private Companion + Private Sources](TOPOLOGIES.md#private-companion--private-sources) | a private companion, with one or more private sources nested in `Repo` | companion trunk-based, sources GitFlow |
| [Private Sources + Public Artifacts](TOPOLOGIES.md#private-sources--public-artifacts) | a private source, plus a public repository that only the pipeline writes | GitFlow |

You choose the topology once, in the configuration (part 6): the **Essentials** card asks for the repository layout (`KYKLOS_PROJECT_TOPOLOGY`) and, for the companion layouts, the source folder name (`KYKLOS_SOURCE_DIR`, by default `Repo`). The other repository-model settings, `KYKLOS_REPO_SHAPE` and `KYKLOS_SOURCE_WORKFLOW`, are derived from the topology. At the first launch the Launcher writes the matching project files into the workspace ([9.1](#91-the-first-launch)), so no agent interview is needed; the agent's [`kyklos:ssdlc-repo-model`](HOOKS_AND_SKILLS.md#how-the-agent-knows-what-to-do-skills) skill is only for changing the model later.

### 3.2 A group and the projects

1. Create a group, for example `hello`. Any GitLab works: GitLab.com or a self-managed instance, Community Edition included (Kyklos uses milestones for [epics](AGILE.md), so no paid feature is needed; see [Storages](STORAGES.md)). You need an account that can create a group, projects and access tokens.
2. In it, create the **companion** project `hello-world-companion`, visibility **Private**. It holds the agent's instructions, settings and the backlog (the stories are its issues). It is trunk-based: its default branch is `main`.
3. Create the **source** project `hello-world-sources`, visibility **Public** (or Private while you try things out). It holds only the product's code: no agent file of any kind ever goes in it. It follows GitFlow: create a `develop` branch next to `main` and make `develop` the default branch.
4. Protect `main` and `develop` in the source project so that nobody pushes to them directly: changes reach them through merge requests only.
5. In the source project, require a successful pipeline before a merge request can be merged (*Settings > Merge requests > Merge checks > Pipelines must succeed*). The agent arms its merge requests to merge themselves as soon as the pipeline is green (see [How the agent uses CI](CI.md)), and this setting makes sure nothing red can merge.

For [Private Standalone](TOPOLOGIES.md#private-standalone), create one private project on GitFlow and skip the companion.

### 3.3 The local clone

The companion is the working folder; the source is cloned inside it, as its own repository, in a folder named `Repo`:

```powershell
cd C:\work
git clone https://gitlab.example.com/hello/hello-world-companion.git
cd hello-world-companion
git clone https://gitlab.example.com/hello/hello-world-sources.git Repo
```

The companion's `.gitignore` must hold one line, so the source is never committed into the companion:

```
/Repo/
```

You do not have to write it: when the companion has no `.gitignore` yet, the first launch writes it from the source folder setting ([9.1](#91-the-first-launch)), and you commit it with the other files the launch writes. When a `.gitignore` already exists but lacks the line, the first launch adds the line at its end and keeps every line already there (the one change the launch ever makes to an existing file); when it cannot (for example the file is read-only), the launch says so and you add the line yourself. The **Check** also reports a missing line (`configuration.source-ignore`): a "no" for a public source, a warning for a private one. The two repositories then sit one inside the other, each with its own history, and nothing links them except that line. If you clone the source under another name, set `KYKLOS_SOURCE_DIR` to that name: the same setting decides the folder the Bridge builds in, the `.gitignore` line and the default scenario, and the **Check** offers to update it when it finds the source under another name.

### 3.4 The Hello World project

In `Repo`, on a branch off `develop`, create a minimal solution with one library and one test project, for example:

```powershell
cd C:\work\hello-world-companion\Repo
git switch -c feature/initial-project develop
dotnet new sln -n HelloWorld --format slnx
dotnet new classlib -n HelloWorld -o src/HelloWorld --framework net10.0
dotnet new nunit -n HelloWorld.Tests -o tests/HelloWorld.Tests --framework net10.0
dotnet add tests/HelloWorld.Tests reference src/HelloWorld
dotnet sln add src/HelloWorld tests/HelloWorld.Tests
dotnet add tests/HelloWorld.Tests package coverlet.collector
dotnet add tests/HelloWorld.Tests package JUnitXml.TestLogger
```

The two packages added at the end matter: Kyklos proves test coverage with a coverage collector, and reads test results as JUnit reports in CI. A test project without them cannot earn its proof (see the [Proof Table](PROOF.md)). The solution format and the target framework are named on purpose: without them, the solution's file name (`HelloWorld.sln` or `HelloWorld.slnx`) and the framework depend on the newest .NET SDK installed, and the pipeline of part 8, which names `HelloWorld.slnx` and builds with the .NET 10 SDK image, would not find the solution or could not run its tests. If you change either one here, change the pipeline file to match. The pipeline file comes in part 8.

---

## Part 4: Where the work lives, and its credentials

### 4.1 The backlog: labels and the first epic

The stories live in the companion's issues. Kyklos drives them with a small set of labels (see [Storages](STORAGES.md) for what each one does). Create them in the group, so that both projects can use them; if you don't, the [Kyklos Bridge](COMPONENTS.md#kyklos-bridge) creates them when they are first needed.

| Label | Values to create |
|-------|------------------|
| `story` | (a single label) |
| [`kind::`](STORAGES.md#gitlab-storage-the-ssot-for-team-projects) | `kind::development`, `kind::analysis`, `kind::documentation`, `kind::ops` |
| `severity::` | `severity::critical`, `severity::high`, `severity::medium`, `severity::low` |
| `status::` | `status::todo`, `status::doing`, `status::blocked-on-issue`, `status::blocked-on-user`, `status::blocked-on-external`, `status::parked` |
| `ssdlc:phase::` | `ssdlc:phase::Requirements`, `ssdlc:phase::Design`, `ssdlc:phase::Implementation`, `ssdlc:phase::Testing`, `ssdlc:phase::Deployment`, `ssdlc:phase::Review` |
| `type::` | for example `type::feat`, `type::fix`, `type::docs`, `type::ci` |

Every open issue needs exactly one `severity::` label: the order in which the agent takes its work depends on it (see [How Kyklos chooses the next work](NEXT_WORK.md)).

Then create the first **[epic](AGILE.md)**: a milestone in the companion project whose title starts with the letter `E` and a two-digit number, then a short name (for example "First steps"). Every story belongs to an epic.

A project that keeps its stories in plain files instead (`STORY_BACKEND=filesystem`, see [Storages](STORAGES.md)) skips this section and the story token below.

### 4.2 The access tokens

Kyklos splits credentials by purpose (see [Secrets](SECRETS.md)): the agent can push code, but anything that acts on GitLab goes through the Bridge, which keeps those tokens on your machine and never hands them to the agent. Create these tokens, each with an expiry date you will remember to renew:

| Token | Created on | Scopes | What it is for |
|-------|-----------|--------|----------------|
| **Story token** | the companion project (or the group) | `api` | The Bridge reads and writes stories, notes, labels and milestones, and creates and arms merge requests. Stays on the host. |
| **CI token** | the source project (or the group) | `read_api` (`api` if the agent should create and arm merge requests there) | The Bridge reads pipelines, jobs, logs and test reports of the source project. Stays on the host. |
| **Push token** | the group that holds the companion and the source (a group access token), or the one project of a single-repository topology | `write_repository` only | The agent pushes its story branches, and in a companion topology the companion's trunk, with this one token: the Launcher wires it for the source repository (`KYKLOS_PUSH_REPO_URL`) and the companion repository (`KYKLOS_COMPANION_PUSH_REPO_URL`). The Launcher refuses to start a project whose push token could also call the API. |
| **Distribution read token** | wherever the Kyklos components are published for you | `read_api`, `read_repository` | Only for a marketplace of your own or a Bridge from a GitLab package registry. Not needed for the public Kyklos repository. |

A project access token reaches only its own project, so a single push token for two projects is a **group** access token on the group that holds both (a group with only those two projects keeps its reach narrow). How the Launcher checks each token at every launch is shown in [Secrets](SECRETS.md#how-the-secrets-travel-and-where-they-are-checked).

Keep each value only until section 4.4, where it goes into the credential store; you will not see it again in GitLab. Never put a token value in a file, a repository or a chat.

### 4.3 Give the agent its name

Every project or group access token acts through a **bot user** that GitLab creates for it. Its display name is the token's name, and its username is generated, for example `group_42_bot_4ffca233d8298ea1`. That username is what people see on every commit, note and merge request the agent makes, and what other agents use to tell the agent's replies from yours. Give it the agent's name, for example `hello-agent`, in one of these ways:

- **When you create the token,** name the token after the agent (for example `hello-agent`): the bot user's display name follows it on every GitLab instance.
- **On a self-managed GitLab, rename the bot user (an administrator does it):**
  1. Sign in as an administrator and open **Admin area > Users** (on older versions **Admin Area > Overview > Users**).
  2. Search for the token's name, or for the generated username (`group_<number>_bot_` or `project_<number>_bot_`), and open the bot user.
  3. Select **Edit**, set **Name** and **Username** to the agent's name (for example `hello-agent`), and select **Save changes**.
  4. Or, with an administrator token, through the users API: `PUT /api/v4/users/<user id>` with `name=hello-agent` and `username=hello-agent`.
  The token keeps working: it belongs to the user, not to its name.
- **On GitLab.com there is no administrator area, and GitLab's documentation describes no way to rename a token's bot user;** its username stays the generated one. Two supported alternatives:
  - name the token after the agent, so that at least the display name is the agent's;
  - or use a **service account** instead of a group access token: a top-level group Owner creates it under the group's **Settings > Service accounts > Add service account**, choosing its name and username (both can be edited later with **Edit** on the same page), or through the API (`POST /groups/<group id>/service_accounts` with `name` and `username`, edited with `PATCH /groups/<group id>/service_accounts/<user id>`). Add the service account to the group with the role the tokens need, and create its tokens with `POST /groups/<group id>/service_accounts/<user id>/personal_access_tokens` (scopes as in the table above). See GitLab's [service accounts](https://docs.gitlab.com/user/profile/service_accounts/) page for the tiers and limits.

Then tell the Launcher the name, so the agent recognises its own replies: set `KYKLOS_AGENT_NAME` (and `KYKLOS_ISSUES_SELF`, used by the messages between agents) to the bot user's username, and list any other name it answers to in `KYKLOS_AGENT_ALIASES`.

**The author of the agent's commits.** git puts a name and an e-mail address on every commit, and refuses to commit without them. Set both on the configuration's **Settings** tab: `KYKLOS_GIT_AUTHOR_NAME` (for example `Acme Build Agent`) and `KYKLOS_GIT_AUTHOR_EMAIL` (for example `build-agent@example.com`, or a no-reply address of your code host). At every launch the session start writes them into the container's git settings (`user.name` and `user.email`). Kyklos never makes an author up: when either is empty, nothing is written, the Launcher's **Check** shows a warning with the steps to fill them in, and the session is told why its commits will be refused. **For a public repository the author is published with every commit**, so choose a name and an address you are happy to show.

### 4.4 Start the Launcher, set its login, and store the secrets

Start the Launcher. It opens its control panel in your browser (it listens on your machine only; the address is printed too). The first time, the page asks you to choose a username and a password of at least 12 characters. **Do this right after the first start, before anything else.** Until a login exists, the page offers the form to whoever reaches it first, and that person chooses the login. Once it is set, everyone must log in. The Launcher keeps the username and a salted hash of the password in the Windows Credential Manager (entries `Kyklos:Launcher:Username` and `Kyklos:Launcher:Password`), never the password itself. Forgot the password? Delete those two entries and reload the page to choose a new login. If an organisation setting is missing, the Launcher says which one.

On the control panel's **Reference** page, use the **Credential store** form to store each token in the credential store, under a name of your choice, for example:

| Name | Value |
|------|-------|
| `HELLO_STORY_TOKEN` | the story token |
| `HELLO_CI_TOKEN` | the CI token |
| `HELLO_PUSH_TOKEN` | the push token |
| `KYKLOS_DISTRIBUTION_TOKEN` | the distribution read token, if you need one |

The configuration you create in part 6, and the organisation settings of part 1, refer to these **names**, never to the values. The values stay in the credential store; the Launcher reads them at launch time and hands each one only to the component that needs it.

**On Linux** there is no Windows Credential Manager: the same names are stored in a secrets server (`Launcher:Secrets:OpenBaoUrl`) or in the encrypted file vault (`Launcher:Secrets:VaultPath`), and the control panel says which one took each value. Once either is configured, they are the only places a secret is read from: a token that exists only in the Launcher's environment is reported as missing, including the registry token the Launcher itself uses to download the Bridge. The environment is read only on a host that configures neither.

### 4.5 The proof signing key, and sharing it between workstations

**What it is.** The proof signing key is a secret the Bridge uses to sign the evidence that a story's tests and checks really ran (its proof tokens and the lines of its coverage ledger). A story can close only when that signed evidence is verified with the same key. The agent never gets this key, so it cannot forge the evidence. Nobody types it: on the first launch the Launcher creates a random key and keeps it in this computer's credential store (`KYKLOS_PROOF_HMAC_KEY`), and it hands the key only to the Bridge process, never to the container or to the code the Bridge builds and tests.

**Where it comes from.** Two places, chosen per configuration by the setting `KYKLOS_PROOF_KEY_SOURCE` (the *key source*):

- **This computer's credential store** (`host`, the default): the key stays on this computer, so evidence signed here is verified only here.
- **A shared secrets manager** (`secrets-manager`, only for a Bridge you start yourself, see below): every computer that reads the same entry signs with the same key, so a story proven on one of your computers can close on another. The entry's name is the setting `KYKLOS_PROOF_KEY_SECRET_NAME` (the *shared entry name*, default `PROOF_SIGNING_KEY`); the previous key is kept under the same name followed by `_PREVIOUS`.

The pages never show a key, only its **fingerprint** (`sha256:` and 16 characters), a short code that identifies it: two computers that show the same fingerprint hold the same key. The Bridge reads the key when it starts, so a change takes effect at its next start.

**The Proof signing key panel.** The Launcher shows it under each saved configuration (the Bridge page shows the same panel under **Settings**). It says what the key is and where this configuration takes it from, shows the fingerprints, and has these buttons, each described on the panel itself:

| Button | What it does |
|---|---|
| **Change the key source** | Takes you to the `KYKLOS_PROOF_KEY_SOURCE` field of this configuration (it opens the Settings tab and shows the field even when the editor hides unset settings). Keep `host` for a Bridge the Launcher starts, also when your computers share a key (see below). It applies once you save the configuration and the Bridge starts again. |
| **Change the shared entry name** | Takes you to the `KYKLOS_PROOF_KEY_SECRET_NAME` field the same way. Change it only when your secrets manager keeps the key under another name, and use the same name on every computer that shares the key. |
| **Set a new key** | Makes a new random key; the current key is kept as the previous key, so evidence it signed is still verified. Your other computers keep their own key until you export the new one. |
| **Retire the previous key** | Deletes the previous key, so evidence signed with it is no longer verified. Use it after a key may have leaked: set a new key first, then retire the previous one. |
| **Export to the secrets manager** | Copies this computer's key into the shared entry; every computer that reads that entry signs with it from its Bridge's next start, and the key the entry held is kept as its previous key. |
| **Import from the secrets manager** | Copies the key of the shared entry into this computer's credential store; this computer's key is kept as the previous key. |

The four key buttons ask for a confirmation that repeats what the button does before anything changes. On the Bridge page the two setting buttons are not offered (the settings belong to the Launcher's configuration), and the key buttons work once you unlock changes with the **Operating modes** button.

**One workstation needs nothing more.** Share the key only when a story may move between workstations (another developer, a second machine): then a token minted on one verifies on the other, and the coverage a run measured on one counts on the other.

To share it:

1. On every computer, name the shared secrets manager in the Launcher's `appsettings.Production.json`: a secrets server (`Launcher:Secrets:OpenBaoUrl`, with its token in the environment variable that `Launcher:Secrets:OpenBaoTokenVariable` names, `KYKLOS_OPENBAO_TOKEN` by default) or an encrypted vault file (`Launcher:Secrets:VaultPath`, with its passphrase in the variable that `Launcher:Secrets:PassphraseVariable` names). Restart the Launcher. When both are set, the secrets server is used.
2. On the first workstation, open the configuration's **Proof signing key** panel in the Launcher (or the Bridge page, **Settings**, **Proof signing key**) and choose **Export to the secrets manager**. The confirmation repeats what the button does before anything changes.
3. On every other workstation, press **Import from the secrets manager** in the same panel, and leave the key source at `host`: the shared key is then in that computer's own credential store, where its Bridge reads it. Press **Change the shared entry name** first when the entry has another name. After the next start, every panel shows the same **fingerprint**; that is how you check the computers agree. A key itself is never shown, logged or sent. After a rotation, export the new key once and import it again on the others.

**The key source `secrets-manager` needs a Bridge you start yourself.** With it, the Bridge reads the shared entry through its own `Secrets` routing at each start. That routing must hold a Read rule that matches the entry's name and the same name followed by `_PREVIOUS`, with `AgentAccess` set to `Deny`, and a Write rule for the same names. The Launcher writes the routing of the Bridge it starts from the project's secret names only, and no configuration may name the key's entry there. So a Bridge started by the Launcher cannot read the shared entry, and with this source it refuses to start: use the import above.

**The doctor checks it.** The Launcher's **Check** button, the Bridge's **Health** page and the agent's `health` skill all run the check `keys.proof-signing-key` from the same check engine. It reports whether this workstation holds a key, where the key comes from (this machine's credential store or the secrets manager) and its fingerprint, never the key. With `KYKLOS_PROOF_KEY_SOURCE` set to `secrets-manager` it also reads the shared entry and compares the fingerprints.

On a new computer the Launcher holds no key yet, and its check answers a **warning**, not a "no": "a key will be created on this computer at the first launch; if your organisation shares a key, import it first". If this computer signs alone, nothing is needed: launch, and the key is created and stored. If your organisation shares one key, open the configuration's **Proof signing key** panel and press **Import from the secrets manager** before the first launch, then press **Check** again. If this computer's credential store cannot keep the key, the first launch stops and says so; fix the store. Only as a deliberate, temporary opt-out, `KYKLOS_ALLOW_UNPERSISTED_HMAC=1` starts the Bridge with a key for that session only, and evidence it signs is not verified after a restart. With `KYKLOS_PROOF_KEY_SOURCE` set to `secrets-manager`, the first launch still creates a separate key in this computer's credential store, and the check then reports it as different from the shared key until you import the shared one. With that setting the check stays a "no" while the shared entry is empty or no secrets manager is configured, because the Bridge then refuses to start. It is a "no" as well when the key is still stored only under its name from before the rename (the launch then creates nothing; run the credential script it names), and when a running Bridge has no key.

Each "no" names the panel button that fixes it:

| The doctor finds | Fix in the **Proof signing key** panel (Launcher configuration, or Bridge **Settings**) |
|---|---|
| this workstation holds no key (on the Bridge) | **Set a new key**, or **Import from the secrets manager** to take the shared one |
| the shared entry holds no key | **Export to the secrets manager**, on the workstation whose key everyone should share |
| the shared entry and this workstation hold different keys | **Import from the secrets manager** to use the shared key here, or **Export to the secrets manager** to share this workstation's key; a Bridge uses the change from its next start |
| the key is shared but no secrets manager is configured | set `KYKLOS_PROOF_KEY_SOURCE` to `host`, and import the shared key |

A store that cannot be read, or a secrets manager that does not answer within the check's time limit, is reported as "cannot tell" with the reason, never as a pass.

**Rotation.** **Set a new key** writes a new random key to the store the configuration uses (`host`: this machine's credential store; `secrets-manager`: the shared entry) and keeps the replaced key as the **previous key** (`KYKLOS_PROOF_HMAC_KEY_PREVIOUS`, or the shared entry's name followed by `_PREVIOUS`). The previous key still verifies what it signed and never signs anything new, so a rotation does not invalidate open stories at once. A Bridge picks every change up at its next start. **Retire the previous key** removes it, so what it signed stops verifying (in the Bridge whose page retired it at once, elsewhere at the next start). **After a leak: set a new key, then retire the previous one.**

**Who may change the key.** Only you, at the Launcher's or the Bridge's page: the Launcher's key actions need its login session and anti-forgery token and refuse a request made with the Launcher's token (the agent's requests through its Bridge carry that token), and a request that changes `KYKLOS_PROOF_KEY_SOURCE` or `KYKLOS_PROOF_KEY_SECRET_NAME` with that token is refused too. No setting of any configuration may name an entry the key is kept under (the Launcher's own entries, the default shared entry and every shared entry any configuration names, each with its `_PREVIOUS`), and the Launcher never reads such an entry for a launch, a check or a forward. The Launcher remembers every shared entry name it has protected in a record in its own state folder, so deleting, renaming or changing the configuration that named one leaves it protected; a request made with its token may not delete, rename or restore such a configuration, and if the record cannot be read, the Launcher reads no secret by a name taken from a setting until it is fixed. No configuration may serve a name the key is kept under to the agent (`KYKLOS_SECRETS`), and the Bridge refuses to start when its secrets routing would serve one to the agent, under any name or case that reaches the same stored entry.

**A story that moved.** The branch's CI pipeline counts on every workstation: each Bridge folds its reports into its own ledger, so the story needs no new run. With a shared key, the story's other signed records (its review and documentation tokens) verify there too. Kyklos no longer posts coverage receipts. One that an earlier version posted on the story can still be imported with `coverage_receipt_import` (the story and the comment's note id): the Bridge checks the archive against the fingerprint the receipt records and every line against the key (or the previous key), refuses anything else whole, and adds the facts to its own ledger, re-signed with the current key. Facts that verify only with a retired key are refused.

---

## Part 5: The agent

1. **The agent program.** Kyklos runs [Claude Code](https://code.claude.com/docs) inside the container. You need a Claude Code subscription or API account; the agent signs in to it the first time its session starts. The Launcher refreshes the agent program in the container before each session (`KYKLOS_CLAUDE_CODE_NPM_SPEC`, `@latest` by default, `off` to skip).
2. **How the agent is started** (`KYKLOS_AGENT_ARGUMENTS`). The field is free text that you edit freely, never a fixed list, so you can pass any argument your agent version accepts. Worked examples, each with what it allows and what it risks: (a) **empty** (the default): Claude Code's own default, which is auto mode on recent versions, where a classifier judges each action. (b) `--permission-mode default`: prompts for every write and command. (c) `--permission-mode acceptEdits`: edits and common file commands in the workspace run without a prompt while shell commands still prompt. (d) `--dangerously-skip-permissions`: no checks, neither prompts nor the classifier; any command runs except deny rules and critical-path `rm` prompts, and it is refused when the agent runs as root. (e) `--dangerously-skip-permissions --remote-control`: the same, and the session can also be driven from another device, so whoever holds that device controls an agent that never asks. These behaviours belong to the agent and can change with its version: check the agent's own documentation on permission modes for the version you run. The Check window reports the arguments the session will start with and what each flag means (`configuration.agent-arguments`, a warning for (d) and (e)), and the session prints them when it starts. In detail: left empty, which is the default, the agent starts with Claude Code's own default (auto mode on recent versions), and no remote-control session is opened. To run it unattended, set `--dangerously-skip-permissions`; the agent then acts with no prompts inside its container, so use it only on a project whose container and tokens you are content to leave to the agent. To follow the session from another device, add `--remote-control`. With `--dangerously-skip-permissions` (or `--permission-mode bypassPermissions`) the Launcher also records, inside the container, that the agent's one-time warning about that mode was accepted, so the session starts without waiting for you, and sets the bypass policy in the agent's settings (`permissions.defaultMode` is `bypassPermissions`, merged with the settings already there), so a session restarted inside the container without the flag does not fall back to the auto mode; the session prints a line saying so. The Launcher notes in a file of its own next to those settings (`kyklos-launcher-owned.json`) that it wrote that entry and which mode it replaced. Without the bypass it records nothing and removes an earlier acceptance record; it restores the mode the bypass replaced (or removes the entry when there was none) only when its own note says it wrote the entry and the entry still holds the bypass, so a mode you set yourself, the bypass included, is never changed. If that note cannot be read, a bypass mode still in the settings is treated as the Launcher's own (removed without a bypass, nothing restored), and the session start prints a warning saying so. When several `--permission-mode` flags are given, the last one applies, as it does for the agent: the checks count as switched off only with `--dangerously-skip-permissions` or when the last mode is `bypassPermissions`. A value with a refused character is reported as refused by the Check window, and the launch stops. `--allow-dangerously-skip-permissions` is accepted but records nothing. Never make the bypass a default: it is a choice per project. The project's value replaces the Launcher's host-wide default (`Launcher:Launch:ClaudeSession:ClaudeArguments`, also empty); only letters, digits, spaces and `. _ = / : @ + -` are accepted.
3. **The agent's identity.** The agent's GitLab identity is the bot user named in part 4; its Git author is the one configured in the container. It never uses the name or address of the account its agent program is signed in to.
4. **The Kyklos Plugin** (`KYKLOS`, on by default). It loads the policy, the hooks and the skills into every session. A project can use another marketplace (`KYKLOS_MARKETPLACE_URL`, and `KYKLOS_MARKETPLACE_TOKEN_NAME` for one that needs a token); the marketplace token is not one of the project's secrets.

---

## Part 6: The container

### 6.1 The Bridge settings

Each project's [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge) runs with a set of Bridge settings. Because those settings decide what the agent may reach, an agent must never be able to widen them. The [Launcher](COMPONENTS.md#kyklos-launcher) composes them at every launch from the project's configuration, which it keeps outside every workspace.

**The built-in default.** A new project needs nothing here. The default gives the Bridge the least privileged role, `Project`, and nothing else: every other value the Bridge gets comes from the project's own configuration (section 6.2). The Launcher holds the default in memory and never writes it to disk. The configuration check, the launch and the doctor each show a warning that says the project runs on the built-in default. It is expected and needs no action; where its steps suggest creating a settings file, use the settings below instead, because that file is no longer applied.

**The configuration is the one source.** Everything a project's Bridge needs beyond the default is a setting of the project's configuration (section 6.2 and the appendix):

- `KYKLOS_BRIDGE_ROLE`: the Bridge's role, `Project` (the default) or `Infrastructure`. **Only a person changes it, on the configuration page.** The Launcher's API refuses any change of a configuration's role by a machine client (a Bridge's launcher requests, or any tool using the Launcher's token), in either direction and by any write (save, create, copy, import, restore, rename or delete), so no agent can raise or lower the role of its own project or of another one.
- `KYKLOS_BRIDGE_ENVIRONMENT`: plain values for the Bridge process, one `NAME=value` per line (for example a test database's address).
- `KYKLOS_BRIDGE_ENV_SECRETS`: the names of secrets only the Bridge receives, separated by `;`; their values stay in the credential store.
- `KYKLOS_OWNER_ACCOUNTS`: the owner's GitLab accounts.
- `KYKLOS_BRIDGE_TREE_BINDINGS`: the folder bindings the Launcher cannot work out by itself, one `<folder>=<numeric project id>` per line. The Launcher already binds the workspace, a companion's nested source and the extra folders of the projects the Bridge serves.

**The retired settings file.** Earlier versions of the Launcher also read a Bridge settings file, `projects/<project name>/appsettings.Production.json` (formerly `bridge.appsettings.json`), in the Launcher's own folder, in its user data folder (on Windows `%APPDATA%\KyklosLauncher`) or in the folder that `Launcher:Projects:SettingsRoot` names. Since Launcher version 0.31 the file is no longer applied and is not passed to the Bridge. The Launcher only checks a file that still exists:

- **Every entry is already in the configuration:** a launch note names the file as safe to delete.
- **Some entries are missing from the configuration:** that project's launch stops, naming each entry (names only, never a value), the import below and the file's path, until you import the entries or delete the file. Other projects launch as usual.
- **A folder binding the Launcher works out by itself** (the workspace, a companion's nested source, a served extra mount), whose project GitLab cannot tell during that launch, does not stop the launch: a warning names it as not confirmed, and it is judged again at the next launch.

While such a file exists, the Bridge step never runs its PowerShell script, which reads only the file and ignores the configuration: a step set to `Script` under `Launcher:Launch:StepImplementations`, or a native step that would fall back to the script, stops the launch and names the setting to remove. The Launcher never changes or deletes the file itself. The Check reports the same (`configuration.bridge-settings-file`), and `configuration.bridge-role` names the role the Bridge runs with and where it comes from.

**Moving the file's values into the configuration.** While the project has a settings file, its configuration page shows **Import from the Bridge settings file**. Press it: the Launcher first only shows what the import would do, one row per entry of the file (imported into which setting, kept because the configuration already sets it, replaced because the configuration sets another value, left in the file and why, or a folder binding the Launcher now works out by itself). Press **Apply** to save it. The import never overwrites a value the configuration already has, adds new lines and names after the configuration's own, moves a folder binding into `KYKLOS_BRIDGE_TREE_BINDINGS`, and never changes the file: delete the file yourself once nothing is left in it. The Bridge's role moves only when a person presses the button on the page; an import asked through the API moves every other entry and reports the role as a person's to set. Save your own changes to the form first; an import is refused when the configuration changed elsewhere since you opened it. The Check reports entries only the file still holds (`configuration.bridge-environment`).

**The change history.** Every change of a configuration (create, save, delete, restore, copy, rename, import, the Bridge settings import, dropping defaults, the doctor's fix) is recorded by the Launcher, with the time, who made it (a person, by the Launcher login name, or a machine client), the action and each changed setting with its old and new value. Values are shown only for plain settings, and never when they look like a credential; a secret setting is recorded only as set or cleared. Read it on the configuration page's **Change history** panel, or at `GET /api/audit/config-changes`. It lives in the Launcher's own data folder, one file per month, and months older than 13 are removed when the Launcher starts. It replaces what version control of the retired settings file used to record.

**What protects the Bridge.** The agent's container can write only the project's workspace and its extra folders. A leftover settings file inside either is refused, and so is a project without one while a place the Launcher looks for it lies inside either, because an agent could then place a file there. The refusal names the place and the folder, with the steps to move the settings folder out.

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    L["Launch of project N"] --> D{"Every folder the Launcher<br/>looks in for a retired file is<br/>outside the workspace and<br/>every extra mount?"}
    D -->|"no"| X0["Refused: move the<br/>settings folder out"]
    D -->|"yes"| F{"Retired settings file<br/>still there?"}
    F -->|"no"| B["Bridge started with the settings<br/>of the configuration"]
    F -->|"yes"| E{"Does it hold entries the<br/>configuration lacks?"}
    E -->|"yes"| X1["Refused: import them<br/>or delete the file"]
    E -->|"no"| N["Launch note: the file<br/>is safe to delete"]
    N --> B
```

### 6.2 The project configuration

On the configurations page, create a configuration named `hello-world-sources`. The **Essentials** card lists the settings most projects need; for this project, set:

| Setting | Value here | Purpose and effect |
|---------|-----------|--------------------|
| `PROJECT_NAME_OVERRIDE` | `hello-world-sources` | the project's stable name: it decides the Bridge's port, the container's name and the per-project folders. Two names can lead to the same port; the Launcher then refuses the second project and names the first. Empty, the project takes the configuration's name |
| `WORKSPACE_PATH` | `C:\work\hello-world-companion` | the folder mounted into the container as the workspace. It must already exist |
| `KYKLOS_GITLAB_URL` | `https://gitlab.example.com` | the GitLab the stories and CI verbs talk to; required while the stories are in GitLab. With the story token below it is the only GitLab address you set: the Launcher derives the rest (see [One address, one token](#one-address-one-token)) |
| `STORY_BACKEND` | `gitlab` | where the stories live (`filesystem` keeps them in files) |
| `STORY_GITLAB_PROJECT` | the companion project's number | the project whose issues hold the stories |
| `STORY_GITLAB_TOKEN_ENV` | `HELLO_STORY_TOKEN` | the name of the story token. When neither the Bridge nor this token can reach GitLab, the guards that check a story close, a hand merge or an arm refuse it and name this setting; they never let it through unchecked |
| `KYKLOS_PROJECT_TOPOLOGY` | `PriComPubSou` | the topology of part 3 (`PriSta` for Private Standalone, `PriComPriSou` for Private Companion + Private Sources, `PriSouPubArt` for Private Sources + Public Artifacts); the shape, source folder and workflow are derived from it, and the first launch writes them into the workspace |
| `KYKLOS_SOURCE_DIR` | `Repo` | the folder inside the workspace that holds the source (companion layouts only; `Repo` when empty). It decides together the folder the Bridge builds and tests in, the companion's `.gitignore` line and the default scenario |
| `KYKLOS_PUSH_REPO_URL` | the source project's clone address | the repository the push credential is wired for |
| `KYKLOS_COMPANION_PUSH_REPO_URL` | the companion's clone address | the companion, wired with the same push credential (companion topologies only) |
| `KYKLOS_PUSH_TOKEN_ENV` | `HELLO_PUSH_TOKEN` | the name of the push token |
| `KYKLOS_SECRETS` | `HELLO_STORY_TOKEN;HELLO_CI_TOKEN;HELLO_PUSH_TOKEN` | the secret names the Launcher serves to this project; API tokens among them stay on the host for the Bridge |
| `KYKLOS_SECRETS_MODE` | `bridge` | the Bridge serves secrets on demand, so the values are not in the container's environment |
| `KYKLOS` | `1` | the Kyklos Plugin on (the default) |
| `KYKLOS_ENV` | *(leave empty)* | **optional:** extra names to pass into the agent's session, for variables the Kyklos does not declare (a tool of your own that reads one). Every setting of this table and of part 8 reaches the session by itself whenever the configuration sets it, including the names of tokens (`STORY_GITLAB_TOKEN_ENV`, `KYKLOS_PUSH_TOKEN_ENV`, `KYKLOS_CI_TOKEN_ENV`, `KYKLOS_ISSUES_TOKEN_ENV`), which the session's guards read to find their token; see [What reaches the agent's session](#what-reaches-the-agents-session). A listed name with no value is skipped with a warning at launch. A setting of this table or of part 8 named in the list is reported as unnecessary (a warning, never an error), and removing a setting that only repeats its default also removes its name from the list |

The CI settings are set in part 8; they reach the session by themselves too.

#### What reaches the agent's session

The Launcher passes into the agent's session, as plain variables, every setting the Kyklos reads there, whenever the configuration sets it (or the Launcher derives it, see [One address, one token](#one-address-one-token)): no list is needed, and the Doctor's check `configuration.session-settings` confirms that each one arrives. What does not travel, and why:

- **a credential's value** (a token, a password, a key): it reaches the container only as a served secret, through `KYKLOS_SECRETS`; listing it in `KYKLOS_ENV` does not copy it in either. The **name** of a credential does travel, because it is not a secret;
- **a setting only the Launcher or the Bridge reads** (for example `WORKSPACE_PATH`, or the Bridge's own settings): the agent has no use for it;
- **a host-only or reserved name** (the proof-token key, `PATH` and the other process variables): refused even when listed, with a warning.

`KYKLOS_ENV` adds names beyond these, for variables the Kyklos does not declare.

Optionally, the project's **own names** ([`KYKLOS_OWN_NAMES`](WORKFLOW.md#launcher-opt-outs)): the product and customer names this project may write in its own source, and in any other repository its session writes, although they are on the organisation's disclosure list.

#### One address, one token

The GitLab address (`KYKLOS_GITLAB_URL`) and the story token's name (`STORY_GITLAB_TOKEN_ENV`) are the only GitLab settings a project needs. From them the Launcher derives every GitLab setting the configuration leaves empty, and passes the derived values to the Bridge and into the agent's session the same way as the settings you set:

| Derived setting | Derived value | When |
|-----------------|---------------|------|
| `STORY_GITLAB_API` | the address without a trailing slash, with `/api/v4` added once | an address is set |
| `KYKLOS_CI_API` | the same API address | the address is HTTPS |
| `KYKLOS_ISSUES_API` | the same API address: agent messaging is on | the address is HTTPS, `KYKLOS_BRIDGE_COORDINATION` is not `off`, and the Bridge can read the story token (in the `bridge` secrets mode, the name is among `KYKLOS_SECRETS` or `KYKLOS_HOST_SECRETS`) |
| `KYKLOS_ISSUES_TOKEN_ENV` | the story token's name | the issues address is derived, or you set one on the same GitLab as `KYKLOS_GITLAB_URL`. An issues address on another GitLab never gets the story token: name its own token, or the launch is refused |

A value you set yourself always wins. `KYKLOS_BRIDGE_COORDINATION=off` turns agent messaging off, in the Bridge, the session and the Doctor alike. Inside the container the Kyklos also finds the API from `KYKLOS_GITLAB_URL` alone, and in the `bridge` secrets mode, where the container holds no GitLab token, its story tool sends every story read and write through the Bridge's story verbs, so no story operation needs the container to reach GitLab itself. This needs the story workflow in mode `on` (`KYKLOS_SSDLC_MODE` on, or empty with the story token named): in `shadow` mode the Bridge only compares and never saves, so the story tool refuses each write and names this fix, and the configuration check warns about it. The configuration check and the Doctor judge the derived values too.

#### One value everywhere

Every place that reads a setting reads the same value: the configuration page, the configuration check when you save, the clean-up of copied defaults, the first-run setup, the Doctor and the launch. A setting you set keeps your value. A setting you leave empty takes the value the launch would give it: the GitLab settings derived from the one address and token above, the story workflow switched on by the story token, the repository shape derived from the topology (`KYKLOS_REPO_SHAPE` is `companion` for `PriComPubSou` and `PriComPriSou`), and otherwise the default in the appendix. The launch passes a derived value into the container like a value you set.

- **The page follows the form, not only what is saved.** When you change a setting other settings depend on (the topology, the repository shape, the GitLab address, the story token, the story backend, the Kyklos switch), the page asks the Launcher again, a moment after you stop typing, which settings apply, which are required and what an empty one becomes. Choosing a companion topology shows the source folder (`KYKLOS_SOURCE_DIR`) with its default `Repo` at once, before you save, and the shape's **Default** choice reads `Default (companion)`. The page asks again after each save. If the Launcher cannot answer, the page keeps what it showed and says "Could not refresh the defaults; Save still checks them."
- **The clean-up of copied defaults never changes what a setting means.** It offers to remove a saved value only when the setting would take the same value without it. A saved `KYKLOS_REPO_SHAPE=internal` under a companion topology is your choice, not a copied default: it is kept, because removing it would switch the project to the companion layout.

Press **Save**, then press **Check** on the configuration ([Checking a configuration](#checking-a-configuration)). The check runs before anything is launched and reports **every** problem it finds in one answer, field by field: a missing setting, a workspace folder that does not exist, a leftover Bridge settings file inside the workspace or an extra folder, a project name whose Bridge port another project already uses, a missing organisation setting. Fix them all, then save again until the check confirms the configuration. The configuration's secrets view then shows each declared secret as available or missing: all of them must be available before the first launch.

#### Wiring a project by hand, without the Launcher

At every launch the [Launcher](COMPONENTS.md#kyklos-launcher) starts the project's [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge), installs the [`Kyklos Plugin`](COMPONENTS.md#kyklos-plugin) in the agent's session and connects the two. Do these steps yourself only where you run the agent without the Launcher. `5180` below stands for the port you choose for the project's Bridge.

1. **Start the Bridge** for the project's solution (installed from NuGet.org, or with `dnx`):

   ```bash
   kyklos-bridge --port 5180 --solution <solution>
   ```

   To protect the verbs that act with your credentials, give the Bridge a shared secret in the variable `KYKLOS_BRIDGE_AUTH_TOKEN` of its environment, read from your credential store when you start it, never written into a file. Without it, the verbs that act with a host credential (secrets, CI, issue tracker, stories) are refused. When Docker is not running or cannot be read by your user, the Bridge listens on loopback only and says so in a warning; set `KYKLOS_BRIDGE_BIND` to choose the address yourself.

2. **Check that the Bridge answers.** The agent's session talks to the Bridge with [MCP](https://modelcontextprotocol.io/) requests posted to `/mcp`; a plain `GET` of `/` or `/mcp` is refused. Send it the MCP `initialize` request, which needs no secret:

   ```bash
   curl -s -X POST http://127.0.0.1:5180/mcp -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}'
   ```

   On Windows, in PowerShell:

   ```powershell
   (Invoke-RestMethod -Method Post -Uri http://127.0.0.1:5180/mcp -ContentType 'application/json' -Body '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}').result.serverInfo
   ```

   **Expected:** an answer whose `result.serverInfo` holds the name `KyklosBridge` and the version (`"serverInfo":{"name":"KyklosBridge","version":"<version>"}` in the `curl` output). A shorter check of the same Bridge is `curl -s http://127.0.0.1:5180/api/status`, which answers one line starting with `KyklosBridge on :5180 (v<version>)` and naming the solution. No answer at all means no Bridge listens on that port: read the Bridge's console output.

3. **Install the Plugin** in Claude Code, where the agent runs (inside its container, or on the machine itself):

   ```bash
   claude plugin marketplace add https://github.com/DogmaSolutions/Kyklos.git
   claude plugin install kyklos@dogmasolutions
   ```


4. **Connect the session to the Bridge.** Put this `.mcp.json` at the root of the workspace the agent opens (from inside a container, the host is `host.docker.internal`; on the machine itself, use `127.0.0.1`):

   ```json
   {
     "mcpServers": {
       "KyklosBridge": {
         "type": "http",
         "url": "http://host.docker.internal:5180/mcp",
         "headers": { "X-Bridge-Auth": "${KYKLOS_BRIDGE_AUTH_TOKEN}" }
       }
     }
   }
   ```

   The server name must be exactly `KyklosBridge`: the Plugin's [hooks](HOOKS_AND_SKILLS.md#how-a-hook-decides) and [skills](HOOKS_AND_SKILLS.md#how-the-agent-knows-what-to-do-skills) call its tools as `mcp__KyklosBridge__*`. Claude Code replaces `${KYKLOS_BRIDGE_AUTH_TOKEN}` with the value of that variable in the session's environment, so the secret is never written in the file. **Check:** in the session, `/mcp` lists `KyklosBridge` as connected.

#### Documentation kinds

A story's Proof Discipline lists, under **Documentation**, one tick box per kind of documentation the project knows
(developer onboarding, the user manual, the public web documentation, and so on). For each ticked kind, a proven
Documentation row must cite at least one file of that kind that the story changed, or a statement that the story does
not affect it (see [the Documentation dimension](PROOF_DIMENSION_DOCUMENTATION.md#per-kind-check)). The project setting
`KYKLOS_PROOF_DOCUMENTATION_KINDS` defines the kinds; leave it empty to use the built-in seven.

The value is a list, not JSON: items separated by `;`, each `Name|on|pattern,pattern`:

- **Name**: the kind's name, as the tick box shows it (letters, digits, blanks and `. _ & ' / -`; no parentheses).
  `blob` is reserved (it names a changed document of no kind) and is refused.
- **on** or **off**: whether a new story starts with the kind ticked.
- **patterns**: comma-separated paths relative to the repository. `*` stands for any characters except `/`, `?` for one
  character, `**` for any number of folders. Letter case is ignored; a blank is part of a name (`docs/User Manual/**`). Prefix a pattern with `companion:` or `source:` to
  restrict it to that repository of a companion topology. `tool:doc_build` counts a manual built with the `doc_build`
  tool for the story.

Example, a project with its own onboarding folder and a generated manual:

```text
Developer onboarding|on|CONTRIBUTING.md,docs/dev/**;User web documentation|on|README.md,docs/**/*.md;User manual|off|tool:doc_build,docs/manual/**
```

What happens when something is wrong:

- **An item that does not follow the form** (for example `Manual|maybe|docs/**`) is refused when the configuration is
  saved. If such a value reaches the Bridge anyway, the item is left out, the Bridge's doctor names it, and no story is
  refused because of it.
- **A kind with no pattern** asks nothing until it has one; the doctor, the drafted row, `proof_discipline_get` and every
  refusal of `proof_set`, `proof_validate` and the close name it, as they name a ticked kind the catalogue no longer holds.
- **A pattern that matches every file** (`**`) is reported by the doctor: any change would count as a document of that
  kind.

`KYKLOS_PROOF_DOCUMENTATION_KINDS_CHECK` switches the per-kind check; it is on by default, and `false` is the opt-out.
With `false` the tick boxes are still shown, and the Documentation row is judged as it was before the kinds existed.

#### Closing before the merge

Two project settings give a new story the values of its Proof Discipline's **Workflow** item (see
[the Workflow item](PROOF.md)); the owner can change both on each story:

- `KYKLOS_PROOF_WORKFLOW_CLOSING`: `OnMergeCompletedInTrunk` (the default) closes a story only once its work is merged on
  the trunk; `OnProofComputedLocally` lets it close as soon as its proof is complete and its merge request is open, armed
  to merge when its pipeline succeeds, and has a head pipeline on its head commit that is running, pending or passed.
- `KYKLOS_PROOF_WORKFLOW_REOPENING`: what the Bridge does when the merge request's head pipeline then fails: `OnRedCI`
  (the default) reopens the story with a note naming what to fix; `Never` only posts the note.

Each Bridge keeps its watch lists in its state folder, one file per Bridge and per project it serves.

The Bridge reads both when it starts; a value it does not know keeps the default.

---

## Part 7: Build and test

The [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge) builds and tests the project on the host, where the SDK, the devices and the real operating system are; the container only edits code. Three settings decide how:

| Setting | Purpose | Effect |
|---------|---------|--------|
| `BUILD_EXECUTION` | the build channel: `bridge` (builds and tests run on the host through the Bridge) or `local` (in the container) | with `bridge`, a bare `dotnet build` or `dotnet test` in the container is refused and the agent uses the Bridge's `build` and `run_tests` verbs. Set it to `bridge` here: the Launcher passes it into the agent's session, and the first launch also writes the line `BUILD_EXECUTION=bridge` into the workspace's `.claude/standards.env` when that file does not exist yet ([9.1](#91-the-first-launch)), so a session started without the Launcher reads the same channel |
| `KYKLOS_BRIDGE_SOLUTION_FILE` | the solution the Bridge builds and tests | without it, the Launcher looks for a single solution file in the workspace and does not guess between several |
| `COVERAGE_THRESHOLD` | the line-coverage floor the changed code must meet | a story whose changed lines are below it cannot earn its Test Discipline proof |

For long or special suites: `KYKLOS_BRIDGE_RUN_TIMEOUT_SECONDS` (the time limit of one run), `KYKLOS_BRIDGE_RUNSETTINGS` (a `.runsettings` file for every run), `KYKLOS_BRIDGE_SEQUENTIAL` (one test host at a time, for suites that share a device), `KYKLOS_BRIDGE_CAP_ADVISORY` (mute the advice about build-node caps), `KYKLOS_BRIDGE_RUN_PRIORITY` (`normal` turns off the lowered priority of runs) and `KYKLOS_BRIDGE_RESOURCES` (a host resource, such as a shared database, held by one run or one running application at a time). A product bound by a contract can also declare its contract requirements: `KYKLOS_CONTRACT_GRAPH_FILE` names a YAML file the bridge answers questions about through its `contract_` verbs (Beta; [Contracts](CONTRACTS.md) shows the format and a worked example). The [appendix](#appendix-every-project-setting) lists the rest. The bridge builds and tests separate checkouts (for example the git worktrees of parallel agents, named with `tree`) at the same time, up to `KYKLOS_BRIDGE_PARALLEL_RUNS` runs at once, an environment variable of the host (1 to 8; when unset, the host's cores divided by 8, from 1 to 4); runs of the same checkout always wait for each other, and `KYKLOS_BRIDGE_PARALLEL_RUNS=1` runs one at a time. A tree outside the solution root must be a git worktree (made with `git worktree add`) of a repository the bridge serves, under one of its tree roots. The read-only `run_plan` verb says whether a run of a tree would start now, wait behind a run of the same checkout, or wait for a free slot, and the bridge page's Runs page shows the runs in flight and queued. An application started with `host_app_start` holds its checkout while it runs, so builds and tests of that checkout wait for it.

---

## Part 8: CI, and how the agent pushes

### 8.1 A runner and the pipeline

The pipeline of the source project needs a runner that can build and test .NET. A runner with the Docker executor and a .NET SDK image (for example `mcr.microsoft.com/dotnet/sdk`) is enough for the Hello World project. Register it for the source project or the group (*Settings > CI/CD > Runners*). On GitLab.com, the shared runners already work.

Add a `.gitlab-ci.yml` at the root of `Repo` that restores, builds and tests the solution with coverage, and publishes the test report, for example:

```yaml
stages: [test]

test:
  stage: test
  image: mcr.microsoft.com/dotnet/sdk:10.0
  script:
    - dotnet test HelloWorld.slnx --collect "XPlat Code Coverage" --logger "junit;LogFilePath=test-results/{assembly}.xml"
  artifacts:
    when: always
    reports:
      junit: "**/test-results/*.xml"
```

Push the `feature/initial-project` branch of part 3, open a merge request into `develop`, check that the pipeline is green, and merge it. From now on the agent takes over this kind of work.

### 8.2 The CI settings

| Setting | Value here | Purpose and effect |
|---------|-----------|--------------------|
| `KYKLOS_CI_PROJECT_ID` | the source project's number | the project whose pipelines the agent watches after a push |
| `KYKLOS_CI_TOKEN_ENV` | `HELLO_CI_TOKEN` | the name of the CI token (add it to `KYKLOS_SECRETS`) |
| `KYKLOS_CI_MONITOR` | `1` | the closed loop: the agent may push its own branches and watches the pipeline each push triggers; see 8.3 |

The Bridge's own CI verbs take their project and token from the story settings; `KYKLOS_BRIDGE_CI_OFF_REASON` (set to the reason) turns them off for a project without CI.

### 8.3 How the agent pushes, per topology

Pushing is a privileged act, and the agent never pushes a trunk of a GitFlow repository, a `release/*` or `support/*` branch, a tag, or with force. What it may push depends on the topology and on one setting, `KYKLOS_CI_MONITOR`:

| Topology | `KYKLOS_CI_MONITOR` not `1` | `KYKLOS_CI_MONITOR=1` |
|----------|-----------------------------|------------------------|
| Private Standalone | the agent pushes nothing; it commits, and a person pushes the story branch with its merge request | the agent pushes its own `feature/*` and `hotfix/*` branches, each with a merge request armed to merge itself when the pipeline is green, and watches that pipeline |
| Private Companion + Public Sources, Private Companion + Private Sources | the agent pushes nothing: neither the source's story branches nor the companion's trunk. Its companion commits stay local until a person pushes them | the agent pushes the source's story branches as above, **and the companion's trunk** (`main`), which is trunk-based bookkeeping committed straight to its trunk |
| Private Sources + Public Artifacts | the agent pushes nothing | the agent pushes the private source's story branches as above; the public artifact repository is written only by the pipeline, never pushed by hand |

The Launcher's **Check** reads the same settings. Its checks `capability.push-branches` and `capability.push-companion-trunk` answer a **warning** ("a person pushes") when neither `KYKLOS_CI_MONITOR` nor `KYKLOS_ALLOW_PUSH` is `1`. With either one set they answer "yes", or "no" when the push repository (`KYKLOS_PUSH_REPO_URL`, or `KYKLOS_COMPANION_PUSH_REPO_URL` for the companion) is empty.

What else a push needs:

- **The credential.** `KYKLOS_PUSH_REPO_URL`, `KYKLOS_COMPANION_PUSH_REPO_URL` and `KYKLOS_PUSH_TOKEN_ENV` (section 6.2): the Launcher wires the push token for exactly those repositories, and the token can only write repositories.
- **How a branch closes** (`FEATURE_BRANCH_CLOSE_MODE`, and `HOTFIX_BRANCH_CLOSE_MODE` for hotfixes): `mr-automerge` (a merge request armed to merge itself on green, the usual choice with CI), `mr` (a merge request merged once mergeable), `push`, or `local` (merged locally and deleted, for a repository without a remote workflow).
- **The merge gate** (`KYKLOS_MERGE_GREEN`, on by default): a story branch is not merged into a trunk locally without a green pipeline.
- **The tree rule** (`KYKLOS_MERGED_TREE_RULE`, on by default): a branch behind its trunk whose merge with the trunk's current head changes no file counts as current, for arming and merging, so it needs no new pipeline; `0` leaves the decision to the file rule alone.
- **A green full-solution build (.NET repositories).** In a repository with a `.slnx` solution, a `feature/*` or `hotfix/*` push is refused until a green build of the whole solution is recorded for the pushed commit, because only that build runs the solution's style rules. The refusal names the recorder to run and its route, read from `BUILD_EXECUTION` (part 7): with `bridge` the recorder builds on the host through the Bridge, never in the container, so it is the way to go where local builds are forbidden; with `local` it builds in the container; when `BUILD_EXECUTION` is not set, set it first.
- **A push-authorised session** (`KYKLOS_ALLOW_PUSH=1`) may push trunks and shared repositories. It is meant for the one session your organisation names for that in its Corporate policy; a project session leaves it unset.

When a push is refused, the refusal explains itself in three parts:

- **Why:** the kind of push, one of a trunk (`main`, `master` or `develop`), a `feature/*` or `hotfix/*` branch, a `release/*` or `support/*` branch, a tag, a force push, every branch at once (`--all`, `--branches`, `--mirror` or `--prune`), a detached HEAD, or another branch name. An option is recognised in every shortened form git accepts, such as `--force-w`.
- **What it read:** the topology (with the repository's role, such as companion, source or standalone, and its branch model, trunk-based or GitFlow), and the values of `KYKLOS_CI_MONITOR` and `KYKLOS_ALLOW_PUSH` as the session sees them (`not set` when they are absent).
- **What would allow it:** `KYKLOS_CI_MONITOR=1` for the session's own `feature/*` or `hotfix/*` branch, or for the trunk of a trunk-based repository such as the companion; only `KYKLOS_ALLOW_PUSH=1` (the push-authorised session) for any other trunk, a `release/*` or `support/*` branch or a tag; no setting for a force push by a project session, a detached HEAD or another branch name, where the refusal says what to do instead.

Compare what it read with the table above. The commonest case: in a companion topology, `KYKLOS_CI_MONITOR` is not set to `1` in the project's configuration, so the agent's `git push origin main` from the companion is refused and its bookkeeping commits stay local. Set `KYKLOS_CI_MONITOR=1`, save, and launch again; the next push of the companion's `main` goes through.

---

## Part 9: The first launch and the final check

### 9.1 The first launch

Press **Launch**. The [Launcher](COMPONENTS.md#kyklos-launcher) first runs the same checks as the **Check** button ([Checking a configuration](#checking-a-configuration)), checks what each token is allowed to do, makes sure Docker is running, starts the [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge) on the host, builds and starts the development container with the agent and the [`Kyklos Plugin`](COMPONENTS.md#kyklos-plugin), and opens the agent's session in a new terminal. The first launch takes a while, because it builds the container image; later launches reuse it. The launch page shows each of these steps; if the launch stops, the step that failed is marked with the reason.

Before the Bridge and the container start, the launch runs the **first-run project setup**: it writes into the workspace the project files a new Kyklos project needs and does not have yet, from the configuration alone:

| File | What it holds |
|------|---------------|
| `CLAUDE.md` | a neutral starter for the project's own rules, with the `## Repository model` section of the chosen topology, so the agent needs no interview |
| `.claude/standards.env` | the layout settings the Plugin reads (`KYKLOS_PROJECT_TOPOLOGY` and what derives from it, the source folder for a companion) and the build channel when `BUILD_EXECUTION` is set |
| `.gitignore` | companion layouts only: the line that keeps the source folder out of the companion (for example `/Repo/`) |
| `scenarios/default-scenario.md` | the default [scenario](HOOKS_AND_SKILLS.md#how-the-agent-knows-what-to-do-skills): the single solution of the folder the Bridge builds in. It is written once that folder holds exactly one solution file |
| `.gitattributes` | the line-ending attributes: text files with LF, Windows command scripts with CRLF, binary files never converted |

A file that already exists is never replaced, whatever it holds: only missing files are written, each to a temporary file that is then moved into place, so an interrupted launch never leaves a cut-off file. The one exception is a companion's existing `.gitignore` without the source folder's line: the line is added, and nothing in the file is removed. The files the first launch writes are untracked until you commit them, so the Check's offer to switch a leftover branch to the default branch refuses until they are committed (section 9.2). The launch notes name every file written and every file already present. Its warnings say why a file was not written: without a chosen layout (`KYKLOS_PROJECT_TOPOLOGY`), one warning names every file the setup skipped (`CLAUDE.md`, `.claude/standards.env` and the default scenario); other warnings name a single file (for example no solution in the source folder yet, a file that could not be written, or a `.gitignore` the source folder's line could not be added to). The setup is on by default; `KYKLOS_FIRST_RUN_SETUP=off` is the one opt-out.

### 9.2 The first session: commit the project files

In the session, sign in to the agent when asked. Ask the agent to commit the files the first launch wrote to the companion (section 9.1). The repository model is already declared ([Private Companion + Public Sources](TOPOLOGIES.md#private-companion--public-sources), the source in `Repo`, the companion trunk-based, the source on GitFlow), so the agent starts working without asking you about it. To change the model later, change `KYKLOS_PROJECT_TOPOLOGY` in the configuration and ask the agent to run the [`kyklos:ssdlc-repo-model`](HOOKS_AND_SKILLS.md#how-the-agent-knows-what-to-do-skills) skill, because the launcher never changes a file that exists.

### 9.3 The final check

Run these checks once, in order; together they prove the whole set-up. Each failed check names the part to go back to.

1. **The configuration.** Press **Check** on the configuration: it says that nothing needs attention and every secret is available (part 6). With the Bridge running, its **Health** page shows the same verdicts for the checks it can run ([Checking a configuration](#checking-a-configuration)).
2. **The launch.** The launch page marks every step as done, and `docker ps` lists a running container whose name contains the project name.
3. **The Plugin.** In the session, `/plugin` lists `kyklos` as installed (part 1, the marketplace).
4. **The Bridge.** In the session, `/mcp` lists `KyklosBridge` as connected, and the Bridge's `get_status` names the project's solution (parts 6 and 7).
5. **The model and the build channel.** `.claude/standards.env` in the workspace declares the topology and `BUILD_EXECUTION=bridge` (sections 9.1 and 9.2, part 7).
6. **The backlog.** The Bridge's `next_work` answers for the story project, without an error about the token or the project (part 4). What it answers is explained in [How Kyklos chooses the next work](NEXT_WORK.md).
7. **The identity.** The agent's first note on a story shows the agent's name (section 4.3).
8. **A push.** With `KYKLOS_CI_MONITOR=1`, the agent's first companion commit reaches the companion's `main` on GitLab (part 8).

### 9.4 Ask for a change

Describe a small change in plain words, for example: "add a `Greeter` class that returns `Hello, <name>!`, with tests". The agent follows the policy's operating manual ("How a story is worked, step by step"; see [The Kyklos workflow](WORKFLOW.md)):

1. it creates a story in the companion's issues, with its severity, its [epic](AGILE.md) (`E01`) and a specification (requirements, use cases, failure modes, acceptance criteria and a risk assessment);
2. it works on a story branch of the source, builds and tests on the host through the Bridge, and earns the coverage proof for the lines it changed;
3. an [adversarial review](ADVERSARIAL_REVIEW.md) is run and recorded on the story;
4. it pushes the branch, opens a merge request into `develop` and arms it, so that it merges itself when the pipeline is green;
5. once merged, it fills the story's [Proof Table](PROOF.md) from the evidence the tools produced, and closes the story.

Anything the agent may not do on its own (publishing outward, deleting shared things, a new blocking gate) stops for you, with a question on the story itself.

Before the agent asks you for a click, a permission or a credential, it searches how the project's own tests and scripts already do the same thing (sign in, for example as the local development administrator the tests use; seed data; start the application) and uses that, and its question says what it searched. When it really lacks a credential, it never asks you to paste the value; it asks you to forward it through the Launcher. These steps are for credentials other than GitLab tokens (an application login, a service password): a GitLab API token stays on the host, where the Launcher keeps it for the Bridge or refuses the launch.

1. In the control panel's **Credentials and tokens** section (section 4.4), store the value under a name of your choice in environment-variable style: letters, digits and underscore, not starting with a digit, and without the word `GITLAB`, because a name containing it is always treated as a GitLab token. The Launcher adds its own credential-store prefix itself.
2. Add that name to the project's `KYKLOS_SECRETS` setting (names separated by `;`). For a secret that is not a GitLab token, add it also to `KYKLOS_SECRETS_NOT_GITLAB`; otherwise the launch refuses it as a possible API token.
3. Launch the project again.

The agent then reads the value with `$(bridge-secret <NAME>)` inside the one command that uses it, and never prints it. This is the "Search before you ask" rule of the policy.

## Checking a configuration

Kyklos checks a configuration before it is launched, and again whenever you ask. The check actively reaches what the configuration points to: it opens the addresses, tries each token, reads the project numbers and looks at the folders, Docker and the Bridge settings, and says what will and will not work. Two places show the result.

**The Launcher's Check window.** Press **Check** on a configuration on the configurations page; **Launch** opens the same window first. Each check shows its answer as it arrives (with the time left for those still running):

- **yes**: it works.
- **no**: it will not work as configured.
- **cannot tell**: the check could not get an answer (the network, a secret store or Docker did not reply). It is never a pass.
- **warning**: nothing blocks the launch, but read it.
- **does not apply**: this configuration does not use it.

What needs attention (**no** and **cannot tell**) is listed first, then the warnings, then the rest, so a long list never hides a problem. Each such finding says what was found, why it matters, and gives **numbered steps** to fix it. Each step is one action and names where to do it with the labels you see in the Launcher (the configuration, the section, the field, the button); the last step is to press **Check** again. **Copy report** copies the whole report, with no secret value in it, so you can send it to your agent or to whoever helps you; the composed policy of the configuration can be opened at the bottom of the window.

When you press **Launch** and nothing answers "no" or "cannot tell", the window closes by itself and the launch goes on (warnings are shown on the page). Otherwise it stays open and offers **Cancel**, and **Force Launch** only when every finding may be forced. A finding that cannot be forced says so on its row, and the launch stays refused until you fix it. Force a launch only for a finding you understand and accept: it fixes nothing.

Four checks of the Check window concern a new project's first sessions:

- **The agent arguments** (`configuration.agent-arguments`): always shows the arguments the agent will start with (this configuration's `KYKLOS_AGENT_ARGUMENTS`, else the Launcher's host-wide default) and what each flag means; it is a **warning** when they switch the permission checks off (`--dangerously-skip-permissions`, or `--permission-mode bypassPermissions`), never a refusal. The session prints the same arguments when it starts.
- **The commit author** (`configuration.commit-author`): a **warning** when `KYKLOS_GIT_AUTHOR_NAME` or `KYKLOS_GIT_AUTHOR_EMAIL` is empty (section 4.3), with the steps that fill them in.
- **The Bridge matches the Plugin** (`bridge.version-match`): the Launcher reads the version of the Plugin the session installs from the marketplace and starts the Bridge of exactly that version, so every Bridge tool the Plugin calls exists. A running Bridge of another version (for example an older one left running) is a **warning**: the next launch replaces it, or restart the Bridge from the configuration page now. When no Bridge of the Plugin's version is published, the check says so in its own **warning** (the newest Bridge runs instead, and the Plugin may call a tool it lacks).
- **A leftover branch in the workspace** (`workspace.leftover-branch`): a **warning** when the workspace sits on a branch that has no commits of its own compared with the default branch (for example a story branch already merged). The row offers a button, **Switch to the default branch**. It switches only when the working tree has no change at all (no changed, staged or new file), the branch has no commits of its own, no ignored file sits at a path the default branch tracks (such a file, often a local setting or secret, would be overwritten), and no launch or container of the configuration is running. It keeps the old branch and never touches uncommitted or ignored files. Otherwise it says why it did nothing. A branch with commits of its own is work in progress and passes.

Other findings you may meet later:

| Check | What it tells you |
|---|---|
| `configuration.owner-accounts` | whether `KYKLOS_OWNER_ACCOUNTS` is set; while it is empty, the Bridge refuses every acceptance only the owner may give |
| `configuration.tree-bindings` | which folder is bound to which GitLab project, and the served projects bound to no folder, whose coverage the Bridge then refuses to read |
| `configuration.session-posture` | whether the push settings, the push credentials and the way branches close fit together |
| `stories.severity`, `stories.adoption` | the open issues without a severity, and the stories not adopted yet (on the Bridge's side) |
| `stories.asks` | every question to the owner that waits for a tick or a reply (on the Bridge's side) |
| `tokens.served-scopes` | what the GitLab tokens the Bridge serves to the session may do; a warning when the agent can still read one that can call the API |

**The Bridge's Health page.** Once a project's [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge) runs, its page has a **Health** entry in the menu (shown on the Bridge's host only). It runs the checks the Bridge can answer from its side (the projects it serves, the test runner, CI access and the content ledger), with the same verdicts and the same numbered steps. The checks only the Launcher can run are listed apart under **Not visible from here**; they are never counted as passing, so press **Check** in the Launcher for them.

**Tokens kept in the Bridge's secrets store.** The Bridge reads a token from its secrets store, which the Launcher feeds, not from its own environment. When that store cannot be read (no rule covers the name, a provider failed or timed out), the check answers **cannot tell** and its steps repair the routing; it never reports a false "no token stored". It says **no** only when the store answers and nothing holds the name.

The agent can run the same checks with the `health` skill (`/kyklos:health`), and [Troubleshooting](TROUBLESHOOTING.md) lists the usual findings by what you see.

## When something does not work

- **The [Launcher](COMPONENTS.md#kyklos-launcher) refuses to launch:** press **Check** ([Checking a configuration](#checking-a-configuration)); it names every missing setting, secret, folder or tool in one answer, and the configuration's secrets view shows which secrets are missing. A launch that stops later marks the step that failed and shows the reason on it.
- **An organisation setting is reported missing:** check that `appsettings.Production.json` sits next to the Launcher program, that its keys are under `Launcher:Bridge`, `Launcher:Projects` and `Launcher:Marketplace` exactly as in section 1.3, and that its paths are absolute. A file written for an earlier Launcher, with the marketplace keys under `Launcher:Projects`, is moved to `Launcher:Marketplace` when the Launcher starts (a backup of the file is kept beside it).
- **The launch stops because of a [Bridge](COMPONENTS.md#kyklos-bridge) settings file:** the file is retired, and it still holds entries the configuration lacks. Press **Import from the Bridge settings file** on the configuration page, then delete the file (section 6.1). When the message says the file, or the place the Launcher looks for it, lies inside the workspace or an extra folder, move the settings folder outside both.
- **The project name is refused because of its Bridge port:** another project's name leads to the same port. Rename one of the two projects.
- **The launch stops because a drive is unavailable (Windows):** the drive stayed locked, is not present, or could not be mounted. Unlock or connect it and press **Launch** again (see [Encrypted and extra drives](#encrypted-and-extra-drives-windows-only)).
- **The workspace folder is refused:** create the folder (or clone the companion into it) before launching.
- **The [`Kyklos Plugin`](COMPONENTS.md#kyklos-plugin) is not installed in the session:** the container could not clone the marketplace. For the public marketplace, no token is needed: leave `Launcher:Marketplace:TokenName` empty. For a private one, check that `Launcher:Marketplace:TokenName` names the token, that the token is stored under that name and that it can read the marketplace repository, and launch again.
- **A push token is refused:** it can also call the GitLab API (scope `api`), or it has expired. Create a new one with `write_repository` only, and store it under the same name.
- **A push is refused in the session:** read the refusal; it says why (the kind of push, the topology and the two push settings as read) and which setting, if any, would allow it (section 8.3). Most often `KYKLOS_CI_MONITOR` is not `1` (section 8.3), or the branch is a trunk.
- **The launch is refused after `KYKLOS_API_TOKEN_IN_CONTAINER` was emptied:** without that line the GitLab API tokens stay on this computer, and the launch refuses that while it is not safe: the agent still read a GitLab token inside the container in the waiting time (`KYKLOS_SECRETS_FALLBACK_DAYS`, 14 days by default, judged by the time of each read: the window is the last that many times 24 hours), its reads have not been watched for that whole time yet, or the record of its reads cannot be read; or, whatever the record says, the configuration cannot keep the tokens on this computer (`KYKLOS_SECRETS_MODE` is not `bridge`, the story tools are not switched on with `KYKLOS_SSDLC_MODE`, a served secret is neither a known GitLab token nor listed in `KYKLOS_SECRETS_NOT_GITLAB`, or the push credential is one of the tokens). Follow the numbered steps of the refusal: put the line back (`allow|` followed by the reason), launch again, and fix what it names. **Check** asks the launch itself whether the configuration would run without the line: it suggests emptying the field only when that launch would run, and otherwise names what still stops it (for the record: the last read and the first day, in UTC, the line can go). Without any API-capable GitLab token served, the record does not matter. The path of the record of the reads is on the refusal's last line, after `Details:`. The second way forward, also named in the refusal, is to move the tokens out now: set `KYKLOS_API_TOKEN_SWITCH=now|<reason>` (a reason of at least 20 characters) and launch again. The launch then runs with the tokens on this computer, warns with the reads it went past, and records the switch, so a later launch without the setting runs too; the agent's direct GitLab calls then fail and must use the bridge's verbs. A switch line acts once: left set, it never applies again, so a read after the switch, or a later transition after the line `allow|` was put back, waits for its quiet window as usual; to switch again, write a new reason. With a container of the project still running, a standard launch with the switch is refused, naming the container: stop it, or use **Fresh rebuild**; until a launch confirms that container gone, later standard launches beside a running container are refused the same way. A launch that cannot see the container, or for which Docker has not answered yet, is refused too. A switch recorded by an earlier launcher counts as not confirmed either: beside a running container one standard launch is refused until the container is stopped or rebuilt, and when the launcher cannot see the project's container at all (the dev-container definition names no container of its own), the only way on is to put `KYKLOS_API_TOKEN_IN_CONTAINER` back and let the waiting time pass.
- **The agent runs `dotnet` in the container instead of the Bridge:** the configuration does not set `BUILD_EXECUTION=bridge`, or the workspace's `.claude/standards.env` sets another channel (part 7).
- **A Bridge started earlier cannot be replaced:** a Bridge that was started with an older credential refuses the Launcher's request to stop. When you launch that same project yourself, the Launcher ends that one Bridge process, and only if it is the very process it recorded starting (same process id and same start time) and that process is the one that answered. A test run in progress on that Bridge is lost when it is ended. Any other process, a reused process id, or a Bridge that refuses for another reason is left alone: end it yourself (in Task Manager, the `Kyklos Bridge` program that listens on the project's port) and press **Launch** again.
- **The agent cannot commit ("Please tell me who you are", or "Author identity unknown"):** set `KYKLOS_GIT_AUTHOR_NAME` and `KYKLOS_GIT_AUTHOR_EMAIL` (section 4.3) and launch again.
- **The session says a Bridge tool is missing and asks for a relaunch:** the Bridge that runs is not the version of the Plugin. Press **Check**: the `bridge.version-match` row names both versions; restart the Bridge, or close the session and launch again. If it says no Bridge of the Plugin's version is published, ask whoever publishes Kyklos for it.
- **The workspace stays on an old branch:** close the agent's session, press **Check** and use **Switch to the default branch** on the `workspace.leftover-branch` row, with a clean working tree.
- **The container does not start:** check that Docker's engine is running, and that `devcontainer --version` works in a new terminal.
- **The agent cannot reach GitLab:** check the story and CI tokens' expiry dates and scopes, then store the new values under the same names in the credential store; the next request picks them up.

## Appendix: every project setting

Every setting a project configuration can hold, as the Launcher's configuration page shows them, grouped by area. The text follows the one the page shows next to each field, with more detail where that helps; the default applies when the setting is left empty. A test of the Kyklos sources keeps this list equal to the Launcher's own list, so a setting added to or removed from the Launcher fails the build until this page follows.

### Project identity and the Kyklos switch

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `KYKLOS_GITLAB_URL` | Base URL of the GitLab instance the Kyklos and story tooling talk to (for example https://gitlab.example.com). With the story token's name (STORY_GITLAB_TOKEN_ENV) it derives the GitLab settings left empty: STORY_GITLAB_API, KYKLOS_CI_API (HTTPS only), and, over HTTPS with a story token the bridge can read and unless KYKLOS_BRIDGE_COORDINATION is off, KYKLOS_ISSUES_API and KYKLOS_ISSUES_TOKEN_ENV (agent messaging). A value you set yourself always wins. |  |
| `PROJECT_NAME_OVERRIDE` | Stable project identity (bridge port, per-project state folder, container name, volumes), decoupled from the clone folder name. |  |
| `KYKLOS` | Bake the managed corporate CLAUDE.md and enable the kyklos plugin at container start. | `1` |

### Where the Kyklos Plugin comes from

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `KYKLOS_MARKETPLACE_URL` | The marketplace repository the Kyklos plugin is installed from. Set in a project's configuration, it is that project's marketplace; otherwise Launcher:Marketplace:RepositoryUrl, then this launcher host environment variable, give every project's, and when none is set the public Kyklos marketplace (https://github.com/DogmaSolutions/Kyklos.git) is used. The public marketplace needs no token; a private one needs KYKLOS_MARKETPLACE_TOKEN_NAME. |  |
| `KYKLOS_MARKETPLACE_TOKEN_NAME` | Optional: the credential-store name of the token that reads a private marketplace (for example a marketplace of your own on a GitLab server). A public marketplace needs none and is cloned without credentials. The launcher reads the token from the credential store and gives it to the container's plugin install only; it is not a GitLab API token and needs no entry in KYKLOS_SECRETS. A project that sets KYKLOS_MARKETPLACE_URL takes its token name from its own configuration only; otherwise Launcher:Marketplace:TokenName, then this launcher host environment variable. The name only, never the token. |  |

### The Corporate policy and the policy mode

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `KYKLOS_CORPORATE_POLICY_URL` | Optional: the Git repository (an http or https address) the launcher reads the Corporate policy (Level 1) from, on the host, at every launch, and composes onto the Kyklos policy (Level 0) into the container's managed policy. Set in a project's configuration, it is that project's; otherwise Launcher:Projects:CorporatePolicyRepositoryUrl, then this launcher host environment variable. Empty everywhere: no Corporate policy is read. When the repository cannot be read, the launch uses the last good copy and says so; with no copy yet, it refuses. |  |
| `KYKLOS_CORPORATE_POLICY_BRANCH` | Optional: the branch of the Corporate policy repository; empty means the repository's default branch. |  |
| `KYKLOS_CORPORATE_POLICY_PATH` | Optional: the Corporate policy file's path inside the repository (relative, forward slashes); empty means CLAUDE.md. The file is plain UTF-8 text of at most 256 KB; nothing in it is expanded or run. |  |
| `KYKLOS_CORPORATE_POLICY_TOKEN_NAME` | Optional: the credential-store name of the token that reads a private Corporate policy repository. When it is empty, the launcher uses the project's Git token (KYKLOS_PUSH_TOKEN_ENV). The launcher reads the repository on the host; the token is never given to the container for it and is never written to a log or a message. The name only, never the token. |  |
| `KYKLOS_ENV` | Optional, semicolon-separated: extra environment-variable NAMES to pass into the agent's session, for variables the Kyklos does not declare. Every declared setting reaches the session by itself (see [What reaches the agent's session](#what-reaches-the-agents-session)); a credential's value never travels this way. |  |
| `KYKLOS_SSDLC_MODE` | Selects the mode of the story stack the project's bridge runs. Left unset it is on for a GitLab story project that names its story token (a story project is named, the story backend is not filesystem and STORY_GITLAB_TOKEN_ENV is set) and off otherwise. Setting off is the only way to opt out: shadow runs the stack without writing and needs the same inputs as on (the GitLab address, the story project, the story token's name, bridge or both secrets mode and the token among the served secrets). |  |
| `KYKLOS_DOCTOR` | Switches the launcher's doctor: the checks the Check button and every launch run on this project's configuration (the host, the policy, the tokens, the repositories, the push and the capabilities). On by default; off is the one opt-out, and the launch then shows that nothing was checked. | `on` |

### Pushing and the agent's identity

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `KYKLOS_ALLOW_PUSH` | Container-level push authorization; a project session leaves it unset. |  |
| `KYKLOS_PUSH_REPO_URL` | The repository URL the runtime git credential helper is wired for, per push identity. |  |
| `KYKLOS_PUSH_TOKEN_ENV` | NAME of the environment variable holding the push access token (value fetched in place at runtime). |  |
| `KYKLOS_COMPANION_PUSH_REPO_URL` | Push URL of the private companion workspace, for the companion / nested-source shape. |  |
| `KYKLOS_AGENT_ALIASES` | Additional identities this agent answers to, for coordination routing. |  |
| `KYKLOS_AGENT_NAME` | Explicit agent username override used to tell whether an issue's last reply is the agent's. |  |
| `KYKLOS_GIT_AUTHOR_NAME` | The name the agent's commits carry as their author, written as git's `user.name` in the container at each launch. Without it git refuses to commit; Kyklos never makes one up, and for a public repository it is published with every commit. Example: `Acme Build Agent`. |  |
| `KYKLOS_GIT_AUTHOR_EMAIL` | The e-mail address the agent's commits carry as their author, written as git's `user.email` in the container at each launch. Without it git refuses to commit; Kyklos never makes one up, and for a public repository it is published with every commit. Example: `build-agent@example.com`. |  |

### Topology and repository model

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `KYKLOS_REPO_SHAPE` | Repository shape driving which GitFlow / push / cleanup discipline the repository gets. | `internal` |
| `KYKLOS_SOURCE_DIR` | The folder inside the workspace that holds the product source (companion layouts only), written from the workspace folder with forward slashes. It drives three things together: the folder the Bridge builds and tests in, the companion's `.gitignore` line and the default scenario. The Check reports a missing or renamed folder and offers to update the setting; the Bridge never creates folders under a missing build folder. | `Repo` |
| `KYKLOS_SOURCE_WORKFLOW` | The product/source repository's branching discipline: gitflow or trunk-based. | `gitflow` |
| `KYKLOS_REPO_MODEL_REQUIRED` | On by default: refuse a branch-create / commit on a repository that declares no model, instead of defaulting to gitflow. Only 0 turns it off. | `1` |
| `KYKLOS_PROJECT_TOPOLOGY` | The repository layout: `PriSta` (internal), `PriComPubSou` (companion with public source), `PriComPriSou` (companion with private source) or `PriSouPubArt` (private source, public artifact). Asked in the Essentials card; the first launch writes the matching layout settings and repository model into the workspace, and the shape, source workflow and source folder derive from it. |  |
| `KYKLOS_FIRST_RUN_SETUP` | The first-run project setup: before the container starts, the launcher writes the missing project files of a new project (`CLAUDE.md` with the repository model, the layout settings file, the `.gitignore` line of the source folder, `scenarios/default-scenario.md`, `.gitattributes`). A file that exists is never replaced; the only edit is adding the source folder's line to an existing `.gitignore` that lacks it. On by default; `off` is the one opt-out. | `on` |
| `KYKLOS_ARTIFACT_PROJECT` | The public artifact project id the routing control protects, so a story is never created against it. |  |
| `KYKLOS_ARTIFACT_FACADE` | The public artifact facade the pipeline publishes (e.g. a package), derived by the repository-model interview. |  |

### Story gates

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `KYKLOS_STORY_FIRST` | When 1, a commit on a feature branch not linked to a story is blocked — every change is story-driven. | `1` |
| `KYKLOS_STORY_START_GUARD` | What happens on a feature-scale commit with no in-progress story: block, nudge, or off. | `block` |
| `KYKLOS_TOOL_GATE_TEST_DISCIPLINE` | Require a fresh Test-Discipline tool token behind a PROVEN proof verdict for that dimension. | `1` |
| `KYKLOS_TOOL_GATE_NON_DUPLICATION` | Require a fresh deduplication tool token behind a PROVEN Non-Duplication proof verdict. | `1` |
| `KYKLOS_TOOL_GATE_DOCUMENTATION` | Require a fresh update-docs tool token behind a PROVEN Documentation proof verdict. | `1` |
| `KYKLOS_STRUCTURE_GATE` | Block edits and commits while the in-progress story is structurally incomplete. | `1` |
| `KYKLOS_STORY_CLOSE_GUARD` | The final Done gate: refuse to close a story with an UNPROVEN proof row. | `1` |
| `KYKLOS_ASK_USER_GUARD` | Block a needless clarifying question while scope work is still open. | `1` |
| `KYKLOS_TOOL_CATALOG` | Inject the session-start capability catalog (the tool-first surface). | `on` |
| `KYKLOS_FETCH_LATEST` | Auto-sync the marketplace plugin clone at session start. | `on` |
| `KYKLOS_HARDEN_OVERRIDE` | On by default: outward push/merge overrides cannot be self-granted by a local marker — only a user-applied label authorizes them. Only 0 turns it off. | `1` |

### Commits and branch closing

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `KYKLOS_REQUIRE_REFS` | Require a Refs footer citing the pertinent issue on every commit message. | `1` |
| `KYKLOS_TRIAGE_REFS` | Refuse a new commit that cites a triage list in its Refs footer, or that is made on a story branch numbered after one, so each fix goes to a story for its class. On by default; off turns the rule off. | `on` |
| `FEATURE_BRANCH_CLOSE_MODE` | How a green feature branch is closed: local merge, push, merge request, or MR auto-merge. |  |
| `HOTFIX_BRANCH_CLOSE_MODE` | How a green hotfix branch is closed (independent of the feature-branch mode). |  |

### CI, the closed loop and the merge gate

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `KYKLOS_CI_MONITOR` | When 1, a project session may push its own feature/hotfix branch and monitor the triggered pipeline. | `0` |
| `KYKLOS_MUTATION_SUSPENDED` | When 1, mutation testing is suspended for this project only: no mutation run is due and the proof says so. Set the project's CI/CD variable MUTATION_SUSPENDED=true as well. 0, the default, applies the normal rule. It also removes the Mutation Level line from new stories and makes an existing line ask for nothing. | `0` |
| `KYKLOS_MERGE_GREEN` | Enforce the merge/close-on-green gate (decoupled from CI monitoring). | `1` |
| `KYKLOS_MERGED_TREE_RULE` | The tree rule of the merged-result check, on by default: a branch behind its target is admitted for arming and merging when merging the target's current head into it changes no file (the merged tree is byte for byte the tested tree). 0 switches it off for this project; the file rule then judges alone. | `1` |
| `KYKLOS_CI_SELF_DRIVE` | Whether this container's push yields a representative multi-job pipeline (so a green pipeline is compelled before close). | `true` |
| `KYKLOS_CI_API` | GitLab API base URL the close-on-green gate polls. Left empty, it is derived from KYKLOS_GITLAB_URL (the address with /api/v4 added) when that address is HTTPS. |  |
| `KYKLOS_CI_PROJECT_ID` | Project id whose pipeline the closed-loop CI gate monitors. |  |
| `KYKLOS_CI_TOKEN_ENV` | NAME of the environment variable holding the CI read token (value dereferenced in place). | `GITLAB_CI_READ_TOKEN` |

### Messages between agents

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `KYKLOS_ISSUES_API` | GitLab API base URL the inbound-issues coordination guard polls and agent messaging uses. Left empty, it is derived from KYKLOS_GITLAB_URL when that address is HTTPS and the story token is named and readable by the bridge, so agent messaging is on; KYKLOS_BRIDGE_COORDINATION=off turns it off. |  |
| `KYKLOS_ISSUES_PROJECT` | Project id scoping the inbound-issues search. |  |
| `KYKLOS_ISSUES_GROUP` | Group path/id scoping the inbound-issues search. |  |
| `KYKLOS_ISSUES_SCOPES` | The scope set a cross-project agent widens coordination to (e.g. instance plus group ids). |  |
| `KYKLOS_ISSUES_LABEL` | Retired routing label: the inbound-issues guard no longer filters on it. A value only makes the Kyklos count the inbound coordination as configured. |  |
| `KYKLOS_ISSUES_TOKEN_ENV` | NAME of the environment variable holding the issues read token (value dereferenced in place). Left empty, it is the story token's name (STORY_GITLAB_TOKEN_ENV) when the issues API is derived or names the same GitLab as KYKLOS_GITLAB_URL; an issues API on another GitLab needs its own token name. |  |
| `KYKLOS_ISSUES_SELF` | The agent's own GitLab username, used to tell whether an issue's last reply is the agent's. |  |

### Keeping the session working, and disclosure lists

**The continue guard's scope.** The continue guard (the stop rule that keeps the agent working while its open work remains, see [Forced productivity](HOOKS_AND_SKILLS.md#forced-productivity)) reads the open issues of a scope. When none of `CONTINUE_GUARD_PROJECTS`, `CONTINUE_GUARD_PROJECT`, `KYKLOS_ISSUES_PROJECT`, `CONTINUE_GUARD_GROUPS` or `CONTINUE_GUARD_SCOPE_ALL` is set, the scope is the agent's **story project** (`STORY_GITLAB_PROJECT`, or the one story project its Bridge serves), so a team agent configured with only its story project needs nothing more. To keep an agent to one area of that project, set `CONTINUE_GUARD_LABEL` to the area's label (for example `area::billing`): only the open issues carrying it count. A configuration with neither a scope nor a story project is an error: the agent is stopped once per session with a message that names the setting to add, and the Launcher's **Check** reports it as a warning on `configuration.continue-guard-scope`, since the scope is then derived at run time from the story project the Bridge serves (a scope that comes only from the story project shows there as a note). Values are read trimmed: a blank value counts as unset.

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `CONTINUE_GUARD_DIRECTIVE` | Persist the keep-rolling directive so the continue-guard forbids an unmotivated stop. |  |
| `CONTINUE_GUARD_PROJECT` | The single project id the continue-guard scopes to by default. With no scope setting at all, the story project is the scope. |  |
| `CONTINUE_GUARD_PROJECTS` | Comma-list of project ids whose open stories keep the session rolling. |  |
| `CONTINUE_GUARD_GROUPS` | Comma-list of group ids whose every project's issues are in scope for the continue-guard. |  |
| `CONTINUE_GUARD_LABEL` | Only issues carrying this label count towards the continue-guard scope. |  |
| `CONTINUE_GUARD_SCOPE_ALL` | The label whose open issues are counted across every project the token can see, rather than only within the configured projects and groups - the widest continue-guard scope. Leave empty to count nothing instance-wide. |  |
| `KYKLOS_INTERNAL_REPOS` | Repositories, by their path inside the container, that the write guard treats as internal: they may carry the infrastructure details they need, while every other repository is held to the external-audience bar. Separate several with ':'. The list never exempts a repository shaped like a source clone (a clone in a companion's sources folder) from the check for private tracker identifiers: that check cannot be switched off. |  |
| `KYKLOS_OWN_NAMES` | The project's own product and customer names. The write guard lets these names into every repository the session writes although they are on the organisation's sealed list. In the project's own nested source (each source clone of the project's companion: the folder KYKLOS_SOURCE_DIR names, a clone inside it, or a clone beside it in the same sources folder, each judged by its own folder, and only inside the session's own companion; a clone is recognised by its place, not its origin, so an unrelated repository cloned into the own sources folder is not detected, which the guard accepts because it protects against mistakes, not deliberate acts) they count in any form; in any other repository never as part of a dotted name (which may be a host name), and a dotted own name counts there not at all. Every other organisation name and every internal reference, host and address stays refused everywhere. The project's own name (PROJECT_NAME_OVERRIDE, else the configuration's name) and its parts of three or more characters always count too, so leaving it empty still exempts them. The launcher forwards the names to the container together with KYKLOS_SOURCE_DIR. |  |
| `KYKLOS_CONVERSATION_LANGUAGES` | The languages in which the Kyklos guards and the bridge recognise the agent's questions, its claims that something waits on the owner, and the owner-blocker line: language codes separated by ';' (en English, it Italian, es Spanish). Every known language is on by default. English is always recognised, even when the list leaves it out, because the policy and the agent's own instructions are English. Remove a code to stop recognising that language. The messages the guards print stay in English. How to add a language: [Hooks and skills](HOOKS_AND_SKILLS.md), "Adding a language". | `en;it;es` |
| `CONTINUE_GUARD_STUCK_TURNS` | Refusals of a stop in a row before the continue-guard lets the next one through, naming the item it still finds workable. | `3` |
| `CONTINUE_GUARD_CLAIM_REPEATS` | Identical stops, with no tool call in between, at which a refused owner-waiting claim passes unverified, so the claim check never wedges the agent. At least 2, so the first refusal always reaches the agent; separate from `CONTINUE_GUARD_STUCK_TURNS`. | `3` |
| `CONTINUE_GUARD_PARKED_STRICT` | 1 = a parked story is excused from the keep-rolling set only when someone other than the agent applied the park label. |  |

### Session tuning

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `KYKLOS_STATE_DIR` | Per-session hook state directory, kept off the repository tree so it never triggers file watchers. | `/tmp/kyklos-state` |
| `KYKLOS_CLAUDEMD_STALE_MINUTES` | Minutes before a full read of the rules (the project's own CLAUDE.md, and the managed policy where the machine has one) goes stale and the re-read is required again. | `45` |
| `KYKLOS_SESSION_WINDOW_SECONDS` | How long a CLAUDE.md read stays 'recent' for the session-continuation guard. | `64800` |
| `KYKLOS_SHOWN_TABLE_WINDOW_CHARS` | Look-back window for the proof-table-rendered check. | `24000` |
| `KYKLOS_PROOF_TOOL_GATE` | Toggles the proof tool-gate verification the hooks run (1 on, 0 off). The bridge reads the same name differently: when its value names an existing file, the bridge runs that proof tool instead of the one it carries, which the launcher never sets. |  |

### Build, test and coverage

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `BUILD_EXECUTION` | How this project builds/tests: via the Kyklos Bridge on the host, or locally in the container. |  |
| `COVERAGE_THRESHOLD` | The line-coverage floor the project must meet. |  |
| `CRAP_THRESHOLD` | The maximum C.R.A.P. score any method may score. |  |
| `MUTATION_TESTING` | Whether mutation testing (Stryker) is opted in for this project. |  |

### Where the stories live

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `STORY_BACKEND` | The story source of truth: GitLab issues or the local filesystem. |  |
| `STORY_GITLAB_PROJECT` | Project id whose issues hold this repository's stories. |  |
| `STORY_GITLAB_PROJECTS` | The other projects whose stories this project's bridge also serves, for a session that develops several projects. The story project is always served and stays the bridge's own project; unset, the bridge serves the story project alone. Each project must be readable with the story token. |  |
| `KYKLOS_OWNER_ACCOUNTS` | The owner's GitLab accounts: only their notes and ticks accept a story, a finding or an override on the bridge (it reaches the bridge as Agile:Acceptance:OwnerAccounts). Unset, nothing is the owner's word and every such acceptance is refused. |  |
| `STORY_GITLAB_API` | GitLab API base URL the story tooling uses. Left empty, it is derived from KYKLOS_GITLAB_URL (the address with /api/v4 added). |  |
| `STORY_GITLAB_TOKEN_ENV` | NAME of the environment variable holding the story GitLab token (value dereferenced in place). |  |
| `STORY_CANARY_PROJECT` | The throwaway GitLab project a story --canary run writes to. |  |

### Secrets and the agent session

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `KYKLOS_SECRETS` | Semicolon-separated list of the secret NAMES the launcher serves to the container (names only, never values). |  |
| `KYKLOS_SECRETS_MODE` | How secrets reach the container: forwarded as environment variables (env), served on demand by the project's bridge (bridge), or both during a time-boxed transition (both). | `env` |
| `KYKLOS_SECRETS_FALLBACK_DAYS` | How many days (1 to 30) the 'both' transition keeps forwarding secret values before behaving as 'bridge'; also how many observed days without a read the GitLab API tokens need before they can stay on the host. | `14` |
| `KYKLOS_API_TOKEN_IN_CONTAINER` | WARNING, a security exception: keeps this configuration's GitLab API tokens inside the container, so the agent can call GitLab directly, outside the bridge's verbs and their checks. Without it, every served GitLab token that can call the API (or whose scopes GitLab does not confirm) stays on the host: the bridge uses it and the agent cannot read it. Leave it empty unless you must. The value is allow\|`<reason>`, so a reason is always written down; the launch and the doctor show it. The launcher's editor offers it in the token settings. |  |
| `KYKLOS_API_TOKEN_SWITCH` | The owner's confirmation that this configuration's GitLab API tokens leave the container now, even though the agent read them within the last days. Without it, a launch after `KYKLOS_API_TOKEN_IN_CONTAINER` was emptied waits until no read was seen for a whole window. With it, the launch keeps the tokens on the host at once and shows the reads it went past and the reason; the agent's direct GitLab calls then fail and must use the bridge's verbs. It acts once: a line that made a switch never applies again, even when left set, so a later transition waits for its quiet window again; to switch again, write a new reason. After the switch **Check** calls the line stale and says it can go. It never keeps a token in the container. The reason is shown in the launch warning and written to the launch log, so never put a secret in it. The value is now\|`<reason>`, with a reason of at least 20 characters. The launcher's editor offers it in the token settings. |  |
| `KYKLOS_SECRETS_NOT_GITLAB` | The served secrets (KYKLOS_SECRETS) that are not GitLab tokens, separated by semicolons. They are never sent to GitLab and are forwarded as they are. A served secret that no token setting names, whose value has no GitLab token prefix and whose name does not contain GITLAB must be listed here, otherwise the launch is refused: it could be an API token the launcher cannot recognise. |  |
| `KYKLOS_ALLOW_UNPERSISTED_HMAC` | Explicit opt-out read by the bridge step (native or its script fallback): when the proof-token key cannot be stored in the credential store, the bridge runs with an EPHEMERAL key instead of refusing (proof tokens will not survive a restart); when the bridge auth token cannot be stored, the bridge starts without one. |  |
| `KYKLOS_CLAUDE_CODE_NPM_SPEC` | The npm version spec Claude Code is refreshed to inside the container before the session starts (e.g. @latest, @^2), or 'off' to skip the refresh. | `@latest` |
| `KYKLOS_AGENT_ARGUMENTS` | The arguments the agent is started with inside this project's container, replacing the launcher-wide default for this project. Free text, edited freely (never a fixed list). Examples, each with what it allows and what it risks: (1) empty, the default: Claude Code's own default, which is auto mode on recent versions, where a classifier judges each action; the risk is whatever the classifier lets through. (2) --permission-mode default: prompts for every write and command; the safest choice, at the cost of many prompts. (3) --permission-mode acceptEdits: edits and common file commands in the workspace run without a prompt while shell commands still prompt; the risk is limited to the workspace files. (4) --dangerously-skip-permissions: no checks, neither prompts nor the classifier; any command runs, except deny rules and critical-path rm prompts, and it is refused when the agent runs as root; use it only where you accept that risk. (5) --dangerously-skip-permissions --remote-control: the same, and the session can also be driven from another device, so whoever holds that device controls an agent that never asks. These behaviours belong to the agent and can change with its version: check the agent's own documentation on permission modes for the version you run. |  |
| `DISCLOSURE_PATTERNS_FILE` | The organisation's disclosure pattern file: names, domains, paths and hosts that must never reach a public-bound file. The launcher reads it at every launch and hands the container's write guard a form that holds no name in clear text. |  |

To give the agent a credential it lacks, store it under a name of your choice, then list that name in `KYKLOS_SECRETS` and, for a secret that is not a GitLab token, in `KYKLOS_SECRETS_NOT_GITLAB`; section 9.4 gives the steps.

### The Kyklos Bridge

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `KYKLOS_BRIDGE_AUTH_TOKEN` | The bridge's local auth token; every mutating verb requires it. A secret value — never displayed or returned. |  |
| `KYKLOS_BRIDGE_REQUIRE_AUTH` | On by default: fail closed on a missing bridge auth configuration instead of merely warning. Only 0 turns it off. | `1` |
| `KYKLOS_BRIDGE_BIND` | The interface the bridge HTTP listener binds; narrow it to a specific interface when needed. | `0.0.0.0` |
| `KYKLOS_BRIDGE_RUN_TIMEOUT_SECONDS` | Wall-clock timeout for a single bridge run before the child is killed. | `1800` |
| `KYKLOS_BRIDGE_IDLE_TIMEOUT_SECONDS` | Idle (no-output) timeout for a bridge run, in seconds; 0 disables it. 1800 when unset, for a bridge the launcher starts and for one started by hand. | `1800` |
| `KYKLOS_BRIDGE_CI_OFF_REASON` | Turns the bridge's CI verbs off for this project; the value is the reason, shown in the bridge status. The CI verbs act with the story token, so they stay off until the story token is named (STORY_GITLAB_TOKEN_ENV); once it is named, leave this empty to keep them on. |  |
| `KYKLOS_BRIDGE_ENVIRONMENT` | Plain values the bridge process and the tests it runs on the host receive as environment variables (for example a test database's address), one NAME=value per line. Secrets never go here: name them in KYKLOS_BRIDGE_ENV_SECRETS. |  |
| `KYKLOS_BRIDGE_ENV_SECRETS` | The names of the secrets a project provides to its own tests on the bridge host, separated by ;. The launcher reads their values from the credential store onto the bridge process; a test run started by the bridge keeps exactly these. |  |
| `KYKLOS_BRIDGE_TREE_BINDINGS` | The folder bindings the launcher cannot work out by itself, one `<folder>=<numeric project id>` per line: each binds a host folder to the GitLab project whose coverage the bridge reads for it (they reach the bridge as Coverage:TreeBindings). The launcher already binds the workspace, a companion's nested source and the extra mounts of the projects the bridge serves; a line here wins over that for its folder. |  |
| `KYKLOS_BRIDGE_ROLE` | The bridge's role, `Project` or `Infrastructure` (it reaches the bridge as Bridge:Role). Only a person can change this, on the configuration page; the API refuses it. | `Project` |
| `KYKLOS_BRIDGE_PROOF_EMIT_TIMEOUT_SECONDS` | No longer used: it bounded the removed Test Discipline token step of a coverage run (Test Discipline is now the content ledger's verdict). Still read at start, so a value that is not a whole number from 1 to 3600 still stops the bridge. | `600` |
| `KYKLOS_BRIDGE_STORY_SIZE_LIMIT` | Whether the bridge refuses to record another review round on a story that has grown past what an agent can read in full (`KYKLOS_BRIDGE_STORY_SIZE_MAX_NOTES` notes, or `KYKLOS_BRIDGE_STORY_SIZE_MAX_ROUNDS` recorded review rounds in its current slice). 'on', the default, refuses the review post, naming the counts and the way out: move the open items unchanged to a successor story and record the review there. 'off' turns the limit off. | `on` |
| `KYKLOS_BRIDGE_STORY_SIZE_MAX_NOTES` | The note limit of the story-size limit: a story that already holds this many notes (system notes not counted) records no further review round. A whole number from 1 to 10000. | `40` |
| `KYKLOS_BRIDGE_STORY_SIZE_MAX_ROUNDS` | The round limit of the story-size limit: a story whose current slice (the review rounds since the newest merge of the story's branch, or since it started) already holds this many recorded review rounds records no further one. A whole number from 1 to 100. | `5` |
| `KYKLOS_BRIDGE_STORY_SPLIT_HINT` | Whether the bridge advises splitting a story that has grown large, before the story-size limit stops its review rounds. `on`, the default, adds one `Split hint:` line to `next_work` and `advreview_brief` for a story past `KYKLOS_BRIDGE_STORY_SPLIT_HINT_NOTES` notes or `KYKLOS_BRIDGE_STORY_SPLIT_HINT_SLICES` merged slices: move its unfinished items to a successor story with `story_residuals_split` and close it on what it delivered. The line is advice and refuses nothing. `off` turns it off. | `on` |
| `KYKLOS_BRIDGE_STORY_SPLIT_HINT_NOTES` | The note threshold of the split hint: a story holding this many notes (system notes not counted) gets the hint. A whole number from 1 to 10000. | `25` |
| `KYKLOS_BRIDGE_STORY_SPLIT_HINT_SLICES` | The merged-slice threshold of the split hint: a story with this many merged merge requests of its own branches gets the hint. A whole number from 1 to 100. | `3` |
| `KYKLOS_BRIDGE_SHELL_COVERAGE_ROOTS` | The folders the project's shell coverage measures (the folders its coverage job runs bashcov from). A changed shell script inside them counts toward Test Discipline; one outside them is named but not counted. Empty, the default, means the whole repository. |  |
| `KYKLOS_BRIDGE_ADVERSARIAL_AGENT_HARDENING` | Whether the bridge also guards against an agent that acts deliberately against the process: 'off', the default, changes nothing; 'on' makes the comment verbs refuse a note under a marker the bridge reserves for a story section, and makes a story's close refuse a proof row that cites a spec item the last proof draft found no evidence for. The launcher writes it into the bridge's story settings (Agile:Proof:AdversarialAgentHardening). Off by default: it guards against deliberate misuse, not against mistakes. | `off` |
| `KYKLOS_BRIDGE_CI_COVERAGE_REPORTS` | CI coverage reports the Bridge folds into its content ledger: for the same commit, each named job's report is read from the commit's newest green pipeline, else its newest (only when the job succeeded), so a line only another platform runs counts as run. Empty, the default, merges nothing. |  |
| `KYKLOS_BRIDGE_COVERAGE_STORE_REPOSITORY` | No longer used: it named the git repository of the removed report store, which held the test result and coverage reports of shard runs (every passing shard now adds its own facts to the content ledger). Still read at start, so an invalid value still stops the bridge. |  |
| `KYKLOS_BRIDGE_COVERAGE_STORE_BRANCH` | No longer used: it named the branch of the removed report store. Still read at start, so an invalid value still stops the bridge. | `coverage-reports` |
| `KYKLOS_BRIDGE_COVERAGE_STORE_FOLDER` | No longer used: it named the folder of the removed report store. Still read at start, so an invalid value still stops the bridge. | `reports` |
| `KYKLOS_BRIDGE_COVERAGE_STORE_PUSH_ATTEMPTS` | No longer used: it bounded the pushes of the removed report store. Still read at start, so an invalid value still stops the bridge. | `5` |
| `KYKLOS_BRIDGE_COVERAGE_STORE_TOKEN_ENV` | No longer used: it named the variable holding the token of the removed report store. Still read at start, so an invalid value still stops the bridge. |  |
| `KYKLOS_BRIDGE_RUNSETTINGS` | A .runsettings file the bridge applies to test runs; when unset run_tests auto-detects one. |  |
| `KYKLOS_CONTRACT_GRAPH_FILE` | Optional path of the project's contract requirement graph (a YAML file): a full host path, or a path inside the project's clone without `..`, such as `Contract.yml`, read from the clone's root (the companion clone in a companion setup, else the source clone); when set, the bridge serves the contract_* verbs over it (`contract_edit` changes it, keeping the previous version beside it as `<file>.bak`) and the Doctor validates it. Beta; see [Contracts](CONTRACTS.md). |  |
| `KYKLOS_CONTRACT_PROOF_SUSPENDED` | When 1, new stories of this project get no Contract row in their Proof Discipline and Proof Table. 0, the default, gives every new story the row while `KYKLOS_CONTRACT_GRAPH_FILE` names a contract graph file; without a declared file no story gets it. A story that already has the row keeps it: only an owner can untick it there. See [the Contract dimension](PROOF_DIMENSION_CONTRACT.md). | `0` |
| `KYKLOS_BRIDGE_SEQUENTIAL` | Run one test host at a time in run_tests and get_coverage, for suites that share a device or start many processes. | `0` |
| `KYKLOS_BRIDGE_CAP_ADVISORY` | Add one advisory line to run_tests, build and get_coverage answers when the project sets no build-node cap of its own (RunConfiguration.MaxCpuCount in its .runsettings, -maxcpucount in a Directory.Build.rsp). Never changes a run; 0, false or off mutes it, and the default cap stays. | `1` |
| `KYKLOS_BRIDGE_LOW_DISK_WARNING` | Warn when a drive the bridge builds on has less free space than KYKLOS_BRIDGE_LOW_DISK_MB: one information line in every verb answer, a state in the status endpoint and the launcher's bridge panel, and a doctor warning. Never blocks or refuses anything; off turns the warning off. | `on` |
| `KYKLOS_BRIDGE_LOW_DISK_MB` | The free space, in MB, under which the bridge warns that a drive it builds on is low (the drive of the solution root and of each tree root). A whole number from 1 up; the default 2048 is 2 GB. | `2048` |
| `KYKLOS_BRIDGE_LOW_DISK_INTERVAL_SECONDS` | How often, in seconds, the bridge measures the free space of the drives it builds on, in the background (at least 10, at most 4294967, about 49.7 days; a value outside that range keeps the default). A verb reads the last measure and never waits on the disk. | `300` |
| `KYKLOS_BRIDGE_RUN_PRIORITY` | Process priority of the bridge's build and test runs and everything they start (Windows job priority; a lowered priority elsewhere). below-normal keeps the host usable while a run is going; normal turns it off. | `below-normal` |
| `KYKLOS_BRIDGE_GUI_AUTOLAUNCH` | Auto-open the bridge GUI in a browser when the listener binds; turn off on a headless host. | `1` |
| `KYKLOS_BRIDGE_DOCTOR` | Switches the bridge's doctor: the checks of its Health page and of its doctor verb (the projects it serves, its tokens and their scopes, the agent's identity, the test runner, CI access and its tool families). On by default; off is the one opt-out, and a check then reports that nothing was checked. | `on` |
| `KYKLOS_BRIDGE_MUTATION_LEVEL` | The mutation-testing level the bridge requests. |  |
| `KYKLOS_PROOF_MUTATION_LEVEL` | The Mutation Level a new story's Proof Discipline starts with, when mutation testing is on for this project. Write one of none, basic, standard, advanced, complete (any case). Examples: "none" (the default, also when empty): a story needs no mutation report unless the owner sets a level on that story. "basic": every new story needs one quick mutation run before it closes; a good start for a library with security checks. "standard": every new story needs a more thorough run; for code where a missed check costs a lot. The owner can still change the level on each story. |  |
| `KYKLOS_PROOF_DOCUMENTATION_KINDS` | The kinds of documentation a story's Proof Discipline can ask for, one tickable line each under Documentation. Empty, the default, uses the built-in seven kinds: Developer onboarding and User web documentation ticked; User manual, Configuration reference, Changelog and release notes, API reference and Operations runbook unticked. For each ticked kind, a proven Documentation row must cite a changed file of that kind, or state "Kind &lt;name&gt;: not affected, &lt;reason&gt;". The owner can tick or untick each kind on each story. Written as a list, not JSON: items separated by `;`, each `Name\|on\|pattern,pattern` (see [Documentation kinds](#documentation-kinds)). |  |
| `KYKLOS_PROOF_DOCUMENTATION_KINDS_CHECK` | The per-kind documentation check, on by default: a proven Documentation row must show every documentation kind the story ticks. false switches it off for this project; the kind lines are still shown and the row is judged as without them. | `true` |
| `KYKLOS_PROOF_WORKFLOW_CLOSING` | When a new story may close: `OnMergeCompletedInTrunk` once its work is merged on the trunk; `OnProofComputedLocally` as soon as its proof is complete and its merge request is open, armed to merge when its pipeline succeeds, and has a head pipeline on its head commit that is running, pending or passed (see [Closing before the merge](#closing-before-the-merge)). The owner can change it on each story. | `OnMergeCompletedInTrunk` |
| `KYKLOS_PROOF_WORKFLOW_REOPENING` | What the Bridge does when the pipeline of a story closed before its merge fails or is canceled, or its merge request is closed without merging: `OnRedCI` reopens the story with a note naming what to fix; `Never` only posts the note. The owner can change it on each story. | `OnRedCI` |
| `KYKLOS_BRIDGE_RESOURCES` | Named host resources (e.g. a shared SQL database) each run, and each application started with `host_app_start` while it runs, holds through a host-wide lock. |  |
| `KYKLOS_BRIDGE_COVERAGE_EXCLUDED_FIXTURES` | Test fixtures left out of coverage runs only (they run their code in another process, so no coverage can be captured from them); the normal test run still runs them. |  |
| `KYKLOS_BRIDGE_NO_PARALLEL_LOCK` | A lock-file path that serialises bridge runs across sessions on one host. |  |
| `KYKLOS_BRIDGE_NO_PARALLEL_LOCK_STALENESS_SECONDS` | How long before a held no-parallel lock is treated as stale; 0 disables the cutoff. | `120` |
| `KYKLOS_BRIDGE_TREE_ROOTS` | Extra source-tree roots the bridge resolves solutions under (separated by semicolons). |  |
| `KYKLOS_BRIDGE_SOLUTION_FILE` | Explicitly pins the solution file the bridge builds/tests. |  |
| `KYKLOS_BRIDGE_SOLUTION_SOURCE` | An authoritative label for how the solution root was configured (returned verbatim in diagnostics). |  |
| `KYKLOS_BRIDGE_TRUNK_REPOSITORY_URL` | No longer used: it named the trunk repository the removed trunk-base runs were checked out from. Still read at start, so an invalid value still stops the bridge. |  |
| `KYKLOS_PROOF_KEY_SOURCE` | Where the Bridge takes its proof signing key from: `host` uses the key the Launcher keeps in this machine's credential store; `secrets-manager` reads the shared key from the Bridge's secrets manager, so a token minted on one workstation verifies on another. A Bridge set to `secrets-manager` that cannot read the key, or whose routing lets the agent read it, refuses to start. | `host` |
| `KYKLOS_PROOF_KEY_SECRET_NAME` | The name of the shared proof signing key in the secrets manager; the previous key is kept under the same name followed by `_PREVIOUS`. | `PROOF_SIGNING_KEY` |
| `KYKLOS_BRIDGE_TOOL_WAIT_SECONDS` | How long a bridge MCP tool call waits for an in-flight job before returning. |  |
| `KYKLOS_BRIDGE_BASH` | Alternate override for the bash executable the bridge uses. |  |

### The workspace and the container

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `WORKSPACE_PATH` | The project's workspace: the absolute host folder bound at /workspace in the container. It can be on any drive, and can be a whole drive (then PROJECT_NAME_OVERRIDE is required). |  |
| `EXTRA_MOUNTS` | Extra host folders bound into the container beside the workspace; each appears at /mnt/`<folder name>`. |  |
| `CONTAINER_DNS_SEARCH` | DNS search domains the container's resolver appends to a bare host name (passed as --dns-search). The DNS server itself is not changed. |  |
| `DEVCONTAINER_SOURCE` | Where the project's dev-container definition comes from: rendered by the launcher outside the workspace (the default), or the workspace's own .devcontainer/devcontainer.json. | `rendered` |

### A pre-built container image

| Setting | What it is for, and what it changes | Default |
|---|---|---|
| `WARM_BOOT_PROBE` | When 1, probe the registry for a pre-baked dev-container image before building and pull it on a hit; fail-open to a local build on any miss, timeout, or missing credential. | `1` |
| `WARM_BOOT_REGISTRY_URL` | The registry image repository (host + path, no tag) holding the pre-baked dev-container image to probe and pull. |  |
| `WARM_BOOT_IMAGE_TAG` | The tag of the pre-baked dev-container image to probe and pull. | `latest` |
| `WARM_BOOT_PROBE_TIMEOUT_SECONDS` | Seconds the registry login and the manifest-inspect probe may each take before the probe is abandoned and the launch falls back to a local build (1-3600; other values use the default). | `10` |
| `WARM_BOOT_PULL_CREDENTIAL` | NAME of the read-registry credential in the OS credential store used to pull the pre-baked image (value resolved in place at launch, never stored here). |  |

See also: [the three Kyklos components](COMPONENTS.md), [secrets](SECRETS.md), [how the agent uses Git](GIT.md) and [CI](CI.md).

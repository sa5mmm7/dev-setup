# dev-setup

Automated developer onboarding for macOS and Windows (WSL2). Checks and sets up GCP, Git, Podman, Python, and VS Code.

## Quick start

This repo is the **public tooling layer**. Your team maintains a separate **private config repo** that contains a pre-filled `config/team.env` with your org's GCP project, registry, and other settings. New devs run this public repo first to clone the tooling and check their machine, then run onboarding after team config is in place.

### Step 1 — Clone tooling and run doctor

**macOS (no git yet):**

```bash
curl -fsSL https://raw.githubusercontent.com/sa5mmm7/dev-setup/main/bootstrap.sh | bash
```

If you run bootstrap from inside an existing `dev-setup` clone, it uses that
clone. Otherwise, it clones this repo to `dev-setup` under the directory where
you run the command. Existing clones are fast-forwarded with `git pull --ff-only`
only when the worktree is clean and the branch has no local-only commits. To
choose a different location, set `ONBOARDING_CLONE_DIR`. To skip pulling, set
`SKIP_BOOTSTRAP_PULL=1`.

**Windows** — WSL2 must be set up first. In PowerShell (as Administrator):

```powershell
wsl --install
```

Restart, open Ubuntu from the Start menu, then run inside WSL2:

```bash
curl -fsSL https://raw.githubusercontent.com/sa5mmm7/dev-setup/main/bootstrap.sh | bash
```

If you already have your team's `team.env` locally, pass it to bootstrap:

```bash
curl -fsSL https://raw.githubusercontent.com/sa5mmm7/dev-setup/main/bootstrap.sh | TEAM_ENV_PATH=/path/to/team.env bash
```

If no internal `team.env` exists yet, bootstrap will stop and ask you to create a
local gitignored one from `config/team.env.example`.

**Already have git:**

```bash
git clone https://github.com/sa5mmm7/dev-setup.git ~/dev-setup
cd ~/dev-setup
cp config/team.env.example config/team.env
# Edit config/team.env with your team's real values, then:
./mac-onboarding/onboarding-doctor.sh      # macOS
./windows-onboarding/onboarding-doctor.sh  # WSL2
```

### Step 2 — Install or repair missing tools

After the doctor reports what is missing, run the installer:

```bash
cd dev-setup
./run-onboarding.sh
```

### Step 3 — Apply team config (private repo)

Once tools are installed and you have GitHub access, clone your team's private config repo and re-run onboarding to apply team-specific settings:

```bash
git clone https://github.com/YOUR_ORG/your-private-config-repo.git ~/team-config
cd ~/team-config
./run-onboarding.sh
```

The private repo's `config/team.env` overrides defaults with your org's GCP project, Artifact Registry, Python versions, and Podman resource settings.

`GIT_DEFAULT_BRANCH` controls the global `git init.defaultBranch` value set by
step 2 when a developer has not already configured one. It defaults to `main`
when omitted from `config/team.env`.

## Steps

| # | Name   | What it does                              |
|---|--------|-------------------------------------------|
| 1 | GCP    | gcloud CLI, auth, ADC, Artifact Registry  |
| 2 | Git    | git, gh CLI, SSH key + commit signing     |
| 3 | Podman | Podman machine, GHCR login                |
| 4 | Python | pyenv, Python versions, Ruff              |
| 5 | VS Code| install, extensions                       |

Run all steps or a single one:

```bash
./run-onboarding.sh        # all steps
./run-onboarding.sh 2      # step 2 only
./run-onboarding.sh git    # same, by name
```

VS Code extensions are not pinned. Normal onboarding installs missing
extensions and leaves existing ones alone. To refresh already-installed
extensions to the latest Marketplace versions, run:

```bash
./run-onboarding.sh vscode --force
```

## After onboarding

Check everything is set up correctly:

```bash
./run-doctor.sh
```

Set up VS Code dev container config for a project repo:

```bash
cd /path/to/your-repo
project-dev-setup
```

This deploys `.vscode/` into the repo. Commit the results so every dev gets them on clone.

## Configuration

All team-specific values live in `config/team.env` (gitignored). Copy the example and fill in your values before running onboarding:

```bash
cp config/team.env.example config/team.env
```

## Requirements

- macOS (Apple Silicon or Intel), or Windows with WSL2
- Internet connection
- Steps are idempotent — safe to re-run if something fails

## File structure

```text
bootstrap.sh                  curl this on a new machine
run-onboarding.sh             OS-detecting onboarding entry point
run-doctor.sh                 OS-detecting doctor entry point
project-dev-setup.sh          per-repo VS Code setup
config/
  team.env.example            copy to team.env and fill in your values
  vscode/                     settings, workspace, devcontainer templates
  git/                        pre-commit config, git message template
mac-onboarding/
  run-onboarding.sh
  onboarding-doctor.sh
  scripts/
    lib.sh
    01-gcp/
    02-git/
    03-podman/
    04-python/
    05-vscode/
windows-onboarding/
  run-onboarding.sh
  scripts/
    lib.sh
    01-gcp/
    02-git/
    03-podman/
    04-python/
    05-vscode/
```

# Step 2 — Git + GitHub

## What this does

- Installs git and the GitHub CLI (`gh`)
- Prompts for your name and email for commit attribution
- Sets the default branch for new repos from `GIT_DEFAULT_BRANCH` when unset (defaults to `main`)
- Runs `gh auth login --git-protocol ssh` — opens your browser, generates an SSH key, and uploads it to GitHub automatically
- Configures SSH commit signing and uploads your SSH public key to GitHub as a signing key

## Why `gh` instead of just git

The GitHub CLI adds commands that plain git doesn't have:

- `gh pr create / merge / checkout` — pull request workflows without leaving the terminal
- `gh repo clone` — clones with auth baked in
- `gh run watch` — monitor GitHub Actions runs
- `gh issue` — create and manage issues

## How SSH commit signing works

After this step, git is configured to sign commits using your SSH key (`gpg.format = ssh`) and the public key is added to GitHub as a signing key. GitHub shows a "Verified" badge on signed commits. This uses the same key as your SSH authentication — no separate GPG key needed.

If GitHub CLI needs permission to manage SSH signing keys, the script will ask GitHub to refresh the `admin:ssh_signing_key` scope and may open a browser authorization flow.

## Optional HTTPS credential cache

This onboarding flow uses SSH for GitHub, so normal git operations should not
ask for a GitHub password. If you also use HTTPS remotes and want Git to remember
credentials for four hours, run:

```bash
git config --global credential.helper 'cache --timeout=14400'
```

## Optional personal Git preferences

These are useful personal defaults, but onboarding does not set them
automatically:

```bash
git config --global pull.ff only        # avoid accidental pull merge commits
git config --global rerere.enabled true # reuse repeated conflict resolutions
```

## Useful commands

```bash
gh auth status         # check authentication
gh auth login          # re-authenticate if needed
git config --list      # verify git config
```

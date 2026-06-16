# Step 2 - Git + GitHub

This step mirrors `mac-onboarding/scripts/02-git/README.md`.

Windows/WSL2 differences:

- Installs git with `apt` instead of Homebrew
- Installs GitHub CLI from the official apt repository
- Runs GitHub auth and SSH commit signing inside WSL2
- Uses the Linux SSH key under `~/.ssh`
- Uploads the WSL2 SSH public key to GitHub as a signing key

Optional HTTPS credential cache:

```bash
git config --global credential.helper 'cache --timeout=14400'
```

The onboarding flow uses SSH for GitHub, so normal git operations should not ask
for a GitHub password. This cache is only for HTTPS remotes.

Optional personal Git preferences:

```bash
git config --global pull.ff only        # avoid accidental pull merge commits
git config --global rerere.enabled true # reuse repeated conflict resolutions
```

These are useful personal defaults, but onboarding does not set them
automatically.

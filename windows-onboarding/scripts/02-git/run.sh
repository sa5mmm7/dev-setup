#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib.sh disable=SC1091
source "${SCRIPT_DIR}/../lib.sh"

STATE_FILE="${HOME}/.onboarding-state"

# --- install ---

install_git() {
  if ! check_command git; then
    info "Installing git..."
    sudo apt-get install -y git
  else
    info "git already installed."
  fi
}

install_gh_cli() {
  if ! check_command gh; then
    info "Installing GitHub CLI..."
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
      | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
      | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
    sudo apt-get update -qq && sudo apt-get install -y gh
  else
    info "GitHub CLI already installed."
  fi
}

# --- configure ---

configure_git_identity() {
  local name email
  name="$(git config --global user.name 2>/dev/null || true)"
  email="$(git config --global user.email 2>/dev/null || true)"

  if [[ -z "${name}" ]]; then
    printf "\nEnter your full name for git commits: "
    read -r name
    git config --global user.name "${name}"
    info "Set git user.name: ${name}"
  else
    info "git user.name already set: ${name}"
  fi

  if [[ -z "${email}" ]]; then
    printf "Enter your email for git commits: "
    read -r email
    git config --global user.email "${email}"
    info "Set git user.email: ${email}"
  else
    info "git user.email already set: ${email}"
  fi
}

configure_commit_template() {
  local src="${ONBOARDING_ROOT}/config/git/gitmessage.txt"
  local dest="${HOME}/.gitmessage.txt"
  if [[ ! -f "${src}" ]]; then
    warn "Commit message template not found: ${src}"
    return
  fi
  cp "${src}" "${dest}"
  git config --global commit.template "${dest}"
  info "Set git commit.template: ${dest}"
}

gh_auth_login() {
  if gh auth status >/dev/null 2>&1; then
    info "Already authenticated with GitHub."
    return
  fi
  info "Starting GitHub authentication..."
  info "Your browser will open — approve access, then return here."
  gh auth login --hostname github.com --git-protocol ssh
}

upload_ssh_signing_key() {
  local signing_key="$1" title="$2" output

  if output="$(gh ssh-key add "${signing_key}" --type signing --title "${title}" 2>&1)"; then
    info "SSH signing key uploaded to GitHub."
    return
  fi

  if [[ "${output}" == *"admin:ssh_signing_key"* ]]; then
    info "Refreshing GitHub auth scope for SSH signing keys..."
    if gh auth refresh -h github.com -s admin:ssh_signing_key; then
      if output="$(gh ssh-key add "${signing_key}" --type signing --title "${title}" 2>&1)"; then
        info "SSH signing key uploaded to GitHub."
        return
      fi
    else
      warn "Could not refresh GitHub auth scope for SSH signing keys."
    fi
  fi

  if [[ "${output}" == *"already exists"* || "${output}" == *"key is already in use"* ]]; then
    info "SSH signing key already present on GitHub."
  else
    warn "Could not upload SSH signing key to GitHub. If commits are not verified, run: gh ssh-key add ${signing_key} --type signing --title \"${title}\""
    warn "${output}"
  fi
}

ssh_signing_key_on_github() {
  local signing_key="${1}"
  local local_key github_keys
  local_key="$(awk '{print $1 " " $2}' "${signing_key}")"
  # _SSH_KEY_API_OUTPUT is set globally so callers can inspect the error message.
  _SSH_KEY_API_OUTPUT=""
  if _SSH_KEY_API_OUTPUT="$(gh api user/ssh_signing_keys --paginate --jq '.[].key' 2>&1)"; then
    github_keys="$(printf "%s\n" "${_SSH_KEY_API_OUTPUT}" | awk '{print $1 " " $2}')"
    printf "%s\n" "${github_keys}" | grep -qxF "${local_key}"
    # Returns 0 if found, 1 (from grep) if not found
  else
    return 2  # API error; inspect _SSH_KEY_API_OUTPUT for details
  fi
}

configure_ssh_signing() {
  local signing_key="" title
  for key in "${HOME}/.ssh/id_ed25519" "${HOME}/.ssh/id_ecdsa" "${HOME}/.ssh/id_rsa"; do
    if [[ -f "${key}.pub" ]]; then
      signing_key="${key}.pub"
      break
    fi
  done

  if [[ -z "${signing_key}" ]]; then
    warn "No SSH public key found — skipping commit signing config. Re-run step 2 after key setup."
    COMMIT_SIGNING="false"
    return
  fi

  # Skip if git config is correct and key is still present on GitHub
  if [[ "$(git config --global commit.gpgsign 2>/dev/null || true)" == "true" && \
        "$(git config --global gpg.format 2>/dev/null || true)" == "ssh" && \
        "$(git config --global user.signingkey 2>/dev/null || true)" == "${signing_key}" ]] && \
     ssh_signing_key_on_github "${signing_key}"; then
    info "SSH commit signing already configured and key is present on GitHub — skipping."
    COMMIT_SIGNING="true"
    return
  fi

  git config --global gpg.format ssh
  git config --global user.signingkey "${signing_key}"
  git config --global commit.gpgsign true
  info "SSH commit signing configured with ${signing_key}"

  title="Signing key ($(hostname))"
  upload_ssh_signing_key "${signing_key}" "${title}"

  # Add key to ssh-agent so commits work in the current session
  local key_private="${signing_key%.pub}"
  if ssh-add "${key_private}" 2>/dev/null; then
    info "SSH key added to agent."
  else
    warn "Could not add SSH key to agent — if commits fail, run: ssh-add ${key_private}"
  fi
}

write_state() {
  touch "${STATE_FILE}"
  if grep -q "^COMMIT_SIGNING=" "${STATE_FILE}" 2>/dev/null; then
    sed -i "s|^COMMIT_SIGNING=.*|COMMIT_SIGNING=${COMMIT_SIGNING}|" "${STATE_FILE}"
  else
    echo "COMMIT_SIGNING=${COMMIT_SIGNING}" >> "${STATE_FILE}"
  fi
  info "Saved state to ${STATE_FILE}"
}

# --- checks ---

check_git() {
  printf "\n🔍 Git + GitHub (step 2)\n"
  if check_command git; then
    ok "git installed"
  else
    fail "git not found — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 2"
  fi

  if check_command gh; then
    ok "GitHub CLI installed"
  else
    fail "gh not found — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 2"
  fi

  if check_command gh; then
    if gh auth status >/dev/null 2>&1; then
      ok "GitHub authenticated"
    else
      fail "Not authenticated with GitHub — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 2"
    fi
  fi

  local name email default_branch
  name="$(git config --global user.name 2>/dev/null || true)"
  email="$(git config --global user.email 2>/dev/null || true)"
  if [[ -n "${name}" ]]; then
    ok "git user.name: ${name}"
  else
    fail "git user.name not set — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 2"
  fi
  if [[ -n "${email}" ]]; then
    ok "git user.email: ${email}"
  else
    fail "git user.email not set — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 2"
  fi

  default_branch="$(git config --global init.defaultBranch 2>/dev/null || true)"
  if [[ "${default_branch}" == "${GIT_DEFAULT_BRANCH}" ]]; then
    ok "git init.defaultBranch: ${default_branch}"
  elif [[ -n "${default_branch}" ]]; then
    note "git init.defaultBranch is ${default_branch}; team default is ${GIT_DEFAULT_BRANCH}"
  else
    fail "git init.defaultBranch is not ${GIT_DEFAULT_BRANCH} — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 2"
  fi

  local commit_template
  commit_template="$(git config --global commit.template 2>/dev/null || true)"
  if [[ -n "${commit_template}" && -f "${commit_template}" ]]; then
    ok "git commit.template: ${commit_template}"
  else
    fail "git commit.template not configured — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 2"
  fi

  local signing signing_format signing_key
  signing="$(git config --global commit.gpgsign 2>/dev/null || true)"
  if [[ "${signing}" == "true" ]]; then
    ok "commit signing enabled"
  else
    fail "commit signing not enabled — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 2"
  fi

  signing_format="$(git config --global gpg.format 2>/dev/null || true)"
  if [[ "${signing_format}" == "ssh" ]]; then
    ok "git signing format: ssh"
  else
    fail "git signing format is not ssh — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 2"
  fi

  signing_key="$(git config --global user.signingkey 2>/dev/null || true)"
  if [[ -n "${signing_key}" && -f "${signing_key}" ]]; then
    ok "git signing key exists: ${signing_key}"
  else
    fail "git signing key is missing or does not point to a file — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 2"
  fi

  if [[ -n "${signing_key}" && -f "${signing_key}" ]] && check_command gh && gh auth status >/dev/null 2>&1; then
    local _rc=0
    ssh_signing_key_on_github "${signing_key}" || _rc=$?
    if [[ "${_rc}" -eq 0 ]]; then
      ok "SSH signing key present on GitHub"
    elif [[ "${_rc}" -eq 2 && "${_SSH_KEY_API_OUTPUT}" == *"admin:ssh_signing_key"* ]]; then
      fail "GitHub CLI is missing admin:ssh_signing_key scope — run: gh auth refresh -h github.com -s admin:ssh_signing_key"
    elif [[ "${_rc}" -eq 2 ]]; then
      fail "Could not check GitHub SSH signing keys: ${_SSH_KEY_API_OUTPUT}"
    else
      fail "SSH signing key is not present on GitHub — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 2"
    fi
  fi
}

# --- main ---

main() {
  ensure_apt
  install_git
  install_gh_cli
  configure_git_identity
  configure_git_defaults
  configure_commit_template
  gh_auth_login
  COMMIT_SIGNING="true"
  configure_ssh_signing
  write_state
  install_step_extensions "${SCRIPT_DIR}"
  info "Step 2 (git) complete."
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi

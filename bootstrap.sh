#!/usr/bin/env bash
# Bootstrap a new dev machine before the onboarding repo is cloned.
#
# Usage (once the repo is public):
#   curl -fsSL https://raw.githubusercontent.com/sa5mmm7/dev-setup/main/bootstrap.sh | bash
#
# Optional environment variables:
#   ONBOARDING_REPO_URL    Git repo to clone
#   ONBOARDING_CLONE_DIR   Local clone path; defaults to ./dev-setup
#   SKIP_BOOTSTRAP_PULL    Set to 1 to skip git pull in an existing clone
#   TEAM_ENV_PATH          Local path to a ready-to-use config/team.env
#   TEAM_ENV_URL           HTTPS URL to a ready-to-use config/team.env
#
# What this does:
#   1. Ensures git is usable (Xcode CLT on macOS, apt on WSL2)
#   2. Clones or updates the onboarding repo
#   3. Installs team config when TEAM_ENV_PATH or TEAM_ENV_URL is set
#   4. Runs onboarding-doctor.sh once config/team.env exists
set -euo pipefail

BOOTSTRAP_URL="https://raw.githubusercontent.com/sa5mmm7/dev-setup/main/bootstrap.sh"
REPO_URL="${ONBOARDING_REPO_URL:-https://github.com/sa5mmm7/dev-setup.git}"

# --- helpers ---
info() { echo "[INFO] $*"; }
error() { echo "[ERROR] $*" >&2; exit 1; }

find_onboarding_root() {
  local dir="${1}"

  while [[ "${dir}" != "/" ]]; do
    if [[ -d "${dir}/.git" && -f "${dir}/bootstrap.sh" && -f "${dir}/run-onboarding.sh" && -d "${dir}/config" ]]; then
      echo "${dir}"
      return 0
    fi
    dir="$(dirname "${dir}")"
  done

  return 1
}

install_git_help_mac() {
  echo ""
  echo "Git is not usable yet. macOS will now prompt you to install the"
  echo "Xcode Command Line Tools (this includes git)."
  echo ""
  echo "After the install completes, run this script again:"
  echo "  curl -fsSL ${BOOTSTRAP_URL} | bash"
  echo ""
  xcode-select --install 2>/dev/null || true
  exit 0
}

ensure_git() {
  if command -v git >/dev/null 2>&1 && git --version >/dev/null 2>&1; then
    return
  fi

  if [[ "${OS}" == "mac" ]]; then
    install_git_help_mac
  fi

  command -v apt-get >/dev/null 2>&1 || error "apt-get not found. Install git manually, then re-run this script."
  info "Installing git via apt..."
  sudo apt-get update -qq
  sudo apt-get install -y git
  git --version >/dev/null 2>&1 || error "git was installed but is still not usable."
}

resolve_clone_dir() {
  local bootstrap_dir=""
  local existing_root=""

  if [[ -n "${ONBOARDING_CLONE_DIR:-}" ]]; then
    echo "${ONBOARDING_CLONE_DIR}"
    return
  fi

  existing_root="$(find_onboarding_root "${PWD}")" || true
  if [[ -n "${existing_root}" ]]; then
    echo "${existing_root}"
    return
  fi

  if [[ -f "${BASH_SOURCE[0]}" ]]; then
    bootstrap_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    existing_root="$(find_onboarding_root "${bootstrap_dir}")" || true
    if [[ -n "${existing_root}" ]]; then
      echo "${existing_root}"
      return
    fi
  fi

  echo "${PWD}/dev-setup"
}

update_existing_repo() {
  local repo_dir="${1}"
  local ahead_count=""
  local upstream=""

  if [[ "${SKIP_BOOTSTRAP_PULL:-}" == "1" ]]; then
    info "Repo already exists at ${repo_dir}; skipping pull because SKIP_BOOTSTRAP_PULL=1."
    return
  fi

  if [[ -n "$(git -C "${repo_dir}" status --porcelain)" ]]; then
    info "Repo already exists at ${repo_dir}, but has local changes; skipping pull."
    info "Commit, stash, or clean local changes, then run: git -C ${repo_dir} pull --ff-only"
    return
  fi

  upstream="$(git -C "${repo_dir}" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true)"
  if [[ -n "${upstream}" ]]; then
    ahead_count="$(git -C "${repo_dir}" rev-list --count "${upstream}..HEAD")"
    if [[ "${ahead_count}" != "0" ]]; then
      info "Repo already exists at ${repo_dir}, but has ${ahead_count} local commit(s) not on ${upstream}; skipping pull."
      info "Push, merge, or rebase those commits before pulling."
      return
    fi
  else
    info "Repo already exists at ${repo_dir}, but the current branch has no upstream; skipping pull."
    info "Set an upstream or run pull manually if this is expected."
    return
  fi

  info "Repo already exists at ${repo_dir}; pulling latest..."
  git -C "${repo_dir}" pull --ff-only
}

# --- detect OS ---
if [[ "$(uname)" == "Darwin" ]]; then
  OS="mac"
  DOCTOR_SCRIPT="mac-onboarding/onboarding-doctor.sh"
elif grep -qi microsoft /proc/version 2>/dev/null; then
  OS="wsl2"
  DOCTOR_SCRIPT="windows-onboarding/onboarding-doctor.sh"
else
  error "Unsupported OS. Run mac-onboarding/ or windows-onboarding/ manually."
fi

# --- install git if missing or unusable ---
ensure_git

CLONE_DIR="$(resolve_clone_dir)"

# --- clone or update repo ---
if [[ -d "${CLONE_DIR}/.git" ]]; then
  update_existing_repo "${CLONE_DIR}"
elif [[ -e "${CLONE_DIR}" ]]; then
  error "${CLONE_DIR} already exists but is not a git repo. Move it aside or set ONBOARDING_CLONE_DIR."
else
  info "Cloning onboarding repo to ${CLONE_DIR}..."
  git clone "${REPO_URL}" "${CLONE_DIR}"
fi

[[ -f "${CLONE_DIR}/run-onboarding.sh" ]] || error "run-onboarding.sh not found in ${CLONE_DIR}."
[[ -f "${CLONE_DIR}/${DOCTOR_SCRIPT}" ]] || error "${DOCTOR_SCRIPT} not found in ${CLONE_DIR}."

# --- install team config, or stop before onboarding would fail ---
if [[ ! -f "${CLONE_DIR}/config/team.env" ]]; then
  if [[ -n "${TEAM_ENV_PATH:-}" ]]; then
    [[ -f "${TEAM_ENV_PATH}" ]] || error "TEAM_ENV_PATH does not exist: ${TEAM_ENV_PATH}"
    info "Copying team config from ${TEAM_ENV_PATH}..."
    cp "${TEAM_ENV_PATH}" "${CLONE_DIR}/config/team.env"
  elif [[ -n "${TEAM_ENV_URL:-}" ]]; then
    # Require HTTPS to prevent passive interception. The URL itself must point
    # to a server you control — HTTPS does not validate the content's origin.
    [[ "${TEAM_ENV_URL}" == https://* ]] || error "TEAM_ENV_URL must use HTTPS: ${TEAM_ENV_URL}"
    command -v curl >/dev/null 2>&1 || error "curl not found. Install curl or create ${CLONE_DIR}/config/team.env manually."
    info "Downloading team config to ${CLONE_DIR}/config/team.env..."
    curl -fsSL "${TEAM_ENV_URL}" -o "${CLONE_DIR}/config/team.env"
  else
    echo ""
    echo "[ACTION REQUIRED] ${CLONE_DIR}/config/team.env is missing."
    echo "This file is gitignored because it contains team-specific settings for this public repo."
    echo ""
    echo "If your team already has a real team.env, ask your manager, onboarding buddy,"
    echo "or platform team for it."
    echo ""
    echo "If no internal version exists yet, create a local one from the example:"
    echo "  cp ${CLONE_DIR}/config/team.env.example ${CLONE_DIR}/config/team.env"
    echo "  \$EDITOR ${CLONE_DIR}/config/team.env"
    echo ""
    echo "Save it here:"
    echo "  ${CLONE_DIR}/config/team.env"
    echo ""
    echo "Then check your machine again with:"
    echo "  bash ${CLONE_DIR}/${DOCTOR_SCRIPT}"
    echo ""
    echo "For a fully unattended bootstrap, publish a private team.env and run:"
    echo "  curl -fsSL ${BOOTSTRAP_URL} | TEAM_ENV_URL=https://example.com/team.env bash"
    echo ""
    echo "Or use an existing local copy:"
    echo "  curl -fsSL ${BOOTSTRAP_URL} | TEAM_ENV_PATH=/path/to/team.env bash"
    exit 1
  fi
fi

# --- run doctor ---
echo ""
info "Repo ready. Running onboarding doctor..."
(cd "${CLONE_DIR}" && bash "${DOCTOR_SCRIPT}")

echo ""
info "Doctor finished. To install or repair missing tools, run:"
echo "  bash ${CLONE_DIR}/run-onboarding.sh"

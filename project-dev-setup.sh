#!/usr/bin/env bash
# Deploy VS Code workspace config into the current repo.
# Run from the root of the repo you want to configure, then commit the results.
#
# Usage:
#   cd /path/to/your-repo
#   project-dev-setup
set -euo pipefail

REAL_SCRIPT="$(readlink "${BASH_SOURCE[0]}" || echo "${BASH_SOURCE[0]}")"
PROJ_SETUP_DIR="$(cd "$(dirname "${REAL_SCRIPT}")" && pwd)"
CONFIG_VSCODE="${PROJ_SETUP_DIR}/config/vscode"
CONFIG_GIT="${PROJ_SETUP_DIR}/config/git"

# Source lib.sh from the appropriate platform folder (or skip if already sourced by doctor).
# shellcheck disable=SC1091
if ! declare -f info >/dev/null 2>&1; then
  if [[ "$(uname)" == "Darwin" ]]; then
    source "${PROJ_SETUP_DIR}/mac-onboarding/scripts/lib.sh"
  else
    source "${PROJ_SETUP_DIR}/windows-onboarding/scripts/lib.sh"
  fi
fi

# --- prompts ---

prompt_python_path() {
  local versions=()
  local options=()
  PYTHON_PATH="python3"  # default; overwritten below on a valid selection

  if command -v pyenv >/dev/null 2>&1; then
    while IFS= read -r v; do
      [[ -n "${v}" ]] || continue
      versions+=("${v}")
      options+=("pyenv ${v}")
    done < <(pyenv versions --bare 2>/dev/null || true)
  fi

  options+=("system python3")
  local total=$(( ${#versions[@]} + 1 ))

  printf "\nSelect Python interpreter for this project:\n\n"
  select _opt in "${options[@]}"; do
    # Guard arithmetic: non-numeric input (e.g. buffered shell commands) would
    # cause bash's -ge evaluator to interpret the string as a variable name and
    # then fail with "unbound variable" under set -u.
    if ! [[ "${REPLY}" =~ ^[0-9]+$ ]]; then
      echo "Invalid choice — enter 1-${total}"
      continue
    fi
    if [[ "${REPLY}" -ge 1 && "${REPLY}" -le "${#versions[@]}" ]]; then
      PYTHON_PATH="${HOME}/.pyenv/versions/${versions[$((REPLY - 1))]}/bin/python"
      if [[ ! -x "${PYTHON_PATH}" ]]; then
        warn "Interpreter not found at ${PYTHON_PATH} — run step 4 first to install it."
        warn "Defaulting to system python3. Re-run after step 4 to update."
        PYTHON_PATH="python3"
      fi
      break
    elif [[ "${REPLY}" -eq "${total}" ]]; then
      PYTHON_PATH="python3"
      break
    else
      echo "Invalid choice — enter 1-${total}"
    fi
  done </dev/tty

  info "Using interpreter: ${PYTHON_PATH}"
}

load_state() {
  COMMIT_SIGNING="false"
  local state_file="${HOME}/.onboarding-state"
  if [[ -f "${state_file}" ]]; then
    # shellcheck source=/dev/null
    source "${state_file}"
    info "Loaded onboarding state (commit signing: ${COMMIT_SIGNING})"
  else
    warn "No onboarding state found — run step 2 first to configure commit signing. Defaulting to off."
  fi
}

# --- deploy ---

deploy_vscode_settings() {
  if [[ ! -f "${CONFIG_VSCODE}/settings.json" ]]; then
    error "Config file not found: ${CONFIG_VSCODE}/settings.json — repo may be incomplete."
  fi
  mkdir -p .vscode
  backup_if_exists ".vscode/settings.json"
  sed -e "s|__PYTHON_PATH__|${PYTHON_PATH}|g" \
      -e "s|__COMMIT_SIGNING__|${COMMIT_SIGNING}|g" \
      "${CONFIG_VSCODE}/settings.json" > .vscode/settings.json
  info "Deployed .vscode/settings.json"
}

deploy_tasks() {
  mkdir -p .vscode
  safe_deploy "${CONFIG_VSCODE}/tasks.json" .vscode/tasks.json
  safe_deploy "${CONFIG_VSCODE}/install-requirements.sh" .vscode/install-requirements.sh
  chmod +x .vscode/install-requirements.sh
  safe_deploy "${CONFIG_VSCODE}/podman-build.sh" .vscode/podman-build.sh
  chmod +x .vscode/podman-build.sh
  info "Deployed .vscode/tasks.json and helpers"
}

# --- checks ---

check_project_files() {
  printf "\n🔍 Project config files\n"
  local files=(
    ".vscode/settings.json"
    ".vscode/tasks.json"
    ".vscode/podman-build.sh"
  )
  for f in "${files[@]}"; do
    if [[ -f "${PROJ_SETUP_DIR}/${f}" ]]; then
      ok "${f}"
    else
      fail "${f} missing — run: ${PROJ_SETUP_DIR}/project-dev-setup.sh"
    fi
  done
}

# --- main ---

main() {
  load_state
  prompt_python_path
  deploy_vscode_settings
  deploy_tasks

  printf "\n"
  info "Done. Commit .vscode/ so all devs get it on clone, or add it to .gitignore to keep it local."
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi

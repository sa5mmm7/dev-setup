#!/usr/bin/env bash
# shellcheck disable=SC2154  # PYTHON_VERSIONS loaded from config/team.env via lib.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib.sh disable=SC1091
source "${SCRIPT_DIR}/../lib.sh"

install_pyenv() {
  if ! check_command pyenv; then
    info "Installing pyenv..."
    brew install pyenv
  else
    info "pyenv already installed."
    if brew outdated pyenv | grep -q pyenv; then
      info "Upgrading pyenv to ensure latest Python definitions..."
      brew upgrade pyenv
    else
      info "pyenv is up to date."
    fi
  fi
}

install_ruff() {
  if ! check_command ruff; then
    info "Installing Ruff..."
    brew install ruff
  else
    info "Ruff already installed."
  fi
}

install_uv() {
  if ! check_command uv; then
    info "Installing uv..."
    brew install uv
  else
    info "uv already installed."
  fi
}

resolve_python_version() {
  local v="${1}"
  if [[ "${v}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "${v}"
    return
  fi
  local prefix_pattern="${v//./\\.}"
  local resolved
  resolved="$(pyenv install --list 2>/dev/null \
    | grep -E "^\s+${prefix_pattern}(\.[0-9]+)*$" \
    | grep -v '[a-zA-Z]' \
    | tail -1 \
    | tr -d ' ')"
  if [[ -z "${resolved}" ]]; then
    warn "Cannot resolve Python '${v}' to a known version — try: brew upgrade pyenv" >&2
    echo ""
    return
  fi
  info "Resolved Python '${v}' → ${resolved}" >&2
  echo "${resolved}"
}

install_python_versions() {
  for v in "${PYTHON_VERSIONS[@]}"; do
    local resolved
    resolved="$(resolve_python_version "${v}")"
    if [[ -z "${resolved}" ]]; then
      continue
    fi
    if pyenv versions --bare | grep -qx "${resolved}"; then
      info "Python ${resolved} already installed in pyenv."
    else
      info "Installing Python ${resolved} via pyenv..."
      # Workaround for a pyenv shim-rebuild race: a stale .pyenv-shim lock file
      # can cause `pyenv install` to hang or fail on some versions. Remove it
      # before and after install. Remove once upstream pyenv fixes the race.
      rm -f "${HOME}/.pyenv/shims/.pyenv-shim"
      env PYTHON_CONFIGURE_OPTS="--enable-shared" pyenv install -s "${resolved}"
      rm -f "${HOME}/.pyenv/shims/.pyenv-shim"
    fi
  done
}

check_python() {
  printf "\n🔍 Python (step 4)\n"
  if ! check_command pyenv; then
    fail "pyenv not found — run: ./run-onboarding.sh 4"
  else
    ok "pyenv installed"
    for v in "${PYTHON_VERSIONS[@]}"; do
      if [[ "${v}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        if [[ -d "${HOME}/.pyenv/versions/${v}" ]]; then
          ok "Python ${v} installed"
        else
          fail "Python ${v} not found — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 4"
        fi
      else
        local installed
        installed="$(pyenv versions --bare 2>/dev/null | grep -E "^${v//./\\.}\.[0-9]+$" | tail -1 || true)"
        if [[ -n "${installed}" ]]; then
          ok "Python ${v} installed (${installed})"
        else
          fail "Python ${v}.* not found — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 4"
        fi
      fi
    done
  fi

  if check_command ruff; then
    ok "Ruff installed"
  else
    fail "Ruff not found — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 4"
  fi

  if check_command uv; then
    ok "uv installed"
  else
    fail "uv not found — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 4"
  fi

  # shellcheck disable=SC2016  # single quotes intentional: literal string in .zshrc
  if grep -qxF 'eval "$(pyenv init -)"' ~/.zshrc 2>/dev/null; then
    ok "pyenv init in ~/.zshrc"
  else
    fail "pyenv init missing from ~/.zshrc — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 4"
  fi
}

main() {
  ensure_homebrew
  install_pyenv
  install_python_versions
  install_ruff
  install_uv
  # shellcheck disable=SC2016  # single quotes intentional: literal string in .zshrc
  if append_zshrc 'eval "$(pyenv init -)"'; then
    note "${HOME}/.zshrc was updated — run: source ~/.zshrc  (or open a new terminal)"
  fi
  install_step_extensions "${SCRIPT_DIR}"
  info "Step 4 (Python) complete. Use 'pyenv local <version>' in repo roots as needed."
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi

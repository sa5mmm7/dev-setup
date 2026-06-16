#!/usr/bin/env bash
# shellcheck disable=SC2154  # PYTHON_VERSIONS loaded from config/team.env via lib.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib.sh disable=SC1091
source "${SCRIPT_DIR}/../lib.sh"

install_pyenv() {
  if ! check_command pyenv; then
    info "Installing pyenv via curl installer..."
    # Install pyenv build dependencies
    sudo apt-get install -y \
      build-essential libssl-dev zlib1g-dev libbz2-dev libreadline-dev \
      libsqlite3-dev curl libncursesw5-dev xz-utils tk-dev libxml2-dev \
      libxmlsec1-dev libffi-dev liblzma-dev
    curl -fsSL https://pyenv.run | bash
    # shellcheck disable=SC2016
    append_zshrc 'export PYENV_ROOT="$HOME/.pyenv"'
    # shellcheck disable=SC2016
    append_zshrc '[[ -d $PYENV_ROOT/bin ]] && export PATH="$PYENV_ROOT/bin:$PATH"'
    # Make pyenv available in the current session
    export PYENV_ROOT="${HOME}/.pyenv"
    export PATH="${PYENV_ROOT}/bin:${PATH}"
  else
    info "pyenv already installed."
    info "Checking for pyenv updates..."
    pyenv update || warn "pyenv update failed — continuing."
  fi
}

install_ruff() {
  if ! check_command ruff; then
    info "Installing Ruff..."
    curl -LsSf https://astral.sh/ruff/install.sh | sh
  else
    info "Ruff already installed."
  fi
}

install_uv() {
  if ! check_command uv; then
    info "Installing uv..."
    curl -LsSf https://astral.sh/uv/install.sh | sh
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
    warn "Cannot resolve Python '${v}' to a known version — try: pyenv update" >&2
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

  local profile
  profile="$(shell_profile)"
  # shellcheck disable=SC2016  # single quotes intentional: literal string in profile
  if grep -qxF 'eval "$(pyenv init -)"' "${profile}" 2>/dev/null; then
    ok "pyenv init in ${profile}"
  else
    fail "pyenv init missing from ${profile} — run: bash ${ONBOARDING_ROOT}/run-onboarding.sh 4"
  fi
}

main() {
  ensure_apt
  install_pyenv
  install_python_versions
  install_ruff
  install_uv
  # shellcheck disable=SC2016  # single quotes intentional: literal string in profile
  if append_zshrc 'eval "$(pyenv init -)"'; then
    note "$(shell_profile) was updated — run: source $(shell_profile)  (or open a new terminal)"
  fi
  install_step_extensions "${SCRIPT_DIR}"
  info "Step 4 (Python) complete. Use 'pyenv local <version>' in repo roots as needed."
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi

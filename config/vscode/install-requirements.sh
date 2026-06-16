#!/usr/bin/env bash
# Discover and install dependencies for sub-projects into a .venv.
# Supports uv (pyproject.toml or requirements.txt) and pip (requirements.txt).

set -euo pipefail

candidates=()
while IFS= read -r f; do
  candidates+=("${f}")
done < <(find . \( -name "requirements*.txt" -o -name "pyproject.toml" \) \
  ! -path "*/.venv/*" \
  ! -path "*/.git/*" \
  ! -path "*/node_modules/*" \
  ! -path "*/.devcontainer/*" \
  | sort)

if [[ ${#candidates[@]} -eq 0 ]]; then
  echo "[WARN] No requirements.txt or pyproject.toml found in this project."
  exit 0
fi

ensure_venv() {
  local project_dir="${1}"
  local venv_dir="${project_dir}/.venv"
  if [[ ! -d "${venv_dir}" ]]; then
    printf "Creating .venv in %s...\n" "${project_dir}"
    if command -v uv >/dev/null 2>&1; then
      uv venv "${venv_dir}"
    else
      python3 -m venv "${venv_dir}"
    fi
  fi
}

printf "\nSelect file to install from:\n\n"
PS3="Choice: "
select f in "${candidates[@]}"; do
  if [[ -n "${f}" ]]; then
    project_dir="$(dirname "${f}")"
    printf "\nInstalling from %s...\n" "${f}"
    if command -v uv >/dev/null 2>&1; then
      if [[ "${f}" == */pyproject.toml ]]; then
        uv sync --project "${project_dir}"
      else
        ensure_venv "${project_dir}"
        uv pip install --python "${project_dir}/.venv/bin/python" -r "${f}"
      fi
    else
      ensure_venv "${project_dir}"
      "${project_dir}/.venv/bin/pip" install -r "${f}"
    fi
    printf "\nDone. Activate with: source %s/.venv/bin/activate\n" "${project_dir}"
    break
  else
    echo "Invalid choice — enter a number"
  fi
done

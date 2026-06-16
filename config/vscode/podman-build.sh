#!/usr/bin/env bash
# Find Dockerfiles in the repo, let the user select one, and build it with Podman.
set -euo pipefail

dockerfiles=()
while IFS= read -r f; do
  dockerfiles+=("${f}")
done < <(find . \( -name "Dockerfile" -o -name "Dockerfile.*" \) \
  ! -path "*/.git/*" \
  ! -path "*/.devcontainer/*" \
  ! -path "*/node_modules/*" \
  | sed 's|^\./||' \
  | sort)

if [[ ${#dockerfiles[@]} -eq 0 ]]; then
  echo "[WARN] No Dockerfiles found in this repo."
  exit 0
fi

if [[ ${#dockerfiles[@]} -eq 1 ]]; then
  chosen="${dockerfiles[0]}"
else
  printf "\nDockerfiles found — select one to build:\n\n"
  PS3="Choice: "
  chosen=""
  select f in "${dockerfiles[@]}"; do
    if [[ -n "${f}" ]]; then
      chosen="${f}"
      break
    else
      echo "Invalid choice — enter a number"
    fi
  done
fi

image="$(basename "${PWD}"):$(basename "${chosen}" | sed 's/Dockerfile\.*//' | sed 's/^$/latest/')"
printf "\nBuilding %s → %s\n\n" "${chosen}" "${image}"
podman build -f "${chosen}" -t "${image}" .

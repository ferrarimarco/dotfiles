#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

REPOSITORY_ROOT="$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"
REPO_PHYS="$(cd "${REPOSITORY_ROOT}" && pwd -P)"

TMP_FILES=()
cleanup_tmp_files() {
  local f
  for f in ${TMP_FILES[@]+"${TMP_FILES[@]}"}; do
    [ -n "${f}" ] && rm -f "${f}"
  done
}
trap cleanup_tmp_files EXIT

make_temp_file() {
  local tmp_path
  tmp_path="$(mktemp)" || return 1
  TMP_FILES+=("${tmp_path}")
  printf '%s\n' "${tmp_path}"
}

JQ_SORT_FILTER='
  def norm:
    if (.permissions? | type) == "object" and (.permissions.allow? | type) == "array" and (.permissions.allow | all(type == "string"))
    then .permissions.allow |= unique
    else .
    end;
  if . == norm then empty else norm end
'

PYTHON_SORT_SCRIPT='
import json, sys
path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    data = json.load(f)
changed = False
if isinstance(data, dict):
    perms = data.get("permissions")
    if isinstance(perms, dict):
        allow = perms.get("allow")
        if isinstance(allow, list) and all(isinstance(x, str) for x in allow):
            new_allow = sorted(set(allow))
            if new_allow != allow:
                perms["allow"] = new_allow
                changed = True
if changed:
    json.dump(data, sys.stdout, indent=2, ensure_ascii=False)
    sys.stdout.write("\n")
'

is_macos() {
  local os_name
  os_name="$(uname -s)" || return 1
  [ "${os_name#*"Darwin"}" != "${os_name}" ]
}

is_wsl() {
  [ -f /proc/version ] && grep -i "microsoft" /proc/version >/dev/null 2>&1
}

is_ci() {
  [ "${GITHUB_ACTIONS:-}" = "true" ] || [ "${CI:-}" = "true" ]
}

is_ci_runner_default_file() {
  case "$1" in
  .bash_logout | .bash_profile | .bashrc | .gitconfig | .profile | .zlogin | .zlogout | .zshenv | .zshrc)
    return 0
    ;;
  *)
    return 1
    ;;
  esac
}

# Resolve a path (even if its leaf directories do not exist yet) by normalizing
# `.` and `..` segments and resolving the deepest existing ancestor via `pwd -P`.
resolve_physical_path() {
  local input_path="$1"
  local raw_path base_dir
  case "${input_path}" in
  /*) raw_path="${input_path}" ;;
  *)
    base_dir="$(pwd -P)" || return 1
    raw_path="${base_dir}/${input_path}"
    ;;
  esac

  local rest="${raw_path#/}" seg
  local -a stack=()
  while [ -n "${rest}" ]; do
    case "${rest}" in
    */*)
      seg="${rest%%/*}"
      rest="${rest#*/}"
      ;;
    *)
      seg="${rest}"
      rest=""
      ;;
    esac
    if [ -z "${seg}" ] || [ "${seg}" = "." ]; then
      continue
    elif [ "${seg}" = ".." ]; then
      if [ "${#stack[@]}" -gt 0 ]; then
        unset "stack[$((${#stack[@]} - 1))]"
        stack=(${stack[@]+"${stack[@]}"})
      fi
    else
      stack+=("${seg}")
    fi
  done

  local norm=""
  if [ "${#stack[@]}" -eq 0 ]; then
    norm="/"
  else
    for seg in "${stack[@]}"; do
      norm="${norm}/${seg}"
    done
  fi

  local ancestor="${norm}" suffix="" base_seg
  while [ ! -d "${ancestor}" ] && [ "${ancestor}" != "/" ]; do
    base_seg="$(basename "${ancestor}")"
    if [ -z "${suffix}" ]; then
      suffix="${base_seg}"
    else
      suffix="${base_seg}/${suffix}"
    fi
    ancestor="$(dirname "${ancestor}")"
  done

  local ancestor_phys
  ancestor_phys="$(cd "${ancestor}" && pwd -P)" || return 1
  if [ -z "${suffix}" ]; then
    printf '%s\n' "${ancestor_phys}"
  elif [ "${ancestor_phys}" = "/" ]; then
    printf '/%s\n' "${suffix}"
  else
    printf '%s/%s\n' "${ancestor_phys}" "${suffix}"
  fi
}

# Compute a relative path from an existing directory to a target path using
# physical directory paths, avoiding GNU-only `realpath --relative-to`.
compute_relative_path() {
  local from_dir="$1"
  local to_path="$2"
  local to_dir to_base
  to_dir="$(cd "$(dirname "${to_path}")" && pwd -P)" || return 1
  to_base="$(basename "${to_path}")"
  from_dir="$(cd "${from_dir}" && pwd -P)" || return 1

  local common="${from_dir}"
  local up=""
  while [ "${to_dir#"${common}"/}" = "${to_dir}" ] && [ "${to_dir}" != "${common}" ]; do
    [ "${common}" = "/" ] && break
    common="$(dirname "${common}")"
    if [ -z "${up}" ]; then
      up=".."
    else
      up="${up}/.."
    fi
    [ "${common}" = "/" ] && break
  done

  local down=""
  if [ "${common}" = "/" ]; then
    down="${to_dir#/}"
  elif [ "${to_dir}" != "${common}" ]; then
    down="${to_dir#"${common}"/}"
  fi

  local rel=""
  if [ -n "${up}" ] && [ -n "${down}" ]; then
    rel="${up}/${down}/${to_base}"
  elif [ -n "${up}" ]; then
    rel="${up}/${to_base}"
  elif [ -n "${down}" ]; then
    rel="${down}/${to_base}"
  else
    rel="${to_base}"
  fi
  printf '%s\n' "${rel}"
}

# Sort and deduplicate known unordered arrays in JSON config files in place.
normalize_json_arrays() {
  local file="$1"
  local ref_name="${2:-$file}"
  [[ "${ref_name}" == *.json ]] || return 0
  [ -s "${file}" ] || return 0

  local tmp_file
  tmp_file="$(make_temp_file)" || return 1
  local ok=0
  if command -v jq >/dev/null 2>&1; then
    if jq "${JQ_SORT_FILTER}" "${file}" >"${tmp_file}" 2>/dev/null; then
      ok=1
    fi
  elif command -v python3 >/dev/null 2>&1; then
    if python3 -c "${PYTHON_SORT_SCRIPT}" "${file}" >"${tmp_file}" 2>/dev/null; then
      ok=1
    fi
  fi

  if [ "${ok}" -eq 1 ] && [ -s "${tmp_file}" ] && ! cmp -s "${file}" "${tmp_file}"; then
    cp "${tmp_file}" "${file}" || return 1
  fi
  rm -f "${tmp_file}"
}

is_valid_json_if_applicable() {
  local file="$1"
  local ref_name="${2:-$file}"
  [[ "${ref_name}" == *.json ]] || return 0
  if command -v jq >/dev/null 2>&1; then
    jq empty "${file}" >/dev/null 2>&1
  elif command -v python3 >/dev/null 2>&1; then
    python3 -m json.tool "${file}" >/dev/null 2>&1
  else
    return 0
  fi
}

# Append a trailing newline to target_file when repo_file ends with one and
# target_file omits it (common when tools serialize JSON via JSON.stringify).
normalize_eof_newline() {
  local repo_file="$1"
  local target_file="$2"
  if [ -s "${repo_file}" ] && [ -s "${target_file}" ]; then
    if [ -z "$(tail -c 1 "${repo_file}")" ] && [ -n "$(tail -c 1 "${target_file}")" ]; then
      printf '\n' >>"${target_file}" || return 1
    fi
  fi
}

has_only_eof_newline_diff() {
  local file_a="$1"
  local file_b="$2"
  local tmp_a tmp_b
  tmp_a="$(make_temp_file)" || return 1
  tmp_b="$(make_temp_file)" || return 1
  cp "${file_a}" "${tmp_a}" || return 1
  cp "${file_b}" "${tmp_b}" || return 1
  if [ -s "${tmp_a}" ] && [ -n "$(tail -c 1 "${tmp_a}")" ]; then
    printf '\n' >>"${tmp_a}" || return 1
  fi
  if [ -s "${tmp_b}" ] && [ -n "$(tail -c 1 "${tmp_b}")" ]; then
    printf '\n' >>"${tmp_b}" || return 1
  fi
  local rc=0
  cmp -s "${tmp_a}" "${tmp_b}" || rc=$?
  rm -f "${tmp_a}" "${tmp_b}"
  return "${rc}"
}

# Check whether candidate_file and target_file share enough non-blank lines to
# treat target_file as derived from candidate_file rather than an unrelated
# pre-existing host file (such as /etc/skel/.bashrc). Prints total diff lines
# on stdout when similar enough, or returns 1 when unrelated.
score_base_similarity() {
  local candidate_file="$1"
  local target_file="$2"
  local cand_nonblank target_nonblank diff_out stats diff_lines removed_nonblank unchanged_nonblank

  cand_nonblank="$(awk '/[^[:space:]]/ { c++ } END { print c + 0 }' "${candidate_file}")" || return 1
  target_nonblank="$(awk '/[^[:space:]]/ { c++ } END { print c + 0 }' "${target_file}")" || return 1

  diff_out="$(command diff -U0 "${candidate_file}" "${target_file}" || true)"
  stats="$(
    awk '
      /^\+\+\+ / || /^--- / { next }
      /^[+-]/ {
        total++
        if ($0 ~ /^-[^+-]/ || $0 ~ /^--/ || $0 ~ /^-\+/) {
          line = substr($0, 2)
          if (line ~ /[^[:space:]]/) removed_nb++
        }
      }
      END { printf "%d %d\n", total + 0, removed_nb + 0 }
    ' <<<"${diff_out}"
  )" || return 1

  diff_lines="${stats%% *}"
  removed_nonblank="${stats#* }"
  unchanged_nonblank=$((cand_nonblank - removed_nonblank))

  if [ "${cand_nonblank}" -gt 0 ] || [ "${target_nonblank}" -gt 0 ]; then
    if [ "${unchanged_nonblank}" -le 0 ]; then
      return 1
    fi
    if [ $((unchanged_nonblank * 2)) -lt "${cand_nonblank}" ]; then
      return 1
    fi
    if [ $((unchanged_nonblank * 3)) -lt "${target_nonblank}" ]; then
      return 1
    fi
  fi

  printf '%s\n' "${diff_lines}"
}

# Find the commit in Git history of repo_file (following renames) that is the
# closest ancestor of target_file, breaking ties away from repo_file so
# overlapping edits against HEAD enter git merge-file instead of auto-adopting.
find_best_base() {
  local repo_file="$1"
  local target_file="$2"
  local out_base_file="$3"

  local repo_rel="${repo_file#"${REPOSITORY_ROOT}/"}"
  git -C "${REPOSITORY_ROOT}" ls-files --error-unmatch "${repo_rel}" >/dev/null 2>&1 || return 1

  local log_output=""
  log_output="$(git -C "${REPOSITORY_ROOT}" log -n 50 --follow --name-only --format="COMMIT:%H" -- "${repo_rel}" 2>/dev/null || true)"
  [ -n "${log_output}" ] || return 1

  local best_commit=""
  local min_diff=-1
  local current_commit=""
  local candidate_file
  candidate_file="$(make_temp_file)" || return 1

  local line
  while IFS= read -r line; do
    if [[ "${line}" == COMMIT:* ]]; then
      current_commit="${line#COMMIT:}"
      continue
    fi
    [ -n "${line}" ] || continue
    [ -n "${current_commit}" ] || continue

    if git -C "${REPOSITORY_ROOT}" show "${current_commit}:${line}" >"${candidate_file}" 2>/dev/null; then
      normalize_json_arrays "${candidate_file}" "${repo_file}" || return 1
      if cmp -s "${candidate_file}" "${target_file}"; then
        cp "${candidate_file}" "${out_base_file}" || return 1
        rm -f "${candidate_file}"
        printf '%s\n' "${current_commit}"
        return 0
      fi
      local diff_lines=""
      if diff_lines="$(score_base_similarity "${candidate_file}" "${target_file}")"; then
        if [ "${min_diff}" -lt 0 ] ||
          [ "${diff_lines}" -lt "${min_diff}" ] ||
          { [ "${diff_lines}" -eq "${min_diff}" ] && cmp -s "${repo_file}" "${out_base_file}" && ! cmp -s "${repo_file}" "${candidate_file}"; }; then
          min_diff="${diff_lines}"
          best_commit="${current_commit}"
          cp "${candidate_file}" "${out_base_file}" || return 1
        fi
      fi
    fi
    current_commit=""
  done <<<"${log_output}"

  rm -f "${candidate_file}"
  if [ -n "${best_commit}" ]; then
    printf '%s\n' "${best_commit}"
    return 0
  fi
  return 1
}

# Atomically replace target_file with a relative symlink to repo_file so active
# file watchers never observe ENOENT.
restore_file_symlink_atomically() {
  local repo_file="$1"
  local target_file="$2"
  local target_dir rel_repo tmp_link
  target_dir="$(dirname "${target_file}")"
  mkdir -p "${target_dir}" || return 1

  if [ -L "${target_file}" ] && [ -d "${target_file}" ]; then
    rm -f "${target_file}" || return 1
  fi

  rel_repo="$(compute_relative_path "${target_dir}" "${repo_file}")" || return 1
  tmp_link="${target_file}.dotfiles_tmp_$$"
  ln -sfn "${rel_repo}" "${tmp_link}" || return 1
  if ! mv -f "${tmp_link}" "${target_file}"; then
    rm -f "${tmp_link}"
    return 1
  fi
}

symlink_points_into_repo() {
  local link_path="$1"
  local link_target link_dir raw_path resolved
  link_target="$(readlink "${link_path}")" || return 1
  link_dir="$(cd "$(dirname "${link_path}")" && pwd -P)" || return 1
  case "${link_target}" in
  /*) raw_path="${link_target}" ;;
  *) raw_path="${link_dir}/${link_target}" ;;
  esac

  resolved="$(resolve_physical_path "${raw_path}")" || return 1
  case "${resolved}" in
  "${REPO_PHYS}" | "${REPO_PHYS}"/*) return 0 ;;
  *) return 1 ;;
  esac
}

directory_has_only_repo_symlinks() {
  local dir_path="$1"
  if [ -n "$(find "${dir_path}" -not -type l -not -type d -print -quit)" ]; then
    return 1
  fi
  local links_out=""
  links_out="$(find "${dir_path}" -type l)" || return 1
  if [ -n "${links_out}" ]; then
    local link_item
    while IFS= read -r link_item; do
      [ -n "${link_item}" ] || continue
      symlink_points_into_repo "${link_item}" || return 1
    done <<<"${links_out}"
  fi
  return 0
}

link_directory_entry() {
  local repo_dir="$1"
  local target_link="$2"
  local target_parent rel_repo

  if [ -L "${target_link}" ] && [ "${target_link}" -ef "${repo_dir}" ]; then
    return 0
  fi

  if [ -e "${target_link}" ] && [ ! -L "${target_link}" ]; then
    if [ -d "${target_link}" ] && directory_has_only_repo_symlinks "${target_link}"; then
      echo "Replacing legacy symlink-only directory with directory link: ${target_link}"
      find "${target_link}" -type l -delete || return 1
      find "${target_link}" -depth -type d -delete || return 1
    else
      echo "Error: Conflicting path exists and is not a symbolic link: ${target_link}" >&2
      return 1
    fi
  fi

  target_parent="$(dirname "${target_link}")"
  mkdir -p "${target_parent}" || return 1
  if [ -L "${target_link}" ]; then
    rm -f "${target_link}" || return 1
  fi
  rel_repo="$(compute_relative_path "${target_parent}" "${repo_dir}")" || return 1
  ln -s "${rel_repo}" "${target_link}" || return 1
}

# Emit tab-separated `type\trepo_path\ttarget_path` records for one package.
enumerate_package_entries() {
  local packages_abs="$1"
  local target_abs="$2"
  local pkg="$3"
  local pkg_dir="${packages_abs}/${pkg}"

  if [ -d "${pkg_dir}" ]; then
    local files_out=""
    files_out="$(find "${pkg_dir}" -type f -not -name ".DS_Store" -not -name ".*.swp" -not -name "*~" | sort)" || return 1
    if [ -n "${files_out}" ]; then
      local repo_file rel_path
      while IFS= read -r repo_file; do
        [ -n "${repo_file}" ] || continue
        rel_path="${repo_file#"${pkg_dir}/"}"
        printf 'file\t%s\t%s\n' "${repo_file}" "${target_abs}/${rel_path}"
      done <<<"${files_out}"
    fi
  fi

  case "${pkg}" in
  agents)
    printf 'file\t%s\t%s\n' "${REPOSITORY_ROOT}/.agents/AGENTS.md" "${target_abs}/.agents/AGENTS.md"
    printf 'dir\t%s\t%s\n' "${REPOSITORY_ROOT}/.agents/skills" "${target_abs}/.agents/skills"
    ;;
  claude)
    printf 'dir\t%s\t%s\n' "${REPOSITORY_ROOT}/.agents/skills" "${target_abs}/.claude/skills"
    ;;
  editorconfig)
    printf 'file\t%s\t%s\n' "${REPOSITORY_ROOT}/.editorconfig" "${target_abs}/.editorconfig"
    ;;
  gemini)
    printf 'dir\t%s\t%s\n' "${REPOSITORY_ROOT}/.agents/skills" "${target_abs}/.gemini/skills"
    ;;
  git)
    printf 'file\t%s\t%s\n' "${REPOSITORY_ROOT}/.gitattributes" "${target_abs}/.gitattributes"
    ;;
  iterm2)
    if is_macos; then
      printf 'file\t%s\t%s\n' \
        "${packages_abs}/iterm2/.config/iTerm2/DynamicProfiles/Default.json" \
        "${target_abs}/Library/Application Support/iTerm2/DynamicProfiles/Default.json"
    fi
    ;;
  vscode)
    if is_macos; then
      printf 'file\t%s\t%s\n' \
        "${packages_abs}/vscode/.config/Code/User/settings.json" \
        "${target_abs}/Library/Application Support/Code/User/settings.json"
    fi
    ;;
  esac
}

list_all_packages() {
  local packages_abs="$1"
  {
    printf 'agents\n'
    printf 'editorconfig\n'
    if [ -d "${packages_abs}" ]; then
      find "${packages_abs}" -mindepth 1 -maxdepth 1 -type d -exec basename {} \;
    fi
  } | sort -u
}

validate_packages() {
  local packages_abs="$1"
  shift
  local valid_out=""
  valid_out="$(list_all_packages "${packages_abs}")" || return 1

  local pkg
  for pkg in "$@"; do
    local found=0 v
    while IFS= read -r v; do
      if [ "${v}" = "${pkg}" ]; then
        found=1
        break
      fi
    done <<<"${valid_out}"
    if [ "${found}" -eq 0 ]; then
      echo "Error: Unknown package: ${pkg}" >&2
      return 1
    fi
  done
}

enumerate_packages_entries() {
  local packages_abs="$1"
  local target_abs="$2"
  shift 2

  local pkg
  for pkg in "$@"; do
    enumerate_package_entries "${packages_abs}" "${target_abs}" "${pkg}" || return 1
  done
}

has_package_arg() {
  local needle="$1"
  shift
  local pkg
  for pkg in "$@"; do
    [ "${pkg}" = "${needle}" ] && return 0
  done
  return 1
}

prune_empty_parents() {
  local start_dir="$1"
  local stop_dir="$2"
  local cur="${start_dir}"
  while [ "${cur}" != "${stop_dir}" ] && [ "${cur}" != "/" ] && [ "${cur}" != "." ]; do
    rmdir "${cur}" 2>/dev/null || break
    cur="$(dirname "${cur}")"
  done
}

list_legacy_repo_links() {
  local target_abs="$1"
  local candidate
  for candidate in \
    "${target_abs}/.devcontainer/devcontainer.json" \
    "${target_abs}/.shells/.zsh/plugins/.gitignore" \
    "${target_abs}/.shells/.zsh/themes/.gitignore"; do
    if [ -L "${candidate}" ] && symlink_points_into_repo "${candidate}"; then
      printf '%s\n' "${candidate}"
    fi
  done
}

# List dangling symlinks in package-mirrored subdirectories that point into
# REPOSITORY_ROOT and are not active managed target paths.
list_orphaned_dangling_links() {
  local packages_abs="$1"
  local target_abs="$2"
  shift 2

  local -a all_pkgs=()
  local pkgs_list="" p
  pkgs_list="$(list_all_packages "${packages_abs}")" || return 1
  while IFS= read -r p; do
    [ -n "${p}" ] && all_pkgs+=("${p}")
  done <<<"${pkgs_list}"

  local all_entries_out=""
  all_entries_out="$(enumerate_packages_entries "${packages_abs}" "${target_abs}" "${all_pkgs[@]}")" || return 1
  local managed_targets=""
  if [ -n "${all_entries_out}" ]; then
    managed_targets="$(awk -F'\t' '{ print $3 }' <<<"${all_entries_out}")" || return 1
  fi

  local pkg pkg_dir sub rel_subdirs=""
  rel_subdirs="$(
    for pkg in "$@"; do
      pkg_dir="${packages_abs}/${pkg}"
      [ -d "${pkg_dir}" ] || continue
      find "${pkg_dir}" -mindepth 1 -type d | while IFS= read -r sub; do
        [ -n "${sub}" ] || continue
        printf '%s\n' "${sub#"${pkg_dir}/"}"
      done
    done | sort -u
  )" || return 1
  [ -n "${rel_subdirs}" ] || return 0

  local rel_subdir target_subdir
  while IFS= read -r rel_subdir; do
    [ -n "${rel_subdir}" ] || continue
    target_subdir="${target_abs}/${rel_subdir}"
    [ -d "${target_subdir}" ] || continue

    local links_out=""
    links_out="$(find "${target_subdir}" -maxdepth 1 -type l | sort)" || return 1
    [ -n "${links_out}" ] || continue

    local candidate_link
    while IFS= read -r candidate_link; do
      [ -n "${candidate_link}" ] || continue
      [ ! -e "${candidate_link}" ] || continue
      if [ -n "${managed_targets}" ] && grep -Fx "${candidate_link}" <<<"${managed_targets}" >/dev/null 2>&1; then
        continue
      fi
      if symlink_points_into_repo "${candidate_link}"; then
        printf '%s\n' "${candidate_link}"
      fi
    done <<<"${links_out}"
  done <<<"${rel_subdirs}"
}

cleanup_legacy_and_orphaned_links() {
  local packages_abs="$1"
  local target_abs="$2"
  shift 2

  local legacy_out=""
  legacy_out="$(list_legacy_repo_links "${target_abs}")" || return 1
  if [ -n "${legacy_out}" ]; then
    local legacy_link
    while IFS= read -r legacy_link; do
      [ -n "${legacy_link}" ] || continue
      echo "Removing legacy symlink: ${legacy_link}"
      rm -f "${legacy_link}" || return 1
      prune_empty_parents "$(dirname "${legacy_link}")" "${target_abs}"
    done <<<"${legacy_out}"
  fi

  local orphaned_out=""
  orphaned_out="$(list_orphaned_dangling_links "${packages_abs}" "${target_abs}" "$@")" || return 1
  if [ -n "${orphaned_out}" ]; then
    local dangling_link
    while IFS= read -r dangling_link; do
      [ -n "${dangling_link}" ] || continue
      echo "Pruning obsolete symlink: ${dangling_link}"
      rm -f "${dangling_link}" || return 1
    done <<<"${orphaned_out}"
  fi
}

print_conflict_remediation() {
  local repo_file="$1"
  local target_file="$2"
  echo "       Inspect differences: command diff -u \"${repo_file}\" \"${target_file}\"" >&2
  echo "       Keep target version: cp \"${target_file}\" \"${repo_file}\" && make link" >&2
  echo "       Keep repo version:   rm \"${target_file}\" && make link" >&2
}

reconcile_and_link_file() {
  local repo_file="$1"
  local target_file="$2"
  local target_abs="$3"
  local target_rel="${target_file#"${target_abs}/"}"

  normalize_json_arrays "${repo_file}" || return 1

  # CI runner images ship default shell startup files (.bashrc, .profile) and,
  # on macOS, a global Git configuration in $HOME.
  if is_ci && [ "${target_abs}" = "${HOME}" ] && is_ci_runner_default_file "${target_rel}" &&
    [ -f "${target_file}" ] && [ ! -L "${target_file}" ]; then
    echo "Removing CI runner default file: ${target_file}"
    rm -f "${target_file}" || return 1
  fi

  if [ -e "${target_file}" ] && [ ! -L "${target_file}" ] && [ ! -f "${target_file}" ]; then
    echo "Error: Conflicting non-regular file exists at ${target_file}" >&2
    return 1
  fi

  if [ -f "${target_file}" ] && [ ! -L "${target_file}" ] && [ ! "${target_file}" -ef "${repo_file}" ]; then
    local norm_target
    norm_target="$(make_temp_file)" || return 1
    cp "${target_file}" "${norm_target}" || return 1
    normalize_eof_newline "${repo_file}" "${norm_target}" || return 1
    normalize_json_arrays "${norm_target}" "${repo_file}" || return 1

    local conflict=0
    if ! is_valid_json_if_applicable "${norm_target}" "${repo_file}"; then
      echo "Error: Severed JSON target file contains invalid JSON: ${target_file}" >&2
      print_conflict_remediation "${repo_file}" "${target_file}"
      rm -f "${norm_target}"
      return 1
    fi
    if cmp -s "${repo_file}" "${norm_target}"; then
      echo "Healing severed symlink (identical content): ${target_file}"
      restore_file_symlink_atomically "${repo_file}" "${target_file}" || return 1
    else
      local base_file base_commit=""
      base_file="$(make_temp_file)" || return 1
      if base_commit="$(find_best_base "${repo_file}" "${norm_target}" "${base_file}")"; then
        local short_base="${base_commit:0:7}"
        if cmp -s "${repo_file}" "${base_file}"; then
          echo "Adopting updated config from target (diverged from ${short_base}): ${target_file} -> ${repo_file}"
          echo "  Review tool changes with: git diff -- \"${repo_file#"${REPOSITORY_ROOT}/"}\""
          cp "${norm_target}" "${repo_file}" || return 1
          restore_file_symlink_atomically "${repo_file}" "${target_file}" || return 1
        elif cmp -s "${norm_target}" "${base_file}"; then
          echo "Healing stale severed symlink (matches ${short_base}, preserving newer repo changes): ${target_file}"
          restore_file_symlink_atomically "${repo_file}" "${target_file}" || return 1
        else
          local merged_file
          merged_file="$(make_temp_file)" || return 1
          cp "${repo_file}" "${merged_file}" || return 1
          if git merge-file -q "${merged_file}" "${base_file}" "${norm_target}" &&
            is_valid_json_if_applicable "${merged_file}" "${repo_file}"; then
            normalize_json_arrays "${merged_file}" "${repo_file}" || return 1
            echo "Merged non-overlapping changes (3-way merge via base ${short_base}): ${target_file} + ${repo_file}"
            echo "  Review merged result with: git diff -- \"${repo_file#"${REPOSITORY_ROOT}/"}\""
            cp "${merged_file}" "${repo_file}" || return 1
            rm -f "${merged_file}"
            restore_file_symlink_atomically "${repo_file}" "${target_file}" || return 1
          else
            rm -f "${merged_file}"
            echo "Error: Overlapping or invalid 3-way merge conflict between ${repo_file} and ${target_file} (base ${short_base})" >&2
            echo "       Both sides modified overlapping lines or produced invalid JSON since ${short_base}." >&2
            print_conflict_remediation "${repo_file}" "${target_file}"
            conflict=1
          fi
        fi
      else
        echo "Error: Conflicting regular file with differing or unrelated content: ${target_file}" >&2
        echo "       Repository source:   ${repo_file}" >&2
        print_conflict_remediation "${repo_file}" "${target_file}"
        conflict=1
      fi
      rm -f "${base_file}"
    fi

    rm -f "${norm_target}"
    [ "${conflict}" -eq 0 ] || return 1
    return 0
  fi

  if [ ! -L "${target_file}" ] || [ ! "${target_file}" -ef "${repo_file}" ]; then
    restore_file_symlink_atomically "${repo_file}" "${target_file}" || return 1
  fi
}

cmd_link() {
  local packages_abs="$1"
  local target_abs="$2"
  shift 2

  local has_conflict=0
  cleanup_legacy_and_orphaned_links "${packages_abs}" "${target_abs}" "$@"

  local all_entries=""
  all_entries="$(enumerate_packages_entries "${packages_abs}" "${target_abs}" "$@")"
  if [ -n "${all_entries}" ]; then
    local link_kind src_file dst_file
    while IFS=$'\t' read -r link_kind src_file dst_file; do
      [ -n "${link_kind}" ] || continue
      if [ "${link_kind}" = "dir" ]; then
        link_directory_entry "${src_file}" "${dst_file}" || has_conflict=1
      else
        reconcile_and_link_file "${src_file}" "${dst_file}" "${target_abs}" || has_conflict=1
      fi
    done <<<"${all_entries}"
  fi

  if has_package_arg "wsl" "$@" && is_wsl && [ "${target_abs}" = "${HOME}" ] && [ -e /etc/wsl.conf ]; then
    sudo cp -fv "${target_abs}/.config/wsl/wsl.conf" /etc/wsl.conf
  fi

  [ "${has_conflict}" -eq 0 ]
}

cmd_check() {
  local packages_abs="$1"
  local target_abs="$2"
  shift 2

  local c_red="" c_yellow="" c_green="" c_cyan="" c_bold="" c_reset=""
  local -a diff_color_flags=()
  if [ -z "${NO_COLOR:-}" ] && { [ -t 1 ] || [ -n "${FORCE_COLOR:-}" ] || [ -n "${CLICOLOR_FORCE:-}" ]; }; then
    c_red=$'\033[1;31m'
    c_yellow=$'\033[1;33m'
    c_green=$'\033[1;32m'
    c_cyan=$'\033[36m'
    c_bold=$'\033[1m'
    c_reset=$'\033[0m'
    if command diff --color=always /dev/null /dev/null >/dev/null 2>&1; then
      diff_color_flags=(--color=always)
    fi
  fi

  local issues=0
  local checked=0

  local legacy_out=""
  legacy_out="$(list_legacy_repo_links "${target_abs}")"
  if [ -n "${legacy_out}" ]; then
    local legacy_link
    while IFS= read -r legacy_link; do
      [ -n "${legacy_link}" ] || continue
      echo "${c_yellow}[LEGACY SYMLINK]${c_reset} ${c_cyan}${legacy_link}${c_reset} -> $(readlink "${legacy_link}") (obsolete link to remove)"
      issues=$((issues + 1))
    done <<<"${legacy_out}"
  fi

  local check_entries=""
  check_entries="$(enumerate_packages_entries "${packages_abs}" "${target_abs}" "$@")"
  if [ -n "${check_entries}" ]; then
    local item_type repo_path target_path repo_display
    while IFS=$'\t' read -r item_type repo_path target_path; do
      [ -n "${item_type}" ] || continue
      checked=$((checked + 1))
      repo_display="${repo_path#"${REPOSITORY_ROOT}/"}"

      if [ -L "${target_path}" ] && [ ! -e "${target_path}" ]; then
        echo "${c_red}[BROKEN SYMLINK]${c_reset} ${c_cyan}${target_path}${c_reset} -> $(readlink "${target_path}") (dangling target, expected ${c_bold}${repo_display}${c_reset})"
        issues=$((issues + 1))
      elif [ ! -e "${target_path}" ] && [ ! -L "${target_path}" ]; then
        echo "${c_red}[MISSING]${c_reset} ${c_cyan}${target_path}${c_reset} (not linked from ${c_bold}${repo_display}${c_reset})"
        issues=$((issues + 1))
      elif [ -L "${target_path}" ] && [ ! "${target_path}" -ef "${repo_path}" ]; then
        echo "${c_red}[WRONG SYMLINK]${c_reset} ${c_cyan}${target_path}${c_reset} -> $(readlink "${target_path}") (expected ${c_bold}${repo_display}${c_reset})"
        issues=$((issues + 1))
      elif [ "${item_type}" = "dir" ] && [ ! -L "${target_path}" ]; then
        echo "${c_red}[SEVERED SYMLINK]${c_reset} ${c_cyan}${target_path}${c_reset} is not a symbolic link (expected directory link to ${c_bold}${repo_display}${c_reset})"
        issues=$((issues + 1))
      elif [ "${item_type}" = "file" ] && [ ! -L "${target_path}" ]; then
        if [ ! -f "${target_path}" ]; then
          echo "${c_red}[CONFLICT]${c_reset} ${c_cyan}${target_path}${c_reset} exists and is not a regular file or symbolic link (expected ${c_bold}${repo_display}${c_reset})"
          issues=$((issues + 1))
        elif [ ! "${target_path}" -ef "${repo_path}" ]; then
          if cmp -s "${repo_path}" "${target_path}"; then
            echo "${c_yellow}[SEVERED SYMLINK]${c_reset} ${c_cyan}${target_path}${c_reset} is a regular file (content identical to ${c_bold}${repo_display}${c_reset})"
          elif has_only_eof_newline_diff "${repo_path}" "${target_path}"; then
            echo "${c_yellow}[SEVERED SYMLINK]${c_reset} ${c_cyan}${target_path}${c_reset} is a regular file (differs only by trailing EOF newline from ${c_bold}${repo_display}${c_reset})"
          else
            echo "${c_red}[SEVERED SYMLINK + DIFF]${c_reset} ${c_cyan}${target_path}${c_reset} is a regular file and differs from ${c_bold}${repo_display}${c_reset}:"
            command diff -u ${diff_color_flags[@]+"${diff_color_flags[@]}"} "${repo_path}" "${target_path}" || true
          fi
          issues=$((issues + 1))
        fi
      fi
    done <<<"${check_entries}"
  fi

  local orphaned_out=""
  orphaned_out="$(list_orphaned_dangling_links "${packages_abs}" "${target_abs}" "$@")"
  if [ -n "${orphaned_out}" ]; then
    local dangling_link
    while IFS= read -r dangling_link; do
      [ -n "${dangling_link}" ] || continue
      echo "${c_red}[BROKEN SYMLINK]${c_reset} ${c_cyan}${dangling_link}${c_reset} -> $(readlink "${dangling_link}") (orphaned dangling symlink)"
      issues=$((issues + 1))
    done <<<"${orphaned_out}"
  fi

  if [ "${issues}" -eq 0 ]; then
    echo "${c_green}OK:${c_reset} All ${c_bold}${checked}${c_reset} managed link(s) across ($*) are intact and in sync."
    return 0
  fi

  echo "" >&2
  echo "${c_red}Found ${issues} issue(s).${c_reset} Run '${c_bold}make link${c_reset}' to heal and reconcile symlinks." >&2
  return 1
}

cmd_unlink() {
  local packages_abs="$1"
  local target_abs="$2"
  shift 2

  [ -d "${target_abs}" ] || return 0

  local unlink_entries=""
  unlink_entries="$(enumerate_packages_entries "${packages_abs}" "${target_abs}" "$@")"
  if [ -n "${unlink_entries}" ]; then
    local unlink_kind src_path dst_path
    while IFS=$'\t' read -r unlink_kind src_path dst_path; do
      [ -n "${unlink_kind}" ] || continue
      if [ -L "${dst_path}" ] && { [ "${dst_path}" -ef "${src_path}" ] || symlink_points_into_repo "${dst_path}"; }; then
        echo "Removing symlink: ${dst_path}"
        rm -f "${dst_path}"
        prune_empty_parents "$(dirname "${dst_path}")" "${target_abs}"
      fi
    done <<<"${unlink_entries}"
  fi

  if has_package_arg "wsl" "$@" && is_wsl && [ "${target_abs}" = "${HOME}" ] && [ -e /etc/wsl.conf ]; then
    sudo rm -fv /etc/wsl.conf
  fi
}

usage() {
  cat <<'EOF'
Usage: scripts/dotfiles.sh <command> [packages_dir] [target_dir] [package...]

Commands:
  link      Reconcile conflicts and create symlinks in target_dir
  check     Verify symlinks and show diffs without modifying files
  status    Alias for check
  unlink    Remove managed symlinks from target_dir
  help      Show this help message
EOF
}

main() {
  local action="${1:-help}"
  if [ "$#" -gt 0 ]; then
    shift
  fi

  case "${action}" in
  help | -h | --help)
    usage
    return 0
    ;;
  link | check | status | unlink) ;;
  *)
    echo "Unknown command: ${action}" >&2
    usage >&2
    return 1
    ;;
  esac

  local packages_dir="${1:-packages}"
  local target_dir="${2:-${HOME}}"
  if [ "$#" -ge 2 ]; then
    shift 2
  else
    shift "$#"
  fi

  local packages_abs
  packages_abs="$(resolve_physical_path "${REPOSITORY_ROOT}/${packages_dir}")"
  if [[ "${packages_dir}" == /* ]]; then
    packages_abs="$(resolve_physical_path "${packages_dir}")"
  fi

  local -a pkgs=()
  if [ "$#" -gt 0 ]; then
    pkgs=("$@")
    validate_packages "${packages_abs}" "${pkgs[@]}"
  else
    local pkgs_out=""
    pkgs_out="$(list_all_packages "${packages_abs}")"
    local p
    while IFS= read -r p; do
      [ -n "${p}" ] && pkgs+=("${p}")
    done <<<"${pkgs_out}"
  fi

  local target_abs
  if [ "${action}" = "link" ]; then
    mkdir -p "${target_dir}"
  fi
  target_abs="$(resolve_physical_path "${target_dir}")"

  case "${action}" in
  link)
    cmd_link "${packages_abs}" "${target_abs}" "${pkgs[@]}"
    ;;
  check | status)
    cmd_check "${packages_abs}" "${target_abs}" "${pkgs[@]}"
    ;;
  unlink)
    cmd_unlink "${packages_abs}" "${target_abs}" "${pkgs[@]}"
    ;;
  esac
}

main "$@"

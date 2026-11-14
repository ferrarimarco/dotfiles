#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

REPOSITORY_ROOT="$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"
DEFAULT_SUPER_LINTER_VERSION="$(
  awk '/super-linter\/super-linter@/ {
    if ($NF ~ /^v/) print $NF
    else { split($0, a, "@"); print a[2] }
  }' "${REPOSITORY_ROOT}/.github/workflows/main.yml"
)"
SUPER_LINTER_CONTAINER_URL="${SUPER_LINTER_CONTAINER_URL:-"ghcr.io/super-linter/super-linter:${SUPER_LINTER_CONTAINER_IMAGE_VERSION:-"${DEFAULT_SUPER_LINTER_VERSION}"}"}"

DOCKER_FLAGS=(
  --rm
  --volume "${REPOSITORY_ROOT}:/tmp/lint"
  --volume /etc/localtime:/etc/localtime:ro
  --workdir /tmp/lint
)

if [ -t 0 ]; then
  DOCKER_FLAGS+=(
    --interactive
    --tty
  )
fi

# A linked worktree keeps its Git metadata in the main repository: mount that
# directory at the same path, where the worktree's .git file points.
GIT_COMMON_DIR="$(git -C "${REPOSITORY_ROOT}" rev-parse --path-format=absolute --git-common-dir)"
if [ "${GIT_COMMON_DIR}" != "${REPOSITORY_ROOT}/.git" ]; then
  DOCKER_FLAGS+=(--volume "${GIT_COMMON_DIR}:${GIT_COMMON_DIR}")
fi

LANGUAGES_WITH_FIX_MODE=(
  "ANSIBLE"
  "BIOME_LINT"
  "CLANG_FORMAT"
  "CSHARP"
  "CSS"
  "CSS_PRETTIER"
  "DOTNET_SLN_FORMAT_ANALYZERS"
  "DOTNET_SLN_FORMAT_STYLE"
  "DOTNET_SLN_FORMAT_WHITESPACE"
  "EDITORCONFIG"
  "ENV"
  "GITHUB_ACTIONS_ZIZMOR"
  "GO_MODULES"
  "GO"
  "GOOGLE_JAVA_FORMAT"
  "GROOVY"
  "GRAPHQL_PRETTIER"
  "HTML_PRETTIER"
  "JAVASCRIPT_ES"
  "JAVASCRIPT_PRETTIER"
  "JSON"
  "JSON_PRETTIER"
  "JSONC"
  "JSONC_PRETTIER"
  "JSX"
  "JSX_PRETTIER"
  "KOTLIN"
  "MARKDOWN"
  "MARKDOWN_PRETTIER"
  "NATURAL_LANGUAGE"
  "POWERSHELL"
  "PROTOBUF"
  "PYTHON_BLACK"
  "PYTHON_ISORT"
  "PYTHON_RUFF"
  "PYTHON_RUFF_FORMAT"
  "RUBY"
  "RUST_2015"
  "RUST_2018"
  "RUST_2021"
  "RUST_2024"
  "RUST_CLIPPY"
  "SCALAFMT"
  "SHELL_SHFMT"
  "SNAKEMAKE_SNAKEFMT"
  "SPELL_CODESPELL"
  "SQLFLUFF"
  "TERRAFORM_FMT"
  "TSX"
  "TYPESCRIPT_ES"
  "TYPESCRIPT_PRETTIER"
  "VUE"
  "VUE_PRETTIER"
  "YAML_PRETTIER"
)

format_prettier() {
  if [ "$#" -eq 0 ]; then
    set -- .
  fi

  docker run \
    "${DOCKER_FLAGS[@]}" \
    --entrypoint prettier \
    --user "$(id -u):$(id -g)" \
    "${SUPER_LINTER_CONTAINER_URL}" \
    --ignore-unknown \
    --write \
    "$@"
}

format_shfmt() {
  if [ "$#" -eq 0 ]; then
    set -- .
  fi

  docker run \
    "${DOCKER_FLAGS[@]}" \
    --entrypoint /bin/bash \
    --user "$(id -u):$(id -g)" \
    "${SUPER_LINTER_CONTAINER_URL}" \
    -c 'shfmt --find=0 "$@" | xargs -0 --no-run-if-empty shfmt --write' \
    _ \
    "$@"
}

# Size ceilings for the agent configuration. The Agent Skills documentation
# sets the ones for skills: a SKILL.md body under 500 lines and 5k tokens, a
# description of at most 1,024 characters, and a table of contents in a
# reference file over 100 lines. The word ceiling stands in for the token one,
# which only a tokenizer can count. The ceiling for the global instructions is
# this repository's own: they load in every session, so it is set at their
# current size and an addition has to make room for itself.
AGENTS_FILE_MAX_WORDS=3300
SKILL_BODY_MAX_LINES=500
SKILL_BODY_MAX_WORDS=3500
SKILL_DESCRIPTION_MAX_CHARACTERS=1024
SKILL_REFERENCE_CONTENTS_MIN_LINES=100

check_ceiling() {
  local file="$1"
  local what="$2"
  local count="${3//[[:space:]]/}"
  local ceiling="$4"

  if ! [[ "${count}" =~ ^[0-9]+$ ]]; then
    echo "${file#"${REPOSITORY_ROOT}/"}: cannot count ${what}" >&2
    return 1
  fi

  if [ "${count}" -gt "${ceiling}" ]; then
    echo "${file#"${REPOSITORY_ROOT}/"}: ${what}: ${count}, ceiling: ${ceiling}" >&2
    return 1
  fi
}

lint_agent_config() {
  local failures=0
  local file body description

  file="${REPOSITORY_ROOT}/.agents/AGENTS.md"
  check_ceiling "${file}" "words" "$(wc -w <"${file}")" "${AGENTS_FILE_MAX_WORDS}" || failures=$((failures + 1))

  for file in "${REPOSITORY_ROOT}"/.agents/skills/*/SKILL.md; do
    [ -e "${file}" ] || continue

    body="$(awk 'delimiters >= 2 { print } /^---$/ { delimiters++ }' "${file}")"
    check_ceiling "${file}" "body lines" "$(wc -l <<<"${body}")" "${SKILL_BODY_MAX_LINES}" || failures=$((failures + 1))
    check_ceiling "${file}" "body words" "$(wc -w <<<"${body}")" "${SKILL_BODY_MAX_WORDS}" || failures=$((failures + 1))

    description="$(
      awk '
        /^---$/ { if (++delimiters == 2) exit; next }
        /^description:/ {
          in_description = 1
          sub(/^description:[ ]*([>|][-+0-9]*)?[ ]*/, "")
          if (length($0)) print
          next
        }
        in_description && /^[^ ]/ { in_description = 0 }
        in_description { print }
      ' "${file}" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//'
    )"
    if [ -z "${description}" ]; then
      echo "${file#"${REPOSITORY_ROOT}/"}: empty description" >&2
      failures=$((failures + 1))
    fi
    check_ceiling "${file}" "description characters" "${#description}" "${SKILL_DESCRIPTION_MAX_CHARACTERS}" || failures=$((failures + 1))
  done

  for file in "${REPOSITORY_ROOT}"/.agents/skills/*/references/*.md; do
    [ -e "${file}" ] || continue

    if [ "$(wc -l <"${file}")" -gt "${SKILL_REFERENCE_CONTENTS_MIN_LINES}" ] && ! grep -qx '## Contents' "${file}"; then
      echo "${file#"${REPOSITORY_ROOT}/"}: over ${SKILL_REFERENCE_CONTENTS_MIN_LINES} lines without a \"## Contents\" section" >&2
      failures=$((failures + 1))
    fi
  done

  [ "${failures}" -eq 0 ]
}

lint_codebase() {
  docker run \
    "${DOCKER_FLAGS[@]}" \
    --env CREATE_LOG_FILE="${CREATE_LOG_FILE:-"false"}" \
    --env MULTI_STATUS="false" \
    --env RUN_LOCAL="true" \
    --env SAVE_SUPER_LINTER_OUTPUT="${SAVE_SUPER_LINTER_OUTPUT:-"false"}" \
    --env-file "${REPOSITORY_ROOT}/.github/linters/super-linter.env" \
    "$@" \
    "${SUPER_LINTER_CONTAINER_URL}"
}

fix_codebase() {
  local -a fix_flags=()
  local language
  for language in "${LANGUAGES_WITH_FIX_MODE[@]}"; do
    fix_flags+=(--env "FIX_${language}=true")
  done

  local exit_code=0
  lint_codebase "${fix_flags[@]}" "$@" || exit_code=$?

  docker run \
    "${DOCKER_FLAGS[@]}" \
    --entrypoint find \
    "${SUPER_LINTER_CONTAINER_URL}" \
    /tmp/lint -user 0 -exec chown "$(id -u):$(id -g)" {} +

  return "${exit_code}"
}

usage() {
  cat <<'EOF'
Usage: scripts/lint.sh [command] [args...]

Commands:
  lint                   Run lint-agent-config and Super-Linter (default)
  lint-agent-config      Check the agent configuration size ceilings
  fix                    Run Super-Linter in fix mode on the codebase
  format [paths...]      Run prettier and shfmt on paths (default: .)
  format-prettier [...]  Run prettier on paths (default: .)
  format-shfmt [...]     Run shfmt on paths (default: .)
  help                   Show this help message
EOF
}

main() {
  local command="${1:-lint}"
  if [ "$#" -gt 0 ]; then
    shift
  fi

  case "${command}" in
  lint)
    local exit_code=0
    lint_agent_config || exit_code=$?
    lint_codebase "$@" || exit_code=$?
    return "${exit_code}"
    ;;
  lint-agent-config)
    lint_agent_config
    ;;
  fix)
    fix_codebase "$@"
    ;;
  format)
    format_prettier "$@"
    format_shfmt "$@"
    ;;
  format-prettier)
    format_prettier "$@"
    ;;
  format-shfmt)
    format_shfmt "$@"
    ;;
  help | -h | --help)
    usage
    ;;
  *)
    echo "Unknown command: ${command}" >&2
    usage >&2
    exit 1
    ;;
  esac
}

main "$@"

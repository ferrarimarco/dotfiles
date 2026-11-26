#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

DOWNLOADS_DIR_PATH="${HOME}/Downloads"
SCREENSHOTS_DIR_PATH="${DOWNLOADS_DIR_PATH}/screenshots"
export DOWNLOADS_DIR_PATH
export SCREENSHOTS_DIR_PATH

ask_for_sudo() {
  echo "Prompting for sudo password..."
  # sudo -v still asks for a password on macOS when passwordless sudo is enabled;
  # sudo true works on both Linux and macOS.
  if sudo true; then
    while true; do
      sudo -n true
      sleep 60
      kill -0 "$$" || exit
    done 2>/dev/null &
    echo "Sudo credentials updated."
  else
    echo "Obtaining sudo credentials failed."
    exit 1
  fi
}

get_user() {
  echo "Setting TARGET_USER. The order of preference is: USER (${USER-}), USERNAME (${USERNAME-}), LOGNAME (${LOGNAME-}), whoami ($(whoami))"
  TARGET_USER="${USER:-${USERNAME:-${LOGNAME:-$(whoami)}}}"
  export TARGET_USER
  echo "TARGET_USER set to: ${TARGET_USER}"

  if [ -z "${TARGET_USER}" ]; then
    echo "ERROR: The TARGET_USER variable is not set, or set to an empty string"
    exit 1
  fi
}

setup_user() {
  echo "Creating directories for ${TARGET_USER} in ${HOME}"
  mkdir -pv "${HOME}/.terraform.d"
  mkdir -pv "${HOME}/.terraform.d/plugin-cache"
  mkdir -pv "${HOME}/bin"
  mkdir -pv "${DOWNLOADS_DIR_PATH}"
  mkdir -pv "${SCREENSHOTS_DIR_PATH}"
  mkdir -pv "${HOME}/workspaces-work"
  mkdir -pv "${HOME}/workspaces"

  mkdir -pv "${GCLOUD_CONFIG_DIRECTORY}"
  mkdir -pv "${USER_CACHE_DIRECTORY}"

  touch "${HOME}/.gitconfig-work"
}

setup_shell() {
  echo "Setting up the shell..."

  clone_git_repository_if_not_cloned_already "$(dirname "${ZSH_THEME_PATH}")" "https://github.com/romkatv/powerlevel10k.git"

  local user_default_shell=""
  if is_macos; then
    user_default_shell="$(dscl . -read ~/ UserShell | sed 's/UserShell: //')"
  elif is_linux; then
    user_default_shell="$(awk -F: -v user="${TARGET_USER}" '$1 == user {print $NF}' /etc/passwd)"
    if [ -z "${user_default_shell}" ]; then
      user_default_shell="$(getent passwd "${TARGET_USER}" | awk -F: -v user="${TARGET_USER}" '$1 == user {print $NF}')"
    fi
  fi

  if [ -z "${DEFAULT_SHELL}" ]; then
    echo "ERROR: The DEFAULT_SHELL variable is not set, or set to an empty string"
    exit 1
  fi

  if [ -z "${user_default_shell}" ]; then
    echo "ERROR: The user_default_shell variable is not set, or set to an empty string"
    exit 1
  fi

  if [ "${user_default_shell}" != "${DEFAULT_SHELL}" ]; then
    echo "Changing default shell from ${user_default_shell} to ${DEFAULT_SHELL}"
    sudo chsh -s "${DEFAULT_SHELL}" "${TARGET_USER}"
  fi

  echo "The default shell for ${TARGET_USER} is set to ${DEFAULT_SHELL}"

  if [ -z "${USER_FONTS_DIRECTORY}" ]; then
    echo "ERROR: The USER_FONTS_DIRECTORY variable is not set, or set to an empty string"
    exit 1
  fi

  echo "Downloading fonts in ${USER_FONTS_DIRECTORY}"
  mkdir -pv "${USER_FONTS_DIRECTORY}"
  local font_name font_url_suffix
  for font_name in \
    "MesloLGS NF Regular.ttf" \
    "MesloLGS NF Bold.ttf" \
    "MesloLGS NF Italic.ttf" \
    "MesloLGS NF Bold Italic.ttf"; do
    if [ ! -e "${USER_FONTS_DIRECTORY}/${font_name}" ]; then
      font_url_suffix="${font_name// /%20}"
      curl -fsLo "${USER_FONTS_DIRECTORY}/${font_name}" "https://github.com/romkatv/powerlevel10k-media/raw/master/${font_url_suffix}"
    fi
  done

  if is_default_shell_zsh; then
    echo "Configuring ZSH"
    mkdir -pv "${ZSH_CACHE_DIR}"
  fi

  echo "Shell configuration completed."
}

resolve_repository_path() {
  local source_path="${BASH_SOURCE[0]}"
  local source_dir link_target
  source_dir="$(cd "$(dirname "${source_path}")" && pwd -P)" || return 1
  source_path="${source_dir}/$(basename "${source_path}")"
  while [ -L "${source_path}" ]; do
    link_target="$(readlink "${source_path}")" || return 1
    case "${link_target}" in
    /*) source_path="${link_target}" ;;
    *) source_path="$(dirname "${source_path}")/${link_target}" ;;
    esac
    source_dir="$(cd "$(dirname "${source_path}")" && pwd -P)" || return 1
    source_path="${source_dir}/$(basename "${source_path}")"
  done
  git -C "$(dirname "${source_path}")" rev-parse --show-toplevel || return 1
}

main() {
  get_user
  ask_for_sudo

  echo "Current working directory: $(pwd)"
  echo "Current home directory: ${HOME}"

  REPOSITORY_PATH="$(resolve_repository_path)"
  if [ -z "${REPOSITORY_PATH}" ]; then
    echo "ERROR: The REPOSITORY_PATH variable is empty or not set. Exiting..."
    exit 1
  fi
  echo "Path to the repository: ${REPOSITORY_PATH}"

  FUNCTIONS_FILE_ABSOLUTE_PATH="${REPOSITORY_PATH}/packages/shells/.shells/.all/functions.sh"
  DOCKERFUNCTIONS_PATH="${REPOSITORY_PATH}/packages/shells/.shells/.all/dockerfunctions.sh"
  export DOCKERFUNCTIONS_PATH

  if [ -f "${FUNCTIONS_FILE_ABSOLUTE_PATH}" ]; then
    # shellcheck source=/dev/null
    . "${FUNCTIONS_FILE_ABSOLUTE_PATH}"
  else
    echo "ERROR: Cannot find ${FUNCTIONS_FILE_ABSOLUTE_PATH}. Exiting..."
    exit 1
  fi

  ENVIRONMENT_FILE_ABSOLUTE_PATH="${REPOSITORY_PATH}/packages/shells/.shells/.all/environment.sh"
  source_file_if_available "${ENVIRONMENT_FILE_ABSOLUTE_PATH}" "ENVIRONMENT_FILE_ABSOLUTE_PATH"

  if is_linux || is_macos; then
    if is_debian; then
      "${REPOSITORY_PATH}/scripts/setup-debian.sh"
    elif is_macos; then
      "${REPOSITORY_PATH}/scripts/setup-macos.sh"
    fi

    source_file_if_available "${ENVIRONMENT_FILE_ABSOLUTE_PATH}" "ENVIRONMENT_FILE_ABSOLUTE_PATH"

    setup_shell
    setup_user
    if is_command_available "make"; then
      make -C "${REPOSITORY_PATH}" link
    else
      "${REPOSITORY_PATH}/scripts/dotfiles.sh" link
    fi
    install_vs_code_extensions
    update_dotfiles
    if is_command_available "make"; then
      make -C "${REPOSITORY_PATH}" check
    else
      "${REPOSITORY_PATH}/scripts/dotfiles.sh" check
    fi
  else
    echo "The current OS or distribution is not supported. Terminating..."
    exit 1
  fi
}

main "$@"

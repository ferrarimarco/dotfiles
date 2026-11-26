#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

REPOSITORY_ROOT="$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"
DOCKERFUNCTIONS_PATH="${REPOSITORY_ROOT}/packages/shells/.shells/.all/dockerfunctions.sh"
export DOCKERFUNCTIONS_PATH

# shellcheck source=/dev/null
. "${REPOSITORY_ROOT}/packages/shells/.shells/.all/functions.sh"
# shellcheck source=/dev/null
. "${REPOSITORY_ROOT}/packages/shells/.shells/.all/environment.sh"

TARGET_USER="${TARGET_USER:-${USER:-${USERNAME:-${LOGNAME:-$(whoami)}}}}"

is_apt_repo_available() {
  local apt_repository_url="$1"
  if [ -z "${apt_repository_url}" ]; then
    echo "ERROR: the apt_repository_url variable is not set, or set to an empty string"
    return 2
  fi
  if find /etc/apt/ -name '*.list' -exec grep -Fq "${apt_repository_url}" {} +; then
    echo "APT repository available: ${apt_repository_url}"
    return 0
  fi
  echo "APT repository not available: ${apt_repository_url}"
  return 1
}

add_apt_repo() {
  local apt_repository_key_url="$1"
  local apt_repository_key_file_name="$2"
  local apt_repository_url="$3"
  local apt_repository_file_name="$4"
  local apt_repository_channel="${5:-"$(lsb_release -cs) stable"}"
  local apt_repository_key_file_path="/etc/apt/trusted.gpg.d/${apt_repository_key_file_name}"

  echo "Adding APT repository: ${apt_repository_url}"

  curl -fsSL "${apt_repository_key_url}" | sudo gpg --dearmor -o "${apt_repository_key_file_path}"

  echo "deb [arch=$(dpkg --print-architecture) signed-by=${apt_repository_key_file_path}] ${apt_repository_url} ${apt_repository_channel}" |
    sudo tee "/etc/apt/sources.list.d/${apt_repository_file_name}" >/dev/null
}

setup_debian() {
  echo "Setting up a Debian or Debian-based system"

  DEBIAN_FRONTEND=noninteractive
  export DEBIAN_FRONTEND

  echo "Installing the minimal set of packages"
  sudo apt-get -qq update || true
  sudo apt-get -qqy install \
    apt-transport-https \
    apt-utils \
    ca-certificates \
    curl \
    dialog \
    dirmngr \
    git \
    gnupg2 \
    jq \
    locales \
    lsb-release \
    make \
    software-properties-common \
    --no-install-recommends

  echo "Ensuring the ${LANG} locale is available..."
  sudo locale-gen "${LANG}"
  sudo dpkg-reconfigure --frontend=noninteractive locales
  sudo update-locale LANG="${LANG}" LANGUAGE="${LANGUAGE}" LC_ALL="${LC_ALL}"

  # Don't install Chrome in Crostini (Chrome OS Linux environment) or if already installed
  if ! is_crostini && ! dpkg -s google-chrome-stable >/dev/null 2>&1; then
    echo "Installing Chrome browser..."

    echo "Downloading Chrome package..."
    local temp_directory chrome_archive_name chrome_archive_path
    temp_directory="$(mktemp -d)"
    chrome_archive_name="google-chrome-stable_current_amd64.deb"
    chrome_archive_path="${temp_directory}/${chrome_archive_name}"
    curl -fsLo "${chrome_archive_path}" "https://dl.google.com/linux/direct/${chrome_archive_name}"

    echo "Making the temporary directory world-accessible..."
    chmod -Rv 777 "${temp_directory}"

    echo "Installing Chrome package..."
    sudo apt-get -qqy install "${chrome_archive_path}"

    echo "Removing Chrome package..."
    rm -f "${chrome_archive_path}"
    rmdir "${temp_directory}"

    echo "Installing missing dependencies..."
    sudo apt-get -fqq install
  fi

  local distribution distribution_codename
  distribution="$(lsb_release -ds)"
  distribution_codename="$(lsb_release -cs)"
  echo "Configuring the distribution: ${distribution}, codename: ${distribution_codename}..."

  local docker_apt_repository_url=""
  local docker_distribution=""

  if is_official_debian || is_ubuntu; then
    docker_distribution="debian"

    echo "Enabling main repository"
    sudo add-apt-repository --yes main

    if is_ubuntu; then
      echo "Enabling universe, multiverse, and restricted repositories"
      sudo add-apt-repository --yes universe
      sudo add-apt-repository --yes multiverse
      sudo add-apt-repository --yes restricted
      docker_distribution="ubuntu"
    fi

    docker_apt_repository_url="https://download.docker.com/linux/${docker_distribution}"
    if ! is_apt_repo_available "${docker_apt_repository_url}"; then
      add_apt_repo \
        "${docker_apt_repository_url}/gpg" \
        "docker.gpg" \
        "${docker_apt_repository_url}" \
        "docker.list"
    fi

    local vs_code_apt_repository_url="https://packages.microsoft.com/repos/code"
    if ! is_apt_repo_available "${vs_code_apt_repository_url}"; then
      add_apt_repo \
        "https://packages.microsoft.com/keys/microsoft.asc" \
        "packages.microsoft.gpg" \
        "${vs_code_apt_repository_url}" \
        "vscode.list" \
        "stable main"
    fi
  elif is_debian && ! is_official_debian; then
    echo "This is a non-official Debian distribution."
  else
    echo "WARNING: distribution ${distribution} is not supported. Skipping distribution-specific configuration..."
  fi

  clone_git_repository_if_not_cloned_already "$(dirname "${ZSH_AUTOSUGGESTIONS_CONFIGURATION_PATH}")" "https://github.com/zsh-users/zsh-autosuggestions.git"
  clone_git_repository_if_not_cloned_already "$(dirname "${ZSH_COMPLETIONS_PATH}")" "https://github.com/zsh-users/zsh-completions.git"

  sudo apt-get -qq update

  sudo DEBIAN_FRONTEND=noninteractive apt-get -qqy install \
    bash-completion \
    bridge-utils \
    bzip2 \
    coreutils \
    dnsutils \
    file \
    findutils \
    grep \
    gzip \
    hostname \
    jq \
    less \
    locales \
    lsof \
    make \
    mount \
    nano \
    net-tools \
    python3-pip \
    python3-venv \
    tree \
    unzip \
    xclip \
    xz-utils \
    zip \
    zsh \
    zsh-syntax-highlighting \
    --no-install-recommends

  if is_official_debian || is_ubuntu; then
    sudo DEBIAN_FRONTEND=noninteractive apt-get -qqy install \
      code
  fi

  if is_codespaces; then
    # Workaround for https://github.com/microsoft/WSL/issues/2775
    sudo DEBIAN_FRONTEND=noninteractive apt-get -qqy remove \
      azure-cli
  fi

  echo "Installing packages from the additional APT repositories..."
  if is_apt_repo_available "docker"; then
    echo "Installing Docker..."
    sudo DEBIAN_FRONTEND=noninteractive apt-get -qqy install \
      containerd.io \
      docker-ce \
      docker-ce-cli

    if is_official_debian || is_ubuntu; then
      sudo DEBIAN_FRONTEND=noninteractive apt-get -qqy install \
        docker-buildx-plugin \
        docker-compose-plugin
    else
      echo "Setting Docker Buildx as the default builder using the legacy installation method..."
      sudo docker buildx install

      echo "Install Docker Compose using the legacy installation method"
      sudo DEBIAN_FRONTEND=noninteractive apt-get -qqy install \
        docker-compose
    fi

    local docker_group_name="docker"
    echo "Creating the ${docker_group_name} group for Docker"
    getent group "${docker_group_name}" >/dev/null 2>&1 || sudo groupadd "${docker_group_name}"
    echo "Adding ${TARGET_USER} user to the ${docker_group_name} group"
    sudo gpasswd -a "${TARGET_USER}" "${docker_group_name}"
  else
    echo "WARNING: Skipping Docker installation because its APT repository is not available"
  fi

  sudo apt-get -qqy autoremove
  sudo apt-get -qqy autoclean
  sudo apt-get -qqy clean

  if [ -z "${TARGET_USER}" ]; then
    echo "ERROR: The TARGET_USER variable is not set, or set to an empty string"
    exit 1
  fi

  echo "Adding ${TARGET_USER} user to the sudoers group"
  sudo gpasswd -a "${TARGET_USER}" sudo
}

# Crostini has no graphical session target, so Debian's static
# ssh-agent.service never starts and terminals get no agent. Pull the unit
# into the user session so the host provides an agent at container start, and
# the shells pick it up from the systemd user manager environment.
setup_crostini_ssh_agent() {
  local ssh_agent_unit_name="ssh-agent.service"
  if ! systemctl --user show -p Wants --value default.target | tr ' ' '\n' | grep -x "${ssh_agent_unit_name}" >/dev/null; then
    echo "Adding ${ssh_agent_unit_name} to the user session"
    systemctl --user add-wants default.target "${ssh_agent_unit_name}"
  fi
  if ! systemctl --user is-active --quiet "${ssh_agent_unit_name}"; then
    echo "Starting ${ssh_agent_unit_name}"
    systemctl --user start "${ssh_agent_unit_name}"
  fi
  # The unit's launcher exits 0 without starting an agent when its
  # preconditions fail (no Xsession.options, SSH_AUTH_SOCK already in the user
  # manager environment), so check the result instead of the start command.
  if ! systemctl --user is-active --quiet "${ssh_agent_unit_name}"; then
    echo "ERROR: ${ssh_agent_unit_name} is not running after starting it:"
    systemctl --user status --no-pager "${ssh_agent_unit_name}" || true
    return 1
  fi
}

main() {
  setup_debian
  if is_crostini; then
    setup_crostini_ssh_agent
  fi
}

main "$@"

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

SCREENSHOTS_DIR_PATH="${SCREENSHOTS_DIR_PATH:-"${HOME}/Downloads/screenshots"}"

install_brew() {
  if ! command -v brew >/dev/null 2>&1; then
    if ! xcode-select -p >/dev/null 2>&1; then
      echo "Installing Xcode CLI..."
      xcode-select --install
    else
      echo "Xcode is already installed"
    fi

    echo "Installing Homebrew to: ${HOMEBREW_PATH:-/opt/homebrew}"
    # Homebrew installation script asks for confirmation before running any action
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  else
    echo "Homebrew is already installed"
  fi
}

install_brew_formulae() {
  echo "Installing brew formulae..."

  if ! command -v brew >/dev/null 2>&1; then
    echo "ERROR: the brew command is not available. Exiting..."
    exit 1
  fi

  echo "Disabling homebrew usage analytics..."
  brew analytics off

  echo "Running brew cleanup..."
  brew cleanup

  echo "Installing brew formulae"
  local f
  for f in \
    jq \
    zsh-autosuggestions \
    zsh-completions \
    zsh-syntax-highlighting; do
    if ! brew list --versions "${f}" >/dev/null; then
      echo "Installing ${f}"
      if ! brew install "${f}"; then
        # If the installation failed, retry with verbose output enabled (useful for CI builds).
        brew install --verbose "${f}"
      fi
    else
      echo "${f} is already installed"
    fi
  done
}

setup_macos() {
  echo "Setting up macOS"

  echo "Configuring macOS UI/UX"
  sudo nvram SystemAudioVolume=%00

  echo "Configuring macOS App Store"
  sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate.plist AutomaticCheckEnabled -bool true
  sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate.plist ScheduleFrequency -int 1
  sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate.plist AutomaticDownload -int 1
  sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate.plist CriticalUpdateInstall -int 1
  sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate.plist ConfigDataInstall -int 1
  sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate.plist AutomaticallyInstallMacOSUpdates -int 1
  sudo defaults write /Library/Preferences/com.apple.commerce.plist AutoUpdate -bool true
  sudo defaults write /Library/Preferences/com.apple.commerce.plist AutoUpdateRestartRequired -bool true
  sudo softwareupdate --schedule ON

  echo "Configuring macOS Dock"
  defaults write com.apple.dock mineffect -string "scale"
  defaults write com.apple.dock minimize-to-application -bool true
  defaults write com.apple.Dock position-immutable -bool yes

  echo "Configuring macOS Terminal"
  defaults write com.apple.terminal StringEncodings -array 4
  defaults write com.googlecode.iterm2 PromptOnQuit -bool false
  defaults write com.googlecode.iterm2 AllowClipboardAccess -bool true
  # Default profile GUID in packages/iterm2/.config/iTerm2/DynamicProfiles/Default.json
  defaults write com.googlecode.iterm2 "Default Bookmark Guid" -string "7B9125E3-7A08-4616-9D5C-520A8AD73030"

  echo "Configuring macOS Trackpad"
  defaults write NSGlobalDomain com.apple.trackpad.forceClick -bool false
  defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking -bool true
  defaults -currentHost write NSGlobalDomain com.apple.mouse.tapBehavior -int 1
  defaults write NSGlobalDomain com.apple.mouse.tapBehavior -int 1

  defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool true

  echo "Configuring macOS menu bar"
  defaults write com.apple.systemuiserver menuExtras -array \
    "/System/Library/CoreServices/Menu Extras/AirPort.menu" \
    "/System/Library/CoreServices/Menu Extras/Bluetooth.menu" \
    "/System/Library/CoreServices/Menu Extras/Clock.menu" \
    "/System/Library/CoreServices/Menu Extras/Volume.menu"
  defaults write com.apple.menuextra.clock IsAnalog -bool false
  defaults write com.apple.menuextra.clock "DateFormat" "EEE d MMM HH:mm:ss"
  defaults write com.apple.menuextra.clock FlashDateSeparators -bool false
  defaults write com.apple.menuextra.clock ShowSeconds -bool true

  echo "Configuring Adobe stuff in macOS"
  killall AGSService ACCFinderSync "Core Sync" AdobeCRDaemon "Adobe Creative" AdobeIPCBroker node "Adobe Desktop Service" "Adobe Crash Reporter" CCXProcess CCLibrary || true

  local i
  for i in /Library/LaunchAgents/com.adobe* \
    "${HOME}"/Library/LaunchAgents/com.adobe* \
    /Library/LaunchDaemons/com.adobe* \
    /System/Library/LaunchAgents/com.adobe* \
    /System/Library/LaunchDaemons/com.adobe*; do
    [ -f "${i}" ] || continue
    launchctl unload -w "${i}" 2>/dev/null || true
    sudo chmod 000 "${i}"
  done

  if defaults read "com.apple.finder.SyncExtensions" 2>/dev/null; then
    defaults delete "com.apple.finder.SyncExtensions"
  fi

  sudo rm -rf "/Applications/Utilities/Adobe Sync/CoreSync/Core Sync.app"

  if is_ci; then
    # Workaround for https://github.com/actions/runner-images/issues/6817
    if is_command_available "2to3"; then
      rm -fv "$(command -v 2to3)"
    fi
  fi

  defaults write com.apple.finder AppleShowAllFiles TRUE
  defaults write NSGlobalDomain AppleShowAllExtensions -bool true
  defaults write com.apple.Displays-Settings.extension showListByDefault -bool true
  defaults write com.apple.screencapture location "${SCREENSHOTS_DIR_PATH}"

  echo "Killing and restarting affected apps"
  local app
  for app in "Activity Monitor" \
    "cfprefsd" \
    "Dock" \
    "Finder" \
    "SystemUIServer"; do
    killall "${app}" >/dev/null 2>&1 || true
  done
  echo "Done. Note that some of these changes require a logout/restart to take effect."
}

main() {
  setup_macos
  install_brew
  source_file_if_available "${REPOSITORY_ROOT}/packages/shells/.shells/.all/environment.sh" "ENVIRONMENT_FILE_ABSOLUTE_PATH"
  install_brew_formulae
}

main "$@"

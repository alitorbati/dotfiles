echo -e "\e[1mmacOS setup\e[0m"
echo "This script will:"
echo "  - Install Homebrew, plus any formulae and apps you choose"
echo "  - Change app and system preferences (Finder, Dock, Safari, menu bar and more)"
echo "  - Make zsh your default shell and load the iTerm2 preferences from this repo"
echo "  - Restart Finder, the Dock and the menu bar"
echo "Some steps may ask for your password."
printf "Continue? [y/N] "
read -r setup_choice
if [ "$setup_choice" != "y" ] && [ "$setup_choice" != "Y" ]; then
  unset setup_choice
  echo "Cancelled. Nothing was changed."
  return 0 2>/dev/null || exit 0
fi
unset setup_choice

# Full Disk Access: needed for the Safari and zoom prefs below. macOS never
# prompts for it and a script can't grant it, so check up front and send the
# user to the right settings page. These are only readable with Full Disk
# Access, so reading any of them is the test. (The system privacy database
# always exists; the per-user one doesn't on newer macOS, so don't use that.)
if ! head -c1 "/Library/Application Support/com.apple.TCC/TCC.db" >/dev/null 2>&1 &&
   ! ls "$HOME/Library/Safari" >/dev/null 2>&1 &&
   ! ls "$HOME/Library/Containers/com.apple.Safari" >/dev/null 2>&1; then
  echo -e "\n\e[33mYour terminal (${TERM_PROGRAM:-unknown app}) doesn't have Full Disk Access.\e[0m"
  echo "Without it, the Safari and screen zoom settings will be skipped."
  printf "Open settings and stop here, or continue without it? [o/c] "
  read -r fda_choice
  if [ "$fda_choice" != "c" ]; then
    open "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
    echo -e "\n1. Turn on your terminal app in the list (use + if it's missing)."
    echo "2. Choose \"Quit & Reopen\" when macOS asks."
    echo -e "3. Run this script again.\n"
    unset fda_choice
    return 0 2>/dev/null || exit 0
  fi
  unset fda_choice
fi


# ==========
echo -e "\n\e[1mApplications and tools\e[0m"
# ==========

# Read N keypresses silently into $REPLY (works in zsh and bash)
_checklist_key() {
  if [ -n "$ZSH_VERSION" ]; then read -rsk "$1"; else IFS= read -rsn "$1"; fi
}

# Interactive checklist: ↑/↓ (or j/k) to move, space to toggle, a = all, n = none, enter to submit.
# Usage: checklist [--off] "Title" item1 item2 ...
# Selected items end up in the CHECKLIST_SELECTED array. Everything starts checked,
# or unchecked with --off.
checklist() {
  [ -n "$ZSH_VERSION" ] && setopt localoptions ksharrays
  local initial=1
  [ "$1" = "--off" ] && { initial=0; shift; }
  local title="$1"; shift
  local -a items checked
  items=("$@")
  local count=${#items[@]} cursor=0 i box pointer
  for ((i = 0; i < count; i++)); do checked[i]=$initial; done

  # Only prompt when attached to a terminal; otherwise keep the defaults
  if [ -t 0 ]; then
    printf '\n%b \e[2m(↑/↓ move · space toggle · a all · n none · enter submit)\e[0m\n' "$title"
    while true; do
      for ((i = 0; i < count; i++)); do
        box="[ ]"; pointer=" "
        (( checked[i] )) && box="[\e[32mx\e[0m]"
        (( i == cursor )) && pointer="\e[36m❯\e[0m"
        printf '\e[2K %b %b %s\n' "$pointer" "$box" "${items[i]}"
      done

      _checklist_key 1
      case "$REPLY" in
        $'\e')
          _checklist_key 2
          case "$REPLY" in
            '[A') cursor=$(( (cursor - 1 + count) % count )) ;;
            '[B') cursor=$(( (cursor + 1) % count )) ;;
          esac ;;
        k) cursor=$(( (cursor - 1 + count) % count )) ;;
        j) cursor=$(( (cursor + 1) % count )) ;;
        ' ') checked[cursor]=$(( 1 - checked[cursor] )) ;;
        a) for ((i = 0; i < count; i++)); do checked[i]=1; done ;;
        n) for ((i = 0; i < count; i++)); do checked[i]=0; done ;;
        ''|$'\n'|$'\r') break ;;
      esac

      # Move back up to redraw the list in place
      printf '\e[%dA' "$count"
    done
  fi

  CHECKLIST_SELECTED=()
  for ((i = 0; i < count; i++)); do
    (( checked[i] )) && CHECKLIST_SELECTED+=("${items[i]}")
  done
  return 0
}

# Pick formulae and applications up front so the rest can run unattended
checklist --off "Formulae to install" \
  git \
  gh \
  node \
  awscli
formulae=("${CHECKLIST_SELECTED[@]}")

checklist --off "Applications to install" \
  1password \
  anomaly-hex \
  claude-code \
  docker \
  google-chrome \
  iterm2 \
  numi \
  slack \
  the-unarchiver \
  zoom
casks=("${CHECKLIST_SELECTED[@]}")

# Homebrew: install brew if it's missing, then update it
if ! command -v brew >/dev/null 2>&1; then
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  # A fresh install isn't on the PATH yet: /opt/homebrew on Apple Silicon, /usr/local on Intel
  if [ -x /opt/homebrew/bin/brew ]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  elif [ -x /usr/local/bin/brew ]; then
    eval "$(/usr/local/bin/brew shellenv)"
  fi
fi
brew update

# Install selected formulae
[ ${#formulae[@]} -gt 0 ] && brew install "${formulae[@]}"

# Install selected applications
[ ${#casks[@]} -gt 0 ] && brew install --cask "${casks[@]}"

unset -f checklist _checklist_key
unset CHECKLIST_SELECTED formulae casks

# Remove outdated versions from the cellar
brew cleanup
echo -e "\e[32mDone.\e[0m"


# ==========
echo -e "\n\e[1mApplication preferences\e[0m"
# ==========

# Enable the Develop menu and the Web Inspector in Safari
# Safari's prefs live in a sandboxed container that only a terminal with
# Full Disk Access can write to, so check first instead of erroring out
if defaults write com.apple.Safari IncludeDevelopMenu -bool true 2>/dev/null; then
  defaults write com.apple.Safari WebKitDeveloperExtrasEnabledPreferenceKey -bool true
  defaults write com.apple.Safari com.apple.Safari.ContentPageGroupIdentifier.WebKit2DeveloperExtrasEnabled -bool true
else
  # Not sandboxed: still turns on the Develop menu without Full Disk Access
  defaults write com.apple.Safari.SandboxBroker ShowDevelopMenu -bool true
  echo -e "\e[33mSkipped Safari Web Inspector preferences: your terminal needs Full Disk Access.\e[0m"
  echo "Turn it on in System Settings → Privacy & Security → Full Disk Access, then run this script again."
fi

# Prevent Photos from opening automatically when devices are plugged in
defaults -currentHost write com.apple.ImageCapture disableHotPlug -bool true

# Disable the all too sensitive backswipe on trackpads
defaults write com.google.Chrome AppleEnableSwipeNavigateWithScrolls -bool false
defaults write com.google.Chrome.canary AppleEnableSwipeNavigateWithScrolls -bool false
echo -e "\e[32mDone.\e[0m"


# ==========
echo -e "\n\e[1mSystem preferences\e[0m"
# ==========

# Close System Settings, to prevent it from overriding
# settings we’re about to change
osascript -e 'tell application "System Settings" to quit'

# Expand save panel by default
defaults write NSGlobalDomain NSNavPanelExpandedStateForSaveMode -bool true
defaults write NSGlobalDomain NSNavPanelExpandedStateForSaveMode2 -bool true

# Save to disk (not to iCloud) by default
defaults write NSGlobalDomain NSDocumentSaveNewDocumentsToCloud -bool false

# Automatically quit printer app once the print jobs complete
defaults write com.apple.print.PrintingPrefs "Quit When Finished" -bool true

# Disable automatic capitalization
defaults write NSGlobalDomain NSAutomaticCapitalizationEnabled -bool false

# Disable smart dashes
defaults write NSGlobalDomain NSAutomaticDashSubstitutionEnabled -bool false

# Disable automatic period substitution
defaults write NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled -bool false

# Disable smart quotes
defaults write NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled -bool false

# Disable auto-correct
defaults write NSGlobalDomain NSAutomaticSpellingCorrectionEnabled -bool false

# Trackpad/Mouse: set tracking speed
defaults write -g com.apple.mouse.scaling 3
defaults write -g com.apple.trackpad.scaling 3

# Trackpad/Mouse: enable tap to click for this user and for the login screen
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking -bool true
defaults write com.apple.AppleMultitouchTrackpad Clicking -bool true
defaults -currentHost write NSGlobalDomain com.apple.mouse.tapBehavior -int 1
defaults write NSGlobalDomain com.apple.mouse.tapBehavior -int 1

# Enable full keyboard access for all controls
# (e.g. enable Tab in modal dialogs)
defaults write NSGlobalDomain AppleKeyboardUIMode -int 3

# Use scroll gesture with the Ctrl (^) modifier key to zoom. While zoomed in,
# the screen moves continuously with the pointer and follows keyboard focus.
# (closeViewPanningMode: 0 = continuously with pointer, 1 = only when the
# pointer reaches an edge, 2 = keep the pointer at or near the center)
# No sudo: that would change root's prefs, not yours. These prefs are
# protected, so like Safari they need Full Disk Access.
if defaults write com.apple.universalaccess closeViewScrollWheelToggle -bool true 2>/dev/null; then
  defaults write com.apple.universalaccess HIDScrollZoomModifierMask -int 262144
  defaults write com.apple.universalaccess closeViewZoomFollowsFocus -bool true
  defaults write com.apple.universalaccess closeViewPanningMode -int 0
else
  echo -e "\e[33mSkipped screen zoom preferences: your terminal needs Full Disk Access.\e[0m"
  echo "Turn it on in System Settings → Privacy & Security → Full Disk Access, then run this script again."
fi

# Disable press-and-hold for keys in favor of key repeat
defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false

# Set a blazingly fast keyboard repeat rate
defaults write NSGlobalDomain KeyRepeat -int 1
defaults write NSGlobalDomain InitialKeyRepeat -int 15

# Disable the warning when changing a file extension
defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false

# Finder: hide filename extensions (e.g. no .app after app names)
defaults write NSGlobalDomain AppleShowAllExtensions -bool false

# Avoid creating .DS_Store files on network, USB volumes
defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true

# Finder icon view settings, edited straight in Finder's plist.
# On a fresh Mac these keys may not exist yet, so add them when "Set" fails.
_finder_plist() {  # _finder_plist :Path:To:key type value
  /usr/libexec/PlistBuddy -c "Set $1 $3" "$HOME/Library/Preferences/com.apple.finder.plist" 2>/dev/null ||
    /usr/libexec/PlistBuddy -c "Add $1 $2 $3" "$HOME/Library/Preferences/com.apple.finder.plist" >/dev/null 2>&1
}
for view in DesktopViewSettings FK_StandardViewSettings StandardViewSettings; do
  # Make sure the parent dictionaries exist (no-op if they already do)
  /usr/libexec/PlistBuddy -c "Add :$view dict" "$HOME/Library/Preferences/com.apple.finder.plist" >/dev/null 2>&1
  /usr/libexec/PlistBuddy -c "Add :$view:IconViewSettings dict" "$HOME/Library/Preferences/com.apple.finder.plist" >/dev/null 2>&1
  # Enable snap-to-grid for icons on the desktop and in other icon views
  _finder_plist ":$view:IconViewSettings:arrangeBy" string grid
  # Increase grid spacing for icons on the desktop and in other icon views
  _finder_plist ":$view:IconViewSettings:gridSpacing" real 100
done
# Show item info to the right of the icons on the desktop
_finder_plist ":DesktopViewSettings:IconViewSettings:labelOnBottom" bool false
unset -f _finder_plist
unset view

# Finder window default view style
# Icon View   : `icnv`
# List View   : `Nlsv`
# Column View : `clmv`
# Cover Flow  : `Flwv`
defaults write com.apple.finder FXPreferredViewStyle clmv

# Finder window default folder path
# Computer     : `PfCm`
# Volume       : `PfVo`
# $HOME        : `PfHm`
# Desktop      : `PfDe`
# Documents    : `PfDo`
# All My Files : `PfAF`
# Other…       : `PfLo`
defaults write com.apple.finder NewWindowTarget -string 'PfHm'

# Hide external disks on the desktop
defaults write com.apple.finder "ShowExternalHardDrivesOnDesktop" -bool false

# Disable the warning before emptying the Trash
defaults write com.apple.finder WarnOnEmptyTrash -bool false

# Set the icon size of Dock items to x pixels
defaults write com.apple.dock tilesize -int 40

# Change minimize/maximize window effect
defaults write com.apple.dock mineffect -string "scale"

# Automatically hide and show the Dock
defaults write com.apple.dock autohide -bool true

# Don’t show recent applications in Dock
defaults write com.apple.dock show-recents -bool false

# Set hover-to-show delay to 0
defaults write com.apple.dock "autohide-delay" -int 0

# Speed up dock-show animation
defaults write com.apple.dock "autohide-time-modifier" -float 0.4

# Hot corners
# Possible values:
#  0: no-op
#  2: Mission Control
#  3: Show application windows
#  4: Desktop
#  5: Start screen saver
#  6: Disable screen saver
# 10: Put display to sleep
# 12: Notification Center
# 13: Lock Screen
# 14: Quick Note
# Top left screen corner → Put display to sleep
defaults write com.apple.dock wvous-tl-corner -int 10
defaults write com.apple.dock wvous-tl-modifier -int 0
# Top right screen corner → Disable screen saver
defaults write com.apple.dock wvous-tr-corner -int 6
defaults write com.apple.dock wvous-tr-modifier -int 0
# Bottom left screen corner → no-op
defaults write com.apple.dock wvous-bl-corner -int 0
defaults write com.apple.dock wvous-bl-modifier -int 0
# Bottom right screen corner → no-op
defaults write com.apple.dock wvous-br-corner -int 0
defaults write com.apple.dock wvous-br-modifier -int 0

# Menu bar clock: date and time without AM/PM, like "Dec 7  9:41"
# (ShowDate: 0 = when space allows, 1 = always, 2 = never)
defaults write com.apple.menuextra.clock ShowAMPM -bool false
defaults write com.apple.menuextra.clock ShowDayOfWeek -bool false
defaults write com.apple.menuextra.clock ShowDate -int 1

# Show battery percentage in menu bar
defaults -currentHost write com.apple.controlcenter BatteryShowPercentage -bool true

# Turn on dark mode
osascript -l JavaScript -e "Application('System Events').appearancePreferences.darkMode = true" >/dev/null

# Disable user interface sound effects
defaults write com.apple.systemsound "com.apple.sound.uiaudio.enabled" -int 0
echo -e "\e[32mDone.\e[0m"


# ==========
echo -e "\n\e[1mTerminal setup\e[0m"
# ==========

# use zsh as default shell if it's not already
[ "$SHELL" != "/bin/zsh" ] && chsh -s $(which zsh)

# Snazzy theme
# https://github.com/sindresorhus/terminal-snazzy
# curl -sL --remote-name https://github.com/sindresorhus/terminal-snazzy/raw/main/Snazzy.terminal
# open Snazzy.terminal
# osascript -e 'tell application "Terminal" to set default settings to settings set "Snazzy"'
# rm Snazzy.terminal

# Custom iTerm2 preferences are already in the root directory and include Snazzy theme
# http://stratus3d.com/blog/2015/02/28/sync-iterm2-profile-with-dotfiles-repository/
# Specify the preferences directory
defaults write com.googlecode.iterm2.plist PrefsCustomFolder -string "https://raw.githubusercontent.com/alitorbati/dotfiles/main/iterm2.plist"
# Tell iTerm2 to use the custom preferences in the directory
defaults write com.googlecode.iterm2.plist LoadPrefsFromCustomFolder -bool true

# Restart the menu bar, Finder and Dock so these changes take effect
killall SystemUIServer Finder Dock 2>/dev/null
echo -e "\e[32mDone.\e[0m"


# ==========
# \e[32m means green, \e[0m means reset color
echo -e "\n\e[32mAll done.\e[0m Restart your Mac so every change takes effect.\n"
# ==========

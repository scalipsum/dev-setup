#!/usr/bin/env bash
# Fresh-Mac dev setup. Re-runnable: each step skips what is already done.
# Prereqs (need sudo, run once by hand):
#   sudo xcodebuild -license accept
#   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
set -o pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m!! %s\033[0m\n' "$*"; }

# ---------------------------------------------------------------- Homebrew
step "Homebrew"
eval "$(/opt/homebrew/bin/brew shellenv)" || { warn "Homebrew missing: install it first"; exit 1; }
grep -q 'brew shellenv' ~/.zprofile 2>/dev/null || echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> ~/.zprofile

# VS Code is installed from its .dmg (not Homebrew); the VS Code step below only applies settings + extensions
brew bundle --file="$DIR/Brewfile" || warn "Some Brewfile entries failed; see above"

# ---------------------------------------------------------------- oh-my-zsh
step "oh-my-zsh + plugins"
if [ ! -d ~/.oh-my-zsh ]; then
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
fi
ZC=~/.oh-my-zsh/custom/plugins
[ -d $ZC/zsh-autosuggestions ]      || git clone --depth 1 https://github.com/zsh-users/zsh-autosuggestions $ZC/zsh-autosuggestions
[ -d $ZC/fast-syntax-highlighting ] || git clone --depth 1 https://github.com/zdharma-continuum/fast-syntax-highlighting $ZC/fast-syntax-highlighting
[ -d $ZC/zsh-completions ]          || git clone --depth 1 https://github.com/zsh-users/zsh-completions $ZC/zsh-completions

if [ "$(readlink ~/.zshrc)" != "$DIR/zsh/.zshrc" ]; then
  [ -f ~/.zshrc ] && mv ~/.zshrc ~/.zshrc.pre-dev-setup
  ln -s "$DIR/zsh/.zshrc" ~/.zshrc
fi
touch ~/.secrets && chmod 600 ~/.secrets

# ---------------------------------------------------------------- Node
step "Node (nvm) + global CLIs"
export NVM_DIR="$HOME/.nvm"; mkdir -p "$NVM_DIR"
. /opt/homebrew/opt/nvm/nvm.sh
nvm install 20 && nvm install 24 && nvm install 22 && nvm alias default 22 && nvm use default
npm install -g yarn pnpm eas-cli vercel
NODE_BIN="$(command -v node)"
# Point Xcode builds of the Expo/RN apps at the new node
for f in ~/untklabs/*/ios/.xcode.env.local ~/personal/*/ios/.xcode.env.local; do
  [ -f "$f" ] && echo "export NODE_BINARY=$NODE_BIN" > "$f"
done

# ---------------------------------------------------------------- Python
step "Python 3 + Python 2 (pyenv)"
export PYENV_ROOT="$HOME/.pyenv"; eval "$(pyenv init - bash)"
PY3=$(pyenv install --list | grep -E '^\s*3\.13\.[0-9]+$' | tail -1 | tr -d ' ')
pyenv install -s "$PY3"
pyenv install -s 2.7.18 || warn "Python 2.7.18 build failed"
if [ -d "$PYENV_ROOT/versions/2.7.18" ]; then pyenv global "$PY3" 2.7.18; else pyenv global "$PY3"; fi

# ---------------------------------------------------------------- Fonts
step "Personal fonts"
mkdir -p ~/Library/Fonts
find "$DIR/fonts" -type f \( -name '*.ttf' -o -name '*.otf' \) -exec cp -n {} ~/Library/Fonts/ \;

# ---------------------------------------------------------------- VS Code
step "VS Code settings, keybindings, MCP + extensions"
# Config files are symlinked, so edits made in VS Code land in this repo
VSU=~/Library/Application\ Support/Code/User; mkdir -p "$VSU"
for f in settings.json keybindings.json mcp.json; do
  if [ "$(readlink "$VSU/$f")" != "$DIR/vscode/$f" ]; then
    [ -e "$VSU/$f" ] && mv "$VSU/$f" "$VSU/$f.pre-dev-setup"
    ln -s "$DIR/vscode/$f" "$VSU/$f"
  fi
done
defaults write com.microsoft.VSCode ApplePressAndHoldEnabled -bool false  # key repeat for Vim
CODE="/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"
grep -o 'install-extension [^ ]*' "$DIR/vscode/extensions.txt" | awk '{print $2}' | while read -r ext; do
  "$CODE" --install-extension "$ext" >/dev/null 2>&1 && echo "  ok $ext" || warn "  failed $ext"
done

# ---------------------------------------------------------------- iTerm2
step "iTerm2 Tokyo Night profile"
DP=~/Library/Application\ Support/iTerm2/DynamicProfiles; mkdir -p "$DP"
GUID=$(jq -r '.Guid' "$DIR/iterm/NvimTokyoNightProfile.json")
jq --arg home "$HOME" '{Profiles: [ . + {"Name": "Tokyo Night", "Working Directory": $home} ]}' \
  "$DIR/iterm/NvimTokyoNightProfile.json" > "$DP/tokyo-night.json"
defaults write com.googlecode.iterm2 "Default Bookmark Guid" -string "$GUID"

# ---------------------------------------------------------------- iOS simulator
step "iOS simulator runtime"
# Homebrew's installer points xcode-select at the Command Line Tools; iOS builds need full Xcode
if [ "$(xcode-select -p)" != "/Applications/Xcode.app/Contents/Developer" ]; then
  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer && sudo xcodebuild -runFirstLaunch
fi
if ! xcrun simctl list runtimes 2>/dev/null | grep -q '^iOS'; then
  xcodebuild -downloadPlatform iOS || warn "iOS runtime download failed; get it from Xcode > Settings > Components"
fi

step "Done. Open a new iTerm window to load the new shell."

# dotfiles

## About

The `.*` files are downloaded to the home directory and overwrite any existing files with the same names. `macos.sh` installs apps and configures macOS, then is deleted.

## Installation

### Option 1: Run immediately

```sh
cd; curl -#L https://github.com/alitorbati/dotfiles/tarball/main | tar -xzv --strip-components 1 --exclude={'README.md','install.sh','iterm2.plist'}; source macos.sh; rm macos.sh;
```

Afterward, use the `dotfiles` alias to run the same command again.

### Option 2: Clone, modify, and run

1. `git clone https://github.com/alitorbati/dotfiles.git ~/dotfiles`
2. `cd ~/dotfiles`
3. Modify files as needed
4. `source macos.sh`

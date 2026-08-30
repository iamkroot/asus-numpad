# Asus Touchpad Numpad Driver (Rust) - justfile
# Run `just --list` (or just `just`) to see all available recipes.

binary := "asus-numpad"
target_dir := "target/release"
bin_src := target_dir + "/" + binary
install_path := "/usr/local/bin"
config_dir := "/etc/xdg"
config_file := "asus_numpad.toml"
service_file := "asus-numpad.service"
service_src := "tools/" + service_file
service_path := "/etc/systemd/system"
modules_load_file := "/etc/modules-load.d/asus-numpad.conf"
repo := "iamkroot/asus-numpad"
release_url := "https://github.com/" + repo + "/releases/latest/download/" + binary

# List all available recipes
default:
    @just --list

# Build the release binary
build:
    @echo "Building {{binary}}..."
    cargo build --release
    @echo "✓ Build complete"

# Install libevdev build dependencies
deps:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "Installing dependencies..."
    if command -v apt >/dev/null 2>&1; then
        echo "Detected apt (Debian/Ubuntu)"
        sudo apt update && sudo apt install -y libevdev-dev pkg-config
    elif command -v pacman >/dev/null 2>&1; then
        echo "Detected pacman (Arch)"
        sudo pacman -S --noconfirm libevdev pkgconf
    elif command -v dnf >/dev/null 2>&1; then
        echo "Detected dnf (Fedora)"
        sudo dnf install -y libevdev-devel pkgconf-pkg-config
    elif command -v zypper >/dev/null 2>&1; then
        echo "Detected zypper (openSUSE)"
        sudo zypper install -y libevdev-devel pkg-config
    else
        echo "⚠ Unknown package manager. Please install libevdev (dev headers) manually"
        exit 1
    fi
    echo "✓ Dependencies installed"

# Build from source, then install binary, service and modules (requires sudo)
install: build
    @just do-install {{bin_src}}

# Download latest prebuilt binary from GitHub Releases and install it (requires sudo)
install-release:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "Downloading latest release binary from {{release_url}}..."
    mkdir -p {{target_dir}}
    if command -v curl >/dev/null 2>&1; then
        curl -fL -o {{target_dir}}/{{binary}} {{release_url}} || { echo "⚠ Download failed"; exit 1; }
    elif command -v wget >/dev/null 2>&1; then
        wget -O {{target_dir}}/{{binary}} {{release_url}} || { echo "⚠ Download failed"; exit 1; }
    else
        echo "⚠ Need curl or wget to download the release binary"
        exit 1
    fi
    chmod +x {{target_dir}}/{{binary}}
    echo "✓ Downloaded {{binary}}"
    just do-install {{target_dir}}/{{binary}}

# Internal: install binary, service and modules-load config (requires sudo)
do-install bin_src:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "Installing {{binary}}..."
    if [ "$(id -u)" -ne 0 ]; then
        echo "⚠ Installation requires root privileges"
        echo "Please run with sudo"
        exit 1
    fi
    echo "→ Loading i2c-dev and uinput modules..."
    modprobe i2c-dev || { echo "⚠ Failed to load i2c-dev module"; exit 1; }
    modprobe uinput || { echo "⚠ Failed to load uinput module"; exit 1; }
    echo "→ Installing binary to {{install_path}}..."
    install -m 755 {{bin_src}} {{install_path}}/
    if [ -f {{config_dir}}/{{config_file}} ]; then
        echo "⚠ {{config_dir}}/{{config_file}} already exists. Not touching it."
    else
        echo "⚠ No config found at {{config_dir}}/{{config_file}}."
        echo "  Create it and set at least 'layout = \"LAYOUT\"'. See README for details."
    fi
    just install-service
    echo "→ Configuring i2c-dev and uinput to load at boot..."
    printf 'i2c-dev\nuinput\n' > {{modules_load_file}}
    echo "→ Reloading systemd..."
    systemctl daemon-reload
    echo "→ Enabling service..."
    systemctl enable {{binary}}
    echo "→ Starting service..."
    systemctl restart {{binary}}
    echo "✓ Installation complete!"
    echo ""
    echo "Usage: Tap top-right corner to toggle numpad"
    echo "Logs:  journalctl -fu {{binary}}"

# Install the systemd service file
install-service:
    @echo "→ Installing systemd service..."
    install -m 644 {{service_src}} {{service_path}}/

# Remove all installed files (requires sudo)
uninstall:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "Uninstalling {{binary}}..."
    if [ "$(id -u)" -ne 0 ]; then
        echo "⚠ Uninstallation requires root privileges"
        echo "Please run: sudo just uninstall"
        exit 1
    fi
    echo "→ Stopping and disabling service..."
    systemctl disable --now {{binary}} 2>/dev/null || true
    echo "→ Removing service file..."
    rm -f {{service_path}}/{{service_file}}
    echo "→ Removing binary..."
    rm -f {{install_path}}/{{binary}}
    echo "→ Removing i2c-dev/uinput module config..."
    rm -f {{modules_load_file}}
    echo "→ Reloading systemd..."
    systemctl daemon-reload
    echo "ℹ Config at {{config_dir}}/{{config_file}} was left untouched. Remove it manually if desired."
    echo "✓ Uninstall complete"

# Remove build artifacts
clean:
    @echo "Cleaning build artifacts..."
    cargo clean
    @echo "✓ Clean complete"

# Format and lint code
lint:
    @echo "Formatting code..."
    cargo fmt --all
    @echo "Running clippy..."
    cargo clippy --all-targets -- -D warnings
    @echo "✓ Lint complete"

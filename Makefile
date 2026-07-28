.PHONY: all build deps install install-release do-install install-service uninstall clean lint help

BINARY := asus-numpad
TARGET_DIR := target/release
INSTALL_PATH := /usr/local/bin
CONFIG_DIR := /etc/xdg
CONFIG_FILE := asus_numpad.toml
SERVICE_FILE := asus-numpad.service
SERVICE_SRC := tools/$(SERVICE_FILE)
SERVICE_PATH := /etc/systemd/system
MODULES_LOAD_FILE := /etc/modules-load.d/asus-numpad.conf
REPO := iamkroot/asus-numpad
RELEASE_URL := https://github.com/$(REPO)/releases/latest/download/$(BINARY)
BIN_SRC := $(TARGET_DIR)/$(BINARY)

all: build

build:
	@echo "Building $(BINARY)..."
	@cargo build --release
	@echo "✓ Build complete"

deps:
	@echo "Installing dependencies..."
	@if command -v apt >/dev/null 2>&1; then \
		echo "Detected apt (Debian/Ubuntu)"; \
		sudo apt update && sudo apt install -y libevdev-dev pkg-config; \
	elif command -v pacman >/dev/null 2>&1; then \
		echo "Detected pacman (Arch)"; \
		sudo pacman -S --noconfirm libevdev pkgconf; \
	elif command -v dnf >/dev/null 2>&1; then \
		echo "Detected dnf (Fedora)"; \
		sudo dnf install -y libevdev-devel pkgconf-pkg-config; \
	elif command -v zypper >/dev/null 2>&1; then \
		echo "Detected zypper (openSUSE)"; \
		sudo zypper install -y libevdev-devel pkg-config; \
	else \
		echo "⚠ Unknown package manager. Please install libevdev (dev headers) manually"; \
		exit 1; \
	fi
	@echo "✓ Dependencies installed"

install: build
	@$(MAKE) do-install BIN_SRC=$(TARGET_DIR)/$(BINARY)

install-release:
	@echo "Downloading latest release binary from $(RELEASE_URL)..."
	@mkdir -p $(TARGET_DIR)
	@if command -v curl >/dev/null 2>&1; then \
		curl -fL -o $(TARGET_DIR)/$(BINARY) $(RELEASE_URL) || (echo "⚠ Download failed" && exit 1); \
	elif command -v wget >/dev/null 2>&1; then \
		wget -O $(TARGET_DIR)/$(BINARY) $(RELEASE_URL) || (echo "⚠ Download failed" && exit 1); \
	else \
		echo "⚠ Need curl or wget to download the release binary"; \
		exit 1; \
	fi
	@chmod +x $(TARGET_DIR)/$(BINARY)
	@echo "✓ Downloaded $(BINARY)"
	@$(MAKE) do-install BIN_SRC=$(TARGET_DIR)/$(BINARY)

do-install:
	@echo "Installing $(BINARY)..."
	@if [ "$$(id -u)" -ne 0 ]; then \
		echo "⚠ Installation requires root privileges"; \
		echo "Please run with sudo"; \
		exit 1; \
	fi
	@echo "→ Loading i2c-dev and uinput modules..."
	@modprobe i2c-dev || (echo "⚠ Failed to load i2c-dev module" && exit 1)
	@modprobe uinput || (echo "⚠ Failed to load uinput module" && exit 1)
	@echo "→ Installing binary to $(INSTALL_PATH)..."
	@install -m 755 $(BIN_SRC) $(INSTALL_PATH)/
	@if [ -f $(CONFIG_DIR)/$(CONFIG_FILE) ]; then \
		echo "⚠ $(CONFIG_DIR)/$(CONFIG_FILE) already exists. Not touching it."; \
	else \
		echo "⚠ No config found at $(CONFIG_DIR)/$(CONFIG_FILE)."; \
		echo "  Create it and set at least 'layout = \"LAYOUT\"'. See README for details."; \
	fi
	@$(MAKE) install-service
	@echo "→ Configuring i2c-dev and uinput to load at boot..."
	@printf 'i2c-dev\nuinput\n' > $(MODULES_LOAD_FILE)
	@echo "→ Reloading systemd..."
	@systemctl daemon-reload
	@echo "→ Enabling service..."
	@systemctl enable $(BINARY)
	@echo "→ Starting service..."
	@systemctl restart $(BINARY)
	@echo "✓ Installation complete!"
	@echo ""
	@echo "Usage: Tap top-right corner to toggle numpad"
	@echo "Logs:  journalctl -fu $(BINARY)"

install-service:
	@echo "→ Installing systemd service..."
	@install -m 644 $(SERVICE_SRC) $(SERVICE_PATH)/

uninstall:
	@echo "Uninstalling $(BINARY)..."
	@if [ "$$(id -u)" -ne 0 ]; then \
		echo "⚠ Uninstallation requires root privileges"; \
		echo "Please run: sudo make uninstall"; \
		exit 1; \
	fi
	@echo "→ Stopping and disabling service..."
	@systemctl disable --now $(BINARY) 2>/dev/null || true
	@echo "→ Removing service file..."
	@rm -f $(SERVICE_PATH)/$(SERVICE_FILE)
	@echo "→ Removing binary..."
	@rm -f $(INSTALL_PATH)/$(BINARY)
	@echo "→ Removing i2c-dev/uinput module config..."
	@rm -f $(MODULES_LOAD_FILE)
	@echo "→ Reloading systemd..."
	@systemctl daemon-reload
	@echo "ℹ Config at $(CONFIG_DIR)/$(CONFIG_FILE) was left untouched. Remove it manually if desired."
	@echo "✓ Uninstall complete"

clean:
	@echo "Cleaning build artifacts..."
	@cargo clean
	@echo "✓ Clean complete"

lint:
	@echo "Formatting code..."
	@cargo fmt --all
	@echo "Running clippy..."
	@cargo clippy --all-targets -- -D warnings
	@echo "✓ Lint complete"

help:
	@echo "Asus Touchpad Numpad Driver (Rust) - Makefile targets"
	@echo ""
	@echo "  make build          - Build the release binary"
	@echo "  make deps           - Install libevdev build dependencies"
	@echo "  make install        - Build from source, then install binary, service and modules (requires sudo)"
	@echo "  make install-release - Download latest prebuilt binary from GitHub Releases and install it (requires sudo)"
	@echo "  make uninstall      - Remove all installed files (requires sudo)"
	@echo "  make clean          - Remove build artifacts"
	@echo "  make lint           - Format and lint code"
	@echo "  make help           - Show this help"
	@echo ""
	@echo "Quick start:"
	@echo "  make deps && sudo make install"
	@echo "  # or, without a Rust toolchain:"
	@echo "  sudo make install-release"

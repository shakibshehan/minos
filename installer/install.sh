#!/usr/bin/env bash
set -Eeuo pipefail

REPO_DIR=""

while (($#)); do
  case "$1" in
    --repo-dir) REPO_DIR=${2:?Missing value for --repo-dir}; shift 2 ;;
    *) printf 'Minos: unknown argument: %s\n' "$1" >&2; exit 2 ;;
  esac
done

log() { printf '\n\033[1;36mMinos\033[0m: %s\n' "$*"; }
warn() { printf '\n\033[1;33mMinos warning\033[0m: %s\n' "$*" >&2; }
fail() { printf '\n\033[1;31mMinos error\033[0m: %s\n' "$*" >&2; exit 1; }

[[ ${EUID:-$(id -u)} -ne 0 ]] || fail "Run this installer as your regular user, not root."
[[ -n "$REPO_DIR" && -d "$REPO_DIR/.config" ]] || fail "Repository configuration directory not found."
[[ -f "$REPO_DIR/packages/official.txt" && -f "$REPO_DIR/packages/aur.txt" ]] || fail "Package manifests are missing."
[[ -r /etc/arch-release ]] || fail "This installer supports Arch Linux only."
command -v sudo >/dev/null 2>&1 || fail "sudo is required."

sudo -v || fail "Could not obtain sudo authorization."

read_packages() {
  local file=$1
  grep -Ev '^[[:space:]]*(#|$)' "$file"
}

mapfile -t official_packages < <(read_packages "$REPO_DIR/packages/official.txt")
mapfile -t aur_packages < <(read_packages "$REPO_DIR/packages/aur.txt")

(( ${#official_packages[@]} )) || fail "Official package manifest is empty."

# ------------------------------------------------------------
# Official Arch packages
# ------------------------------------------------------------

log "Updating Arch and installing Minos official-repository packages."

sudo pacman -Syu --needed --noconfirm -- "${official_packages[@]}"

# Install Btrfs utilities when the root filesystem is Btrfs.
root_fs=$(findmnt -n -o FSTYPE / 2>/dev/null || true)

if [[ "$root_fs" == "btrfs" ]]; then
  log "Btrfs root filesystem detected; installing Btrfs utilities."
  sudo pacman -S --needed --noconfirm -- btrfs-progs
fi

# ------------------------------------------------------------

# ------------------------------------------------------------
# Intel CPU microcode detection
# ------------------------------------------------------------

cpu_vendor=$(LC_ALL=C lscpu | awk -F: '/Vendor ID/ {
  gsub(/[[:space:]]/, "", $2)
  print $2
  exit
}')

if [[ "$cpu_vendor" == "GenuineIntel" ]]; then
  log "Intel CPU detected; installing Intel microcode."
  sudo pacman -S --needed --noconfirm -- intel-ucode
else
  log "No Intel CPU detected; skipping Intel microcode."
fi

# ------------------------------------------------------------
# Intel graphics detection
# ------------------------------------------------------------

intel_gpu=false

for vendor_file in /sys/class/drm/card*/device/vendor; do
  [[ -r "$vendor_file" ]] || continue

  if [[ $(<"$vendor_file") == "0x8086" ]]; then
    intel_gpu=true
    break
  fi
done

if [[ "$intel_gpu" == true ]]; then
  log "Intel graphics hardware detected; installing the Intel userspace stack."

  sudo pacman -S --needed --noconfirm -- \
    vulkan-intel \
    libva-intel-driver \
    xf86-video-intel \
    linux-firmware-intel
else
  log "No Intel DRM device detected; skipping Intel-specific graphics packages."
fi

# ------------------------------------------------------------
# Bootstrap yay
# ------------------------------------------------------------

if ! command -v yay >/dev/null 2>&1; then
  log "Bootstrapping yay from the AUR."

  command -v git >/dev/null 2>&1 || fail "git is required to bootstrap yay."

  aur_tmp=$(mktemp -d "${TMPDIR:-/tmp}/minos-yay.XXXXXX")

  cleanup_aur() {
    rm -rf -- "$aur_tmp"
  }

  trap cleanup_aur EXIT INT TERM

  git clone --depth 1 https://aur.archlinux.org/yay.git "$aur_tmp/yay"

  (
    cd "$aur_tmp/yay"
    makepkg -si --noconfirm
  )

  cleanup_aur
  trap - EXIT INT TERM
fi

# ------------------------------------------------------------
# AUR packages
# ------------------------------------------------------------

if (( ${#aur_packages[@]} )); then
  log "Installing Minos AUR packages with yay."

  yay -S --needed --noconfirm -- "${aur_packages[@]}"
fi

# ------------------------------------------------------------
# Virtualization user permissions
# ------------------------------------------------------------

install_user=$(id -un)

log "Configuring virtualization permissions for $install_user."

for group in libvirt kvm; do
  getent group "$group" >/dev/null \
    || fail "Required group '$group' was not created by the installed packages."

  if ! id -nG "$install_user" | tr ' ' '\n' | grep -Fxq "$group"; then
    sudo usermod -aG "$group" "$install_user" \
      || fail "Could not add $install_user to the $group group."

    log "Added $install_user to the $group group."
  else
    log "$install_user is already a member of $group."
  fi
done


# ------------------------------------------------------------
# Ryotunes official GitHub release installation
# ------------------------------------------------------------

if [[ $(uname -m) != "x86_64" ]]; then
  fail "The current Ryotunes release package requires x86_64."
fi

command -v curl >/dev/null 2>&1 || fail "curl is required for Ryotunes installation."
command -v jq >/dev/null 2>&1 || fail "jq is required for Ryotunes installation."
command -v sha256sum >/dev/null 2>&1 || fail "sha256sum is required for Ryotunes verification."
command -v vercmp >/dev/null 2>&1 || fail "vercmp is required for Ryotunes version comparison."

log "Checking the latest official Ryotunes release."

if ! ryotunes_release_json=$(
  curl -fsSL --retry 3 --retry-delay 2 \
    -H "Accept: application/vnd.github+json" \
    -H "User-Agent: Minos-Installer" \
    https://api.github.com/repos/ryoku-dev/ryotunes/releases/latest
); then
  fail "Could not retrieve the latest Ryotunes release from GitHub."
fi

ryotunes_asset_name=$(
  jq -r '
    [.assets[]?
      | select(.name | test("^ryotunes-[0-9].*-x86_64\\.pkg\\.tar\\.zst$"))
      | .name]
    | first // empty
  ' <<< "$ryotunes_release_json"
)

[[ -n "$ryotunes_asset_name" ]] || fail "No suitable x86_64 Ryotunes package was found in the latest release."

ryotunes_checksum_name="${ryotunes_asset_name}.sha256"

if ! ryotunes_package_url=$(
  jq -er --arg name "$ryotunes_asset_name" \
    '.assets[] | select(.name == $name) | .browser_download_url' \
    <<< "$ryotunes_release_json"
); then
  fail "Could not find the Ryotunes package download URL."
fi

if ! ryotunes_checksum_url=$(
  jq -er --arg name "$ryotunes_checksum_name" \
    '.assets[] | select(.name == $name) | .browser_download_url' \
    <<< "$ryotunes_release_json"
); then
  fail "Could not find the Ryotunes checksum file."
fi

ryotunes_tmp=$(mktemp -d "${TMPDIR:-/tmp}/minos-ryotunes.XXXXXX")
trap 'rm -rf -- "$ryotunes_tmp"' EXIT

log "Downloading Ryotunes package and checksum."

curl -fL --retry 3 --retry-delay 2 \
  "$ryotunes_package_url" \
  -o "$ryotunes_tmp/$ryotunes_asset_name"

curl -fL --retry 3 --retry-delay 2 \
  "$ryotunes_checksum_url" \
  -o "$ryotunes_tmp/$ryotunes_checksum_name"

log "Verifying Ryotunes SHA-256 checksum."

(
  cd "$ryotunes_tmp"
  sha256sum -c "$ryotunes_checksum_name"
) || fail "Ryotunes checksum verification failed. Installation aborted."

# Verify package identity and architecture before installation.
ryotunes_package_info=$(LC_ALL=C pacman -Qip "$ryotunes_tmp/$ryotunes_asset_name") \
  || fail "Could not inspect the downloaded Ryotunes package."

ryotunes_package_name=$(
  awk -F ':[[:space:]]*' '$1 == "Name" { print $2; exit }' <<< "$ryotunes_package_info"
)

ryotunes_package_version=$(
  awk -F ':[[:space:]]*' '$1 == "Version" { print $2; exit }' <<< "$ryotunes_package_info"
)

ryotunes_package_arch=$(
  awk -F ':[[:space:]]*' '$1 == "Architecture" { print $2; exit }' <<< "$ryotunes_package_info"
)

[[ "$ryotunes_package_name" == "ryotunes" ]] \
  || fail "Downloaded package is not Ryotunes."

[[ "$ryotunes_package_arch" == "x86_64" ]] \
  || fail "Downloaded Ryotunes package has an unexpected architecture."

[[ -n "$ryotunes_package_version" ]] \
  || fail "Could not determine the Ryotunes package version."

installed_ryotunes_version=$(
  pacman -Q ryotunes 2>/dev/null | awk 'NR == 1 { print $2 }' || true
)

install_ryotunes=true

if [[ -n "$installed_ryotunes_version" ]]; then
  version_comparison=$(vercmp "$ryotunes_package_version" "$installed_ryotunes_version")

  if (( version_comparison < 0 )); then
    warn "Installed Ryotunes ($installed_ryotunes_version) is newer than the latest GitHub release ($ryotunes_package_version). Keeping the installed version."
    install_ryotunes=false
  elif (( version_comparison == 0 )); then
    log "Ryotunes $installed_ryotunes_version is already installed."
    install_ryotunes=false
  fi
fi

if [[ "$install_ryotunes" == true ]]; then
  log "Installing Ryotunes $ryotunes_package_version."

  sudo pacman -U --noconfirm -- \
    "$ryotunes_tmp/$ryotunes_asset_name"
fi

rm -rf -- "$ryotunes_tmp"
trap - EXIT

# ------------------------------------------------------------
# Backup existing configuration
# ------------------------------------------------------------

config_backup=""

if [[ -d "$HOME/.config" ]]; then
  backup_dir="$HOME/.local/state/minos/backups"

  mkdir -p "$backup_dir"

  chmod 700 \
    "$HOME/.local/state" \
    "$HOME/.local/state/minos" \
    "$backup_dir" 2>/dev/null || true

  stamp=$(date +%Y%m%d-%H%M%S)
  config_backup="$backup_dir/config-$stamp.tar.gz"

  log "Backing up existing ~/.config to $config_backup."

if ! tar -czf "$config_backup" -C "$HOME" .config; then
  rm -f -- "$config_backup"
  fail "Configuration backup failed. Minos installation aborted to protect existing files."
fi

chmod 600 "$config_backup"
fi

# ------------------------------------------------------------
# Restore Minos configuration
# ------------------------------------------------------------

log "Restoring Minos-managed configuration files."

mkdir -p "$HOME/.config"

cp -a "$REPO_DIR/.config/." "$HOME/.config/"

# Correct the Qt6ct color scheme path.
qt6ct_file="$HOME/.config/qt6ct/qt6ct.conf"

if [[ -f "$qt6ct_file" ]]; then
  mkdir -p "$HOME/.config/qt6ct/colors"

  if grep -q '^color_scheme_path=' "$qt6ct_file"; then
    sed -i \
      "s|^color_scheme_path=.*|color_scheme_path=$HOME/.config/qt6ct/colors/Minos.conf|" \
      "$qt6ct_file"
  fi
fi

# ------------------------------------------------------------
# Make Minos and both Quickshell configurations executable
# ------------------------------------------------------------

log "Setting executable permissions for Minos and Quickshell scripts."

for script_dir in \
  "$HOME/.config/quickshell" \
  "$HOME/.config/quickshell-modern" \
  "$HOME/.config/minos"; do

  [[ -d "$script_dir" ]] || continue

  find "$script_dir" -type f -name '*.sh' -exec chmod u+x {} +
done

# ------------------------------------------------------------
# Restore wallpapers
# ------------------------------------------------------------

wallpaper_count=0

if [[ -d "$REPO_DIR/Pictures/Wallpapers" ]]; then
  while IFS= read -r -d '' wallpaper; do
    relative_path=${wallpaper#"$REPO_DIR/Pictures/Wallpapers/"}
    destination="$HOME/Pictures/Wallpapers/$relative_path"

    mkdir -p "$(dirname "$destination")"

    if [[ ! -e "$destination" ]]; then
      cp -a -- "$wallpaper" "$destination"
    fi

    ((wallpaper_count += 1))

  done < <(
    find "$REPO_DIR/Pictures/Wallpapers" -type f \
      \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \
      -o -iname '*.webp' -o -iname '*.gif' -o -iname '*.avif' \) \
      -print0
  )
fi

if (( wallpaper_count == 0 )); then
  warn "No wallpaper images are tracked in the repository yet; wallpaper restoration will use the theme system's fallback."
else
  log "Processed $wallpaper_count wallpaper images."
fi

# ------------------------------------------------------------
# Initialize Minos theme state
# ------------------------------------------------------------

# Seed Tokyo Night only on a fresh installation.
# Preserve an already selected theme and appearance.

minos_state="$HOME/.local/state/minos"

mkdir -p "$minos_state"

if [[ ! -s "$minos_state/current-theme" ]]; then
  printf '%s\n' 'tokyo-night' > "$minos_state/current-theme"
fi

if [[ ! -s "$minos_state/appearance" ]]; then
  printf '%s\n' 'dark' > "$minos_state/appearance"
fi

if [[ -x "$HOME/.config/quickshell/scripts/theme-system.sh" ]]; then
  current_theme=$(<"$minos_state/current-theme")

  log "Generating the runtime theme cache for $current_theme."

  "$HOME/.config/quickshell/scripts/theme-system.sh" apply "$current_theme" \
    || warn "Theme initialization failed; inspect theme-system.sh and rerun it after login."
fi

# ------------------------------------------------------------
# XDG user directories
# ------------------------------------------------------------

if command -v xdg-user-dirs-update >/dev/null 2>&1; then
  xdg-user-dirs-update \
    || warn "Could not create XDG user directories automatically."
fi

# ------------------------------------------------------------
# User systemd services
# ------------------------------------------------------------

if command -v systemctl >/dev/null 2>&1; then

  if systemctl --user show-environment >/dev/null 2>&1; then
    log "Reloading and enabling user-session services."

    systemctl --user daemon-reload

    systemctl --user enable \
      p11-kit-server.socket \
      pipewire.socket \
      pipewire-pulse.socket \
      wireplumber.service \
      xdg-user-dirs.service \
      ryotunesd.socket \
      || warn "Could not enable every user-session unit; review the errors after logging into the desktop."
  else
    warn "No active user systemd manager was detected; user services were not enabled in this run. Enable them after logging into the desktop."
  fi

fi

# ------------------------------------------------------------
# Hyprland lid-switch policy
# ------------------------------------------------------------

log "Applying the Hyprland lid-switch policy used by the reference setup."

logind_dropin=/etc/systemd/logind.conf.d/10-minos-lid.conf

if sudo test -e "$logind_dropin"; then
  sudo cp -a "$logind_dropin" \
    "$logind_dropin.bak.$(date +%Y%m%d-%H%M%S)"
fi

sudo install -d -m 755 /etc/systemd/logind.conf.d

sudo tee "$logind_dropin" >/dev/null <<'LOGIND'
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
LOGIND

# ------------------------------------------------------------
# System services
# ------------------------------------------------------------

log "Enabling desktop, networking and virtualization services."

sudo systemctl enable \
  NetworkManager.service \
  NetworkManager-dispatcher.service \
  NetworkManager-wait-online.service \
  bluetooth.service \
  firewalld.service \
  power-profiles-daemon.service \
  systemd-timesyncd.service \
  libvirtd.service \
  libvirtd-admin.socket \
  libvirtd-ro.socket \
  libvirtd.socket \
  virtlockd-admin.socket \
  virtlockd.socket \
  virtlogd-admin.socket \
  virtlogd.socket \
  || warn "Could not enable every system service; review the service errors after installation."

# ------------------------------------------------------------
# SilentSDDM integration
# ------------------------------------------------------------

# Configure SilentSDDM only when no different display manager
# is already selected on the target system.

display_manager_link=/etc/systemd/system/display-manager.service
active_display_manager=""

if sudo test -L "$display_manager_link"; then
  active_display_manager=$(sudo readlink -f "$display_manager_link" || true)
fi

if [[ -n "$active_display_manager" && "$active_display_manager" != */sddm.service ]]; then
  warn "A different display manager is already selected ($active_display_manager); leaving it untouched."
else
  sddm_dropin=/etc/sddm.conf.d/10-minos-silent-theme.conf

  if sudo test -e "$sddm_dropin"; then
    sudo cp -a "$sddm_dropin" \
      "$sddm_dropin.bak.$(date +%Y%m%d-%H%M%S)"
  fi

  sudo install -d -m 755 /etc/sddm.conf.d

  sudo tee "$sddm_dropin" >/dev/null <<'SDDM'
[General]
InputMethod=qtvirtualkeyboard
GreeterEnvironment=QML2_IMPORT_PATH=/usr/share/sddm/themes/silent/components/,QT_IM_MODULE=qtvirtualkeyboard

[Theme]
Current=silent
SDDM

  # Connect Minos' generated palette to SilentSDDM's .conf.user override.

  sddm_theme_dir=/usr/share/sddm/themes/silent
  sddm_cache_dir=/var/cache/minos-sddm

  if [[ -d "$sddm_theme_dir/configs" && -d "$sddm_theme_dir/backgrounds" ]]; then
    sudo install -d \
      -o "$(id -u)" \
      -g "$(id -g)" \
      -m 755 \
      "$sddm_cache_dir"

    sddm_stamp=$(date +%Y%m%d-%H%M%S)

    for entry in \
      "$sddm_theme_dir/configs/default.conf.user:$sddm_cache_dir/theme.conf.user" \
      "$sddm_theme_dir/backgrounds/minos-wallpaper.jpg:$sddm_cache_dir/minos-wallpaper.jpg"; do

      target=${entry%%:*}
      source=${entry#*:}

      if sudo test -e "$target" || sudo test -L "$target"; then
        current_link=$(sudo readlink "$target" 2>/dev/null || true)

        if [[ "$current_link" != "$source" ]]; then
          sudo cp -a "$target" "$target.bak.$sddm_stamp"
          sudo rm -f -- "$target"
        fi
      fi

      sudo ln -sfn -- "$source" "$target"
    done

    if [[ -x "$HOME/.config/quickshell/scripts/theme-system.sh" ]]; then
      "$HOME/.config/quickshell/scripts/theme-system.sh" sync-sddm-latest \
        || warn "Could not generate the initial SilentSDDM theme override."
    fi
  else
    warn "SilentSDDM theme files were not found; skipping Minos login-theme integration."
  fi

  sudo systemctl set-default graphical.target
  sudo systemctl enable sddm.service
fi

# ------------------------------------------------------------
# Completion
# ------------------------------------------------------------

log "Minos files and packages have been installed."

printf '\nNext steps:\n'
printf '  1. Reboot the computer.\n'
printf '  2. Select the Hyprland session in SDDM.\n'
printf '  3. Test both Quickshell notches and the notch-switch shortcut.\n'
printf '  4. Check Ryotunes and virtualization after logging in.\n'
printf '  5. If anything looks wrong, restore your previous config from: %s\n' "${config_backup:-No backup was needed.}"

printf '\nNotes:\n'
printf '  - Existing unrelated files in ~/.config were left in place.\n'
printf '  - Existing ~/.config was backed up before Minos files were merged.\n'
printf '  - Bootloader, partitioning, kernel selection, and user account settings were intentionally not changed.\n'
printf '  - Wallpapers are copied only if the repository contains wallpaper files.\n'
printf '  - OBS Studio and VSCodium are installed, but Minos does not apply custom configurations to them.\n'
printf '  - Ryotunes is installed from its official GitHub release after checksum verification.\n'
printf '  - Ryotunes socket activation is enabled for the user session.\n'
printf '  - Both original and modern Quickshell configurations are preserved.\n'

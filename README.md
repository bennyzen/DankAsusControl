# Dank ASUS Control Center for DankMaterialShell
Continuation of [ASUS Control Center](https://github.com/pseudofractal/AsusControl)

Power & GPU Management for ASUS Laptops.  
A plugin for [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell)

<div align="center">
  <img src="assets/popup.png" alt="Dank Asus Control Center Popup"/>
</div>

**Dank Asus Control Center** is a plugin for DankMaterialShell that integrates `asusctl` and `supergfxctl` directly into your desktop interface. It provides a seamless way to interact with `asusctl` & `supergfxctl` without opening your terminal.

## Features

- **Power Profiles**: Switch between *Quiet*, *Balanced*, and *Performance* modes on the fly.
- **GPU Switching**: Toggle *Integrated*, *Hybrid*, and *Dedicated* graphics modes.
- **Switch confirmation**: Before switching GPU mode, a dialog lists the apps using the NVIDIA GPU (they will be closed) and warns when the switch is likely to fail. The result is verified afterwards.
- **Battery Charge Tray Icon**: Shows current battery charge percentage as a tray icon
- **Battery Charge Limit/One Shot**: Allows you to change the charge limit for your battery, while One Shot will temporarily remove this limit in order to charge your battery to 100%

## Requirements

This plugin requires the following to be installed on your system:

1.  **[DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell)**: The shell environment.
2.  **[asusctl](https://gitlab.com/asus-linux/asusctl)**: For power profile management.
3.  **[supergfxctl](https://gitlab.com/asus-linux/supergfxctl)**: For GPU switching.
4.  **[upower](https://upower.freedesktop.org/)**: For Battery stats.

> **Note**: Ensure the `supergfxd` service is active and your user has permissions to control it (usually by being part of the `asus-users` group).

## Installation

### Manual Installation

Clone this repository into your DankMaterialShell plugins directory (typically located at `~/.config/DankMaterialShell/plugins` depending on your setup).

```bash
cd ~/.config/DankMaterialShell/plugins
git clone https://github.com/shazzaam7/DankAsusControl.git
```

Once installed, restart DankMaterialShell using `dms restart`.

## Usage

1.  **Add to Layout**: Add the `asusControlCenter` widget to configuration in DMS.
2.  **Interact**:
    *   Click the icon to open the popout menu.
    *   Select a **Power Profile** to apply it immediately.
    *   Select a **GPU Mode** to switch graphics cards. A confirmation dialog opens first (see below).

## GPU switching (this fork)

This fork keeps GPU switching on `supergfxctl`. Upstream has since moved to `asusd`-based switching, which applies the mode at reboot; here the switch happens live, without logging you out (this assumes your compositor runs on the iGPU only, e.g. Hyprland with `AQ_DRM_DEVICES` set to the iGPU).

When you click a GPU mode that is not active:

1.  The widget lists the processes holding `/dev/nvidia*` (name and PID) and shows them in a confirmation dialog. **`supergfxd` kills these processes when it switches, so unsaved work in them is lost.** If none are found, the dialog says "No apps are using the NVIDIA GPU."
2.  If a process holds the NVIDIA DRM card or render node (`/dev/dri/cardN` / `renderDN` of the card whose vendor is `0x10de`), the dialog warns that the switch will probably fail: `supergfxd` cannot unload `nvidia_drm` and rolls back to the old mode.
3.  **Cancel** changes nothing. **Switch** runs `supergfxctl -m <mode>`.
4.  Afterwards the widget re-reads `supergfxctl -g` (retrying for a few seconds while `supergfxd` settles). It shows a success toast if the new mode is active, or an error toast ("still in X, see `journalctl -u supergfxd`") if not.

The process list only includes processes your user can inspect, which covers your own apps.

There is no automatic logout anymore. If your setup does need a new session after a switch, log out yourself.

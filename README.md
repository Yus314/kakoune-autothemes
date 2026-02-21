# kakoune-autothemes

Auto-switch Kakoune colorscheme based on OS dark/light mode.

Supports macOS (via AppKit KVO) and Linux (via [darkman](https://darkman.whynothugo.nl/) + D-Bus).

## Requirements

- **macOS**: `swiftc` (Xcode Command Line Tools) to build the watcher binary
- **Linux**: `darkman` and `dbus-monitor`

## Installation

### Nix flake

Add to your flake inputs and include the package in your Kakoune plugins, or add to `home-manager`:

```nix
{
  inputs.kakoune-autothemes.url = "github:kaki/kakoune-autothemes";
}
```

### Manual

```sh
git clone https://github.com/kaki/kakoune-autothemes.git
cd kakoune-autothemes

# macOS only — build the watcher binary
make build

# Add to your kakrc:
# source /path/to/kakoune-autothemes/rc/autothemes.kak
```

## Configuration

```kak
# In your kakrc:
source /path/to/kakoune-autothemes/rc/autothemes.kak

set-option global autothemes_dark_theme 'gruvbox-dark'
set-option global autothemes_light_theme 'gruvbox-light'

autothemes-enable
```

### Options

| Option | Default | Description |
|---|---|---|
| `autothemes_dark_theme` | `default` | Colorscheme for dark mode |
| `autothemes_light_theme` | `default` | Colorscheme for light mode |
| `autothemes_fallback` | `auto` | Detection method: `auto`, `watcher`, or `polling` |

### Fallback modes

- **`auto`** (default): Tries to start a background watcher; falls back to FocusIn polling if unavailable
- **`watcher`**: Watcher only; no fallback if it fails to start
- **`polling`**: FocusIn-based polling only; no watcher

## User hooks

React to theme changes with User hooks:

```kak
hook global User autothemes-dark %{
    # Custom adjustments for dark mode
}

hook global User autothemes-light %{
    # Custom adjustments for light mode
}
```

## Commands

| Command | Description |
|---|---|
| `autothemes-enable` | Enable automatic theme switching |
| `autothemes-disable` | Disable automatic theme switching |
| `autothemes-reload` | Manually re-detect and apply the current mode |

## How it works

### macOS

A headless Swift binary (`dark-mode-watcher`) observes `NSApp.effectiveAppearance` via KVO. When the system appearance changes, it writes `dark` or `light` to stdout, which is piped to `kak -p` to send commands to the Kakoune session.

### Linux

`dbus-monitor` listens for `nl.whynothugo.darkman.ModeChanged` signals on the session bus. When darkman switches mode, the signal payload is parsed and forwarded to Kakoune via `kak -p`.

### Fallback (both platforms)

If no watcher is available, a `FocusIn` hook runs `autothemes-detect-once` which queries the OS directly (`defaults read` on macOS, `darkman get` on Linux). Detection is throttled to at most once every 5 seconds.

## Troubleshooting

Check the `*debug*` buffer for messages prefixed with `autothemes:`:

```
autothemes: macOS watcher started (pid 12345)
autothemes: switched to dark (colorscheme gruvbox-dark)
```

### Common issues

- **Watcher not starting on macOS**: Ensure you ran `make build` and the binary is at `src/dark-mode-watcher` relative to the plugin
- **No detection on Linux**: Ensure `darkman` is installed and running (`darkman run`)
- **D-Bus note**: `dbus-monitor` output format is not formally stable. If parsing breaks after a system update, set `autothemes_fallback` to `polling` as a workaround

## License

MIT

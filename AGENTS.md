# Agent Notes

Rules for agents working in this repository (`kyza.notification-sounds`, an Omarchy shell plugin).

## Git

- **Never `git push`, create GitHub releases, or submit to the marketplace unless the user explicitly asks.** Commit locally and stop there.
- One focused commit per change, imperative message.

## Before Publishing

Run both gates before any publish/submit step:

1. **Official Omarchy verification command** (manifest schema, entry points, symlinks):
   ```bash
   omarchy plugin validate .
   ```
2. **Official security rules**: read and apply the marketplace's Automated Security Baseline in
   [`SECURITY.md`](https://github.com/omacom/omarchy-plugin-marketplace/blob/main/SECURITY.md)
   and the policy that owns its finding/capability catalog,
   [`scripts/security-baseline-policy.mjs`](https://github.com/omacom/omarchy-plugin-marketplace/blob/main/scripts/security-baseline-policy.mjs).

   Patterns that have already shaped this code and must not regress:
   - Never build shell source from configured paths or notification text. Pass values as positional arguments to a fixed script (`["bash", "-c", "cat \"$1\"", "bash", path]`).
   - Never run unbounded regular expressions on the shell UI thread. Rule matching runs as a killable `jq` subprocess with a fixed deadline, at most one match in flight, and no backlog; the notification text goes over stdin (bounded), never into argv.
   - No `curl | sh`, unpinned remote execution, passwordless sudo rules, or privileged control from shared temp files.

### Preview Image

`preview.png` must be a render of the real settings UI, regenerated (not hand-edited) whenever the UI changes:

- Render it with the **default Omarchy theme** (`omarchy-theme-default`, currently Tokyo Night), never a personal theme, so the listing does not depend on the maintainer's desktop. Switch with `omarchy theme set "<theme>"` and **restore the previous theme afterwards** (`omarchy theme current` before switching).
- Use a **demo config** only: no personal rules, contacts, paths, or names from anyone's real setup. Raise `maxHeight` so the whole panel fits without clipping.
- Recipe: a scratch dir with `shell.qml` = `ShellRoot { Window { Loader { source: "file://<abs>/SettingsContent.qml" ... } } }`, symlinks `Ui` and `Commons` to `/usr/share/omarchy/shell/`, a Timer that sets the demo config, calls `refresh()`, then `card.grabToImage(function(res) { res.saveToFile("<abs>/preview.png") })`. Run it with `QT_QPA_PLATFORM=offscreen quickshell -n -p <dir>`.
- Inspect the resulting PNG before committing: nothing clipped, theme-consistent, no personal data.

Submission mechanics live in the marketplace [`SUBMISSION.md`](https://github.com/omacom/omarchy-plugin-marketplace/blob/main/SUBMISSION.md).

## Architecture

- `Service.qml` - shell service: polls `~/.local/state/omarchy/notifications/`, matches rules in a killable `bash` + `rg --pcre2` subprocess, plays sounds with `paplay`.
- `Panel.qml` - tray bell + settings popup; `SettingsContent.qml` - the settings UI (rules + sound library).
- Config: `~/.config/omarchy/notification-sounds.json`. Sound library: `~/.local/share/sounds/hermes`.

## Testing

No build step; it is plain QML/JS loaded by the running Omarchy shell.

- Fast harness: a scratch dir with `shell.qml` = `ShellRoot { Loader { source: "file:///<abs>/Service.qml" } }`, run with `QT_QPA_PLATFORM=offscreen quickshell -n -p <dir>` in the background, then `notify-send -a <App> <title>`, and poll `pgrep -ax paplay` to see the exact argv played (file + `--volume`). Kill the probe afterwards.
- Live shell: `journalctl -t omarchy-shell` for errors, `omarchy restart shell` to remount services after code changes (edit-triggered hot reload is unreliable for services, and `keepLoaded: true` blocks it entirely).
- UI text: Title Case for labels, headers and buttons; plain sentences for helper text.

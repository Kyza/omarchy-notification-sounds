# Notification Sounds

Per-app notification sounds for the Omarchy shell, with a settings widget in the tray.

Every notification the shell receives is matched against an ordered rule list; the first matching rule picks the sound to play. Rules match the **app name** and the **notification title** with regular expressions, searched inside the value (partial match by default, anchor with `^` and `$` for exact).

## Requirements

- Omarchy 4.6 or later (Quickshell-based shell with `omarchy.notifications`)
- PipeWire with `paplay` (ships on Omarchy)
- A sound library folder: `~/.local/share/sounds/hermes` (any mp3/wav/ogg/oga/flac files; the Sounds tab can add and remove them)

## Install

```bash
git clone <this-repo> ~/.config/omarchy/plugins/kyza.notification-sounds
omarchy plugin enable kyza.notification-sounds --section tray
omarchy restart shell
```

Click the bell in the tray to configure everything.

## Configuration

Settings live in `~/.config/omarchy/notification-sounds.json`:

```json
{
  "enabled": true,
  "volume": 0.35,
  "default": "",
  "rules": [
    { "app": "^Signal$", "title": "Olivia", "sound": "/home/me/.local/share/sounds/hermes/olivia.mp3" },
    { "app": "^Signal$", "title": "", "sound": "/home/me/.local/share/sounds/hermes/signal.mp3" }
  ]
}
```

- `enabled`: master switch.
- `volume`: 0 to 1, applied to playback.
- `default`: sound when no rule matches (empty means silent).
- `rules`: checked top to bottom. `app` and `title` are regexes; an empty field matches anything.

Respects Do Not Disturb: no sound while notifications are silenced.

## Removal

```bash
omarchy plugin remove kyza.notification-sounds
```

Optionally delete `~/.config/omarchy/notification-sounds.json` and your sound library folder.

## License

MIT. See [LICENSE](LICENSE).

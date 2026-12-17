// Plays a per-app sound for each new notification.
// Config: ~/.config/omarchy/notification-sounds.json
import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root

  readonly property string stateDir: {
    var dir = Quickshell.env("XDG_STATE_HOME")
    if (!dir) dir = Quickshell.env("HOME") + "/.local/state"
    return dir + "/omarchy/notifications"
  }
  readonly property string configPath: {
    var dir = Quickshell.env("XDG_CONFIG_HOME")
    if (!dir) dir = Quickshell.env("HOME") + "/.config"
    return dir + "/omarchy/notification-sounds.json"
  }

  property var settings: ({ enabled: true, volume: 0.35, "default": "", rules: [] })
  // Keys already present in live.json; only a key that appears later plays.
  property var seen: ({})
  property bool primed: false
  property bool dnd: false
  property var queue: []

  function applySettings(cfg) {
    var next = { enabled: true, volume: 0.35, "default": "", rules: [] }
    if (cfg && typeof cfg === "object") {
      if (typeof cfg.enabled === "boolean") next.enabled = cfg.enabled
      if (typeof cfg.volume === "number") next.volume = cfg.volume
      if (typeof cfg["default"] === "string") next["default"] = cfg["default"]
      if (Array.isArray(cfg.rules)) next.rules = cfg.rules
    }
    settings = next
  }

  // One cat per poll: FileView's async reload races its own reads, and
  // XMLHttpRequest refuses file:// without QML_XHR_ALLOW_FILE_READ.
  function consume(text) {
    var q = text.indexOf("\nQ"), l = text.indexOf("\nL")
    if (q < 0 || l < 0) return
    try { root.applySettings(JSON.parse(text.slice(1, q))) } catch (e) {}
    try { root.dnd = !!JSON.parse(text.slice(q + 2, l)).dnd } catch (e) {}
    root.handleLive(text.slice(l + 2))
  }

  function handleLive(text) {
    var rows
    try { rows = JSON.parse(text) } catch (e) { return }
    if (!Array.isArray(rows)) return
    var now = ({})
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i]
      if (!row || !row.key) continue
      now[row.key] = true
      if (primed && !seen[row.key]) enqueue(row)
    }
    seen = now
    primed = true
  }

  function matchRule(row) {
    var app = String(row.app || "")
    var summary = String(row.summary || "")
    // Rules in order. Each field is a regex searched inside the value
    // (partial match); an empty field matches anything.
    var rules = settings.rules || []
    for (var ri = 0; ri < rules.length; ri++) {
      var rule = rules[ri]
      if (!rule) continue
      var ok = true
      try {
        if (rule.app && !new RegExp(String(rule.app), "i").test(app)) ok = false
        if (ok && rule.title && !new RegExp(String(rule.title), "i").test(summary)) ok = false
      } catch (e) {
        ok = false
      }
      if (ok && rule.sound) return rule
    }
    return null
  }

  function enqueue(row) {
    if (dnd || !settings.enabled) return
    var rule = matchRule(row)
    var file = rule ? String(rule.sound) : (settings["default"] || "")
    if (!file) return
    if (queue.length >= 4) return
    // A rule's own volume wins; otherwise the global level.
    var volume = (rule && typeof rule.volume === "number") ? rule.volume : settings.volume
    queue.push({ file: file, volume: volume })
    pump()
  }

  function pump() {
    if (player.running || queue.length === 0) return
    var entry = queue.shift()
    var volume = Math.max(0, Math.min(1, Number(entry.volume)))
    player.command = ["paplay", "--volume=" + Math.round(volume * 65536), entry.file]
    player.running = true
  }

  Timer {
    interval: 250
    running: true
    repeat: true
    onTriggered: if (!reader.running) reader.running = true
  }

  Process {
    id: reader
    command: ["bash", "-c", "printf 'C'; cat " + root.configPath + " 2>/dev/null; printf '\\nQ'; cat " + root.stateDir + "/quiet.json 2>/dev/null; printf '\\nL'; cat " + root.stateDir + "/live.json 2>/dev/null"]
    stdout: StdioCollector {
      id: readerOut
      waitForEnd: true
    }
    onExited: root.consume(readerOut.text || "")
  }

  Process {
    id: player
    onExited: root.pump()
  }
}

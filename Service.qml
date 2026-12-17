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
  property int matchSeq: 0
  // id -> default sound, for matches still in flight in the worker.
  property var pending: ({})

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

  function enqueue(row) {
    if (dnd || !settings.enabled) return
    if ((settings.rules || []).length === 0 && !settings["default"]) return
    root.matchSeq += 1
    root.pending[root.matchSeq] = settings["default"] || ""
    matcher.sendMessage({
      id: root.matchSeq,
      rules: settings.rules || [],
      app: String(row.app || ""),
      summary: String(row.summary || "")
    })
    matchDeadline.restart()
  }

  function playSound(file, volume) {
    if (!file) return
    if (queue.length >= 4) return
    // A rule's own volume wins; otherwise the global level.
    var level = (typeof volume === "number" && volume >= 0) ? volume : settings.volume
    queue.push({ file: file, volume: level })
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
    // Paths ride as positional args: no shell parsing of configured paths.
    command: ["bash", "-c", "printf 'C'; cat \"$1\" 2>/dev/null; printf '\\nQ'; cat \"$2\" 2>/dev/null; printf '\\nL'; cat \"$3\" 2>/dev/null", "bash", root.configPath, root.stateDir + "/quiet.json", root.stateDir + "/live.json"]
    stdout: StdioCollector {
      id: readerOut
      waitForEnd: true
    }
    onExited: root.consume(readerOut.text || "")
  }

  WorkerScript {
    id: matcher
    source: "MatchWorker.js"
    onMessage: function(message) {
      if (!message || root.pending[message.id] === undefined) return
      var fallback = root.pending[message.id]
      delete root.pending[message.id]
      if (Object.keys(root.pending).length === 0) matchDeadline.stop()
      root.playSound(message.matched ? message.sound : fallback, message.volume)
    }
  }

  // Hard deadline: a pathological regex never holds the decision open, and
  // the worker is reset so matches cannot pile up behind a stuck one.
  // shortcut: reloading the source may not kill an already-stuck thread,
  // upgrade when Quickshell exposes worker termination.
  Timer {
    id: matchDeadline
    interval: 50
    onTriggered: {
      root.pending = ({})
      matcher.source = ""
      matcher.source = "MatchWorker.js"
    }
  }

  Process {
    id: player
    onExited: root.pump()
  }
}

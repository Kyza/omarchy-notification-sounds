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
  // Default sound for the match currently running.
  property string matchFallback: ""
  property string matchPayload: ""
  property bool matchTimedOut: false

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

  // Fixed jq program: it reads the rules from the config file (argv carries
  // only the config path), and the notification text arrives over stdin. jq
  // spawns nothing, so killing it on the deadline ends the whole match.
  readonly property string matchProgram: "def m($v; $p): ($p == \"\") or (try ($v | test($p; \"i\")) catch false);\n" +
    ". as $n\n" +
    "| ($n.app // \"\") as $app | ($n.title // \"\") as $title | ($n.body // \"\") as $body\n" +
    "| ($cfg[0].rules // [])\n" +
    "| map(select(m($app; .app // \"\") and m($title; .title // \"\") and m($body; .body // \"\")))\n" +
    "| .[0] // {}\n" +
    "| select((.sound // \"\") != \"\")\n" +
    "| [(.sound), ((.volume // -1) | tostring)] | join(\"\\t\")"

  function enqueue(row) {
    if (dnd || !settings.enabled) return
    // One match in flight and no backlog: under sustained arrivals extra
    // notifications are dropped instead of queued behind a slow match.
    if (matcher.running) return
    if ((settings.rules || []).length === 0 && !settings["default"]) return
    root.matchTimedOut = false
    root.matchFallback = settings["default"] || ""
    // Notification text goes over stdin, bounded, never into argv where
    // other local processes could read it.
    root.matchPayload = JSON.stringify({
      app: String(row.app || "").slice(0, 512),
      title: String(row.summary || "").slice(0, 512),
      body: String(row.body || "").slice(0, 512)
    }) + "\n"
    matcher.command = ["jq", "-r", "--slurpfile", "cfg", root.configPath, root.matchProgram]
    matcher.running = true
    matchDeadline.start()
  }

  function finishMatch(text) {
    matchDeadline.stop()
    if (root.matchTimedOut) return
    var line = String(text || "").split("\n")[0]
    if (!line) { root.playSound(root.matchFallback, -1); return }
    var parts = line.split("\t")
    root.playSound(parts[0], parts.length > 1 ? Number(parts[1]) : -1)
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

  Process {
    id: matcher
    stdinEnabled: true
    stdout: StdioCollector {
      id: matcherOut
      waitForEnd: true
    }
    onStarted: {
      write(root.matchPayload)
      root.matchPayload = ""
      stdinEnabled = false
    }
    onExited: root.finishMatch(matcherOut.text)
  }

  // Fixed deadline, armed once per match and never restarted: the process is
  // killed instead of waited out, so the timeout cannot slide under new
  // arrivals and nothing can pile up behind a stuck regex.
  Timer {
    id: matchDeadline
    interval: 100
    onTriggered: {
      if (!matcher.running) return
      root.matchTimedOut = true
      matcher.running = false
    }
  }

  Process {
    id: player
    onExited: root.pump()
  }
}

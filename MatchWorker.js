// Rule matching off the shell's UI thread. The host gives each request a hard
// deadline, so a pathological regex can never stall the shell.
var MAX_TEXT = 256
var MAX_RULES = 200
var MAX_PATTERN = 200

WorkerScript.onMessage = function(message) {
  var app = String(message.app || "").slice(0, MAX_TEXT)
  var summary = String(message.summary || "").slice(0, MAX_TEXT)
  var rules = (message.rules || []).slice(0, MAX_RULES)
  for (var i = 0; i < rules.length; i++) {
    var rule = rules[i]
    if (!rule) continue
    var ok = true
    try {
      var appPattern = String(rule.app || "")
      var titlePattern = String(rule.title || "")
      if (appPattern.length > MAX_PATTERN || titlePattern.length > MAX_PATTERN) ok = false
      else if (appPattern && !new RegExp(appPattern, "i").test(app)) ok = false
      else if (titlePattern && !new RegExp(titlePattern, "i").test(summary)) ok = false
    } catch (e) {
      ok = false
    }
    if (ok && rule.sound) {
      WorkerScript.sendMessage({
        id: message.id,
        matched: true,
        sound: String(rule.sound),
        volume: typeof rule.volume === "number" ? rule.volume : -1
      })
      return
    }
  }
  WorkerScript.sendMessage({ id: message.id, matched: false, sound: "", volume: -1 })
}

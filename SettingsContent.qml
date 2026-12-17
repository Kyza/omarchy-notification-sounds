// Settings UI for the notification sounds: edits
// ~/.config/omarchy/notification-sounds.json in place, and manages the sound
// library in ~/.local/share/sounds/hermes.
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons
import qs.Commons as Commons

Item {
  id: root

  property color foreground: Commons.Color.foreground
  // Set while the popup is open; reopening re-reads config and library so
  // outside edits show up without a shell restart.
  property bool active: false
  onActiveChanged: if (active) {
    configReader.running = true
    soundLister.running = true
  }

  readonly property string configPath: {
    var dir = Quickshell.env("XDG_CONFIG_HOME")
    if (!dir) dir = Quickshell.env("HOME") + "/.config"
    return dir + "/omarchy/notification-sounds.json"
  }
  readonly property string soundsDir: Quickshell.env("HOME") + "/.local/share/sounds/hermes"

  property string tab: "rules"
  property var cfg: ({ enabled: true, volume: 0.35, "default": "", rules: [] })
  property var soundFiles: []
  property var ruleList: []

  implicitWidth: Style.space(380)
  implicitHeight: layout.implicitHeight

  function normalize(raw) {
    var next = { enabled: true, volume: 0.35, "default": "", rules: [] }
    if (raw && typeof raw === "object") {
      if (typeof raw.enabled === "boolean") next.enabled = raw.enabled
      if (typeof raw.volume === "number") next.volume = raw.volume
      if (typeof raw["default"] === "string") next["default"] = raw["default"]
      if (Array.isArray(raw.rules)) next.rules = raw.rules
    }
    return next
  }

  function soundLabel(path) {
    if (!path) return "None"
    var parts = String(path).split("/")
    return parts[parts.length - 1].replace(/\.(mp3|wav|ogg|oga|flac)$/i, "")
  }

  function soundOptionsFor(current) {
    var list = [{ label: "None", value: "" }]
    for (var i = 0; i < root.soundFiles.length; i++)
      list.push({ label: root.soundLabel(root.soundFiles[i]), value: root.soundsDir + "/" + root.soundFiles[i] })
    if (current && !list.some(function(o) { return o.value === current }))
      list.push({ label: root.soundLabel(current), value: current })
    return list
  }

  function refresh() {
    root.ruleList = (root.cfg.rules || []).map(function(r, i) {
      return { index: i, app: String(r.app || ""), title: String(r.title || ""), sound: String(r.sound || "") }
    })
  }

  function commit() {
    root.cfg = JSON.parse(JSON.stringify(root.cfg))
    root.refresh()
    writer.command = ["bash", "-c", "printf '%s' \"$1\" > \"$2.tmp\" && mv \"$2.tmp\" \"$2\"", "bash", JSON.stringify(root.cfg, null, 2) + "\n", root.configPath]
    writer.running = true
  }

  function setRule(index, app, title, sound) {
    var rules = JSON.parse(JSON.stringify(root.cfg.rules || []))
    if (!rules[index]) return
    if (app !== null) rules[index].app = app
    if (title !== null) rules[index].title = title
    if (sound !== null) rules[index].sound = sound
    root.cfg.rules = rules
    root.commit()
  }

  function addRule(app, title, sound) {
    if (!sound) return
    root.cfg.rules = (root.cfg.rules || []).concat([{ app: app, title: title, sound: sound }])
    root.commit()
  }

  function removeRule(index) {
    var rules = JSON.parse(JSON.stringify(root.cfg.rules || []))
    rules.splice(index, 1)
    root.cfg.rules = rules
    root.commit()
  }

  function preview(path) {
    if (!path) return
    previewer.command = ["paplay", path]
    previewer.running = true
  }

  Component.onCompleted: {
    configReader.running = true
    soundLister.running = true
  }

  Process {
    id: configReader
    command: ["cat", root.configPath]
    stdout: StdioCollector { id: configOut; waitForEnd: true }
    onExited: {
      try { root.cfg = root.normalize(JSON.parse(configOut.text)) } catch (e) {}
      root.refresh()
    }
  }

  Process {
    id: soundLister
    command: ["bash", "-c", "ls -1 " + root.soundsDir + " 2>/dev/null | grep -Ei '\\.(mp3|wav|ogg|oga|flac)$'"]
    stdout: StdioCollector { id: soundOut; waitForEnd: true }
    onExited: {
      root.soundFiles = String(soundOut.text || "").split("\n").filter(function(s) { return s.length > 0 })
    }
  }

  // The portal chooser; adding copies the picked file into the library.
  Process {
    id: picker
    command: ["omarchy-file-select", "--title", "Add Notification Sound", "--extensions", "mp3 wav ogg oga flac"]
    stdout: StdioCollector { id: pickerOut; waitForEnd: true }
    onExited: {
      var picked = String(pickerOut.text || "").trim()
      if (picked.length === 0) return
      copier.command = ["cp", "-n", picked, root.soundsDir + "/"]
      copier.running = true
    }
  }

  Process {
    id: copier
    onExited: soundLister.running = true
  }

  Process {
    id: remover
    onExited: soundLister.running = true
  }

  Process { id: writer }

  Process { id: previewer }

  Column {
    id: layout
    width: parent ? parent.width : Style.space(380)
    spacing: Style.spacing.xl

    Row {
      id: tabs
      width: parent.width
      spacing: Style.spacing.md
      Button {
        text: "Rules"
        selected: root.tab === "rules"
        onClicked: root.tab = "rules"
      }
      Button {
        text: "Sounds"
        selected: root.tab === "sounds"
        onClicked: root.tab = "sounds"
      }
    }

    ScrollView {
      id: scroll
      width: parent.width
      height: Math.min(column.implicitHeight, Style.space(520))
      clip: true
      ScrollBar.vertical.policy: ScrollBar.AsNeeded

      Column {
        id: column
        width: scroll.availableWidth
        spacing: Style.spacing.xl

    Column {
      width: parent.width
      spacing: Style.spacing.xl
      visible: root.tab === "rules"

      Row {
        width: parent.width
        Text {
          width: parent.width - masterSwitch.width
          anchors.verticalCenter: parent.verticalCenter
          text: "Notification Sounds"
          color: root.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.heading
          font.bold: true
        }
        ToggleSwitch {
          id: masterSwitch
          checked: root.cfg.enabled
          onToggled: { root.cfg.enabled = checked; root.commit() }
        }
      }

      Text {
        width: parent.width
        text: "Plays a sound when a notification arrives, mapped per app."
        wrapMode: Text.WordWrap
        color: Qt.darker(root.foreground, 1.4)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Column {
        width: parent.width
        spacing: Style.spacing.md
        PanelSectionHeader { text: "Volume"; foreground: root.foreground }
        Row {
          width: parent.width
          spacing: Style.spacing.lg
          PanelSlider {
            id: volumeSlider
            width: parent.width - volumeLabel.width - parent.spacing
            bar: null
            minimum: 0
            maximum: 1
            step: 0.05
            value: root.cfg.volume
            onMoved: function(value) { root.cfg.volume = Math.round(value * 100) / 100; root.commit() }
          }
          Text {
            id: volumeLabel
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(root.cfg.volume * 100) + "%"
            color: root.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }
        }
      }

      Column {
        width: parent.width
        spacing: Style.spacing.md
        PanelSectionHeader { text: "Default Sound"; foreground: root.foreground }
        Text {
          width: parent.width
          text: "Used when no rule matches."
          wrapMode: Text.WordWrap
          color: Qt.darker(root.foreground, 1.4)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
        Row {
          width: parent.width
          spacing: Style.spacing.lg
          Dropdown {
            id: defaultSound
            width: parent.width - previewDefault.width - parent.spacing
            value: root.cfg["default"]
            options: root.soundOptionsFor(root.cfg["default"])
            onChanged: function(v) { root.cfg["default"] = v; root.commit() }
          }
          Button {
            id: previewDefault
            text: "▶"
            tooltipText: "Preview"
            onClicked: root.preview(root.cfg["default"])
          }
        }
      }

      Column {
        width: parent.width
        spacing: Style.spacing.md
        PanelSectionHeader { text: "Rules"; foreground: root.foreground }
        Text {
          width: parent.width
          text: "Checked top to bottom. App and Title are regexes searched inside the value; anchor with ^ and $ for exact matches. An empty field matches anything."
          wrapMode: Text.WordWrap
          color: Qt.darker(root.foreground, 1.4)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
        ListView {
          id: ruleView
          width: parent.width
          height: Math.min(contentHeight, Style.space(280))
          clip: true
          spacing: Style.spacing.md
          model: root.ruleList
          delegate: Column {
            required property var modelData
            width: ruleView.width
            spacing: Style.spacing.sm
            Row {
              width: parent.width
              spacing: Style.spacing.lg
              TextField {
                id: ruleApp
                width: (parent.width - parent.spacing) / 2
                text: modelData.app
                placeholderText: "App Regex"
                onEditingFinished: root.setRule(modelData.index, text, null, null)
              }
              TextField {
                id: ruleTitle
                width: (parent.width - parent.spacing) / 2
                text: modelData.title
                placeholderText: "Title Regex"
                onEditingFinished: root.setRule(modelData.index, null, text, null)
              }
            }
            Row {
              width: parent.width
              spacing: Style.spacing.lg
              Dropdown {
                id: ruleSound
                width: parent.width - previewRule.width - removeRule.width - parent.spacing * 2
                value: modelData.sound
                options: root.soundOptionsFor(modelData.sound)
                onChanged: function(v) { root.setRule(modelData.index, null, null, v) }
              }
              Button {
                id: previewRule
                text: "▶"
                tooltipText: "Preview"
                onClicked: root.preview(modelData.sound)
              }
              Button {
                id: removeRule
                text: "✕"
                tooltipText: "Remove"
                onClicked: root.removeRule(modelData.index)
              }
            }
            PanelSeparator {
              visible: modelData.index < root.ruleList.length - 1
              foreground: root.foreground
            }
          }
        }
        PanelSeparator { foreground: root.foreground }
        Column {
          width: parent.width
          spacing: Style.spacing.sm
          PanelSectionHeader { text: "Add Rule"; foreground: root.foreground }
          Row {
            width: parent.width
            spacing: Style.spacing.lg
            TextField {
              id: newRuleApp
              width: (parent.width - parent.spacing) / 2
              placeholderText: "App Regex"
            }
            TextField {
              id: newRuleTitle
              width: (parent.width - parent.spacing) / 2
              placeholderText: "Title Regex"
            }
          }
          Row {
            width: parent.width
            spacing: Style.spacing.lg
            Dropdown {
              id: newRuleSound
              width: parent.width - addRule.width - parent.spacing
              value: ""
              options: root.soundOptionsFor("")
            }
            Button {
              id: addRule
              text: "+"
              tooltipText: "Add Rule"
              onClicked: {
                if (!newRuleSound.value) return
                root.addRule(newRuleApp.text.trim(), newRuleTitle.text.trim(), newRuleSound.value)
                newRuleApp.text = ""
                newRuleTitle.text = ""
                newRuleSound.value = ""
              }
            }
          }
        }
      }
    }

    Column {
      width: parent.width
      spacing: Style.spacing.xl
      visible: root.tab === "sounds"

      Text {
        width: parent.width
        text: "Sound Library"
        color: root.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.heading
        font.bold: true
      }

      Text {
        width: parent.width
        text: "Files in ~/.local/share/sounds/hermes. Adding a sound copies the file you pick into this folder."
        wrapMode: Text.WordWrap
        color: Qt.darker(root.foreground, 1.4)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Button {
        text: "Add Sound…"
        onClicked: picker.running = true
      }

      ListView {
        id: fileView
        width: parent.width
        height: Math.min(contentHeight, Style.space(280))
        clip: true
        spacing: Style.spacing.sm
        model: root.soundFiles
        delegate: Row {
          required property var modelData
          width: fileView.width
          spacing: Style.spacing.lg
          Text {
            id: soundNameText
            width: parent.width - previewFile.width - removeFile.width - parent.spacing * 2
            anchors.verticalCenter: parent.verticalCenter
            text: modelData
            elide: Text.ElideMiddle
            color: root.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }
          Button {
            id: previewFile
            text: "▶"
            tooltipText: "Preview"
            onClicked: root.preview(root.soundsDir + "/" + modelData)
          }
          Button {
            id: removeFile
            text: "✕"
            tooltipText: "Remove"
            onClicked: {
              remover.command = ["gio", "trash", root.soundsDir + "/" + modelData]
              remover.running = true
            }
          }
        }
      }

      Text {
        width: parent.width
        visible: root.soundFiles.length === 0
        text: "No sounds yet. Add one above."
        color: Qt.darker(root.foreground, 1.4)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }
  }
  }
  }
}

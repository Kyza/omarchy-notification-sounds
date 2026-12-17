// Tray widget + settings popup for the notification sounds.
import QtQuick
import qs.Ui
import qs.Commons

Panel {
  id: root
  moduleName: "kyza.notification-sounds"
  ipcTarget: "kyza.notification-sounds"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰂚"
    tooltipText: "Notification Sounds"
    onPressed: root.toggle()
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(600))

    content: SettingsContent {
      anchors.fill: parent
      active: root.opened
      foreground: root.barForeground
    }
  }
}

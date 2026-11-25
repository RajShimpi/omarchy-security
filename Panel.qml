import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Security: results of scripts/seccheck (daily, or "Run now") with fix
// buttons, and the walk-away lock settings (scripts/walkaway).
Panel {
  id: root
  moduleName: "techspawn.security"
  ipcTarget: "techspawn.security"
  manageIpc: true

  readonly property string dir: Qt.resolvedUrl("scripts/").toString().replace(/^file:\/\//, "")
  readonly property string cache: Quickshell.env("HOME") + "/.cache/omarchy/seccheck.json"
  readonly property color fg: root.bar ? root.bar.foreground : Commons.Color.foreground
  readonly property string font: root.bar ? root.bar.fontFamily : Style.font.family

  property var report: ({ checks: [], bad: 0, warn: 0 })
  property var walk: ({ config: {}, state: {} })
  property var devices: []
  property bool picking: false
  property string expanded: ""
  property string status: ""
  property string armed: ""      // check id waiting for the confirming click

  readonly property int problems: (report.bad || 0) + (report.warn || 0)

  function runCheck() { if (!checkProc.running) { status = "Checking…"; checkProc.running = true } }
  function refreshWalk() { if (!walkProc.running) walkProc.running = true }

  function applyFix(c) {
    if (!c.fix) return
    var action = String(c.fix.action || "")
    if (action === "env-perms" || action === "ssh-perms") {
      // Changing file permissions takes a second, confirming click.
      if (armed !== c.id) { armed = c.id; return }
      armed = ""
      if (fixProc.running) return
      fixProc.command = [dir + "seccheck", "fix", action]
      fixProc.running = true
    } else if (["firewall", "update", "ssh-help", "edit-secrets"].indexOf(action) >= 0) {
      // Runs in your terminal, which asks before changing anything.
      Quickshell.execDetached(["uwsm-app", "--", "xdg-terminal-exec", "-e", dir + "seccheck", "terminal", action])
      root.close()
    }
  }

  function statusColor(s) { return s === "bad" ? "#e5484d" : s === "warn" ? "#f76b15" : s === "info" ? "#3e9bff" : "#30a46c" }
  function statusIcon(s) { return s === "bad" ? "󰅙" : s === "warn" ? "󰀦" : s === "info" ? "󰋼" : "󰄬" }
  function ago(ts) {
    if (!ts) return "never"
    var s = Date.now() / 1000 - ts
    return s < 3600 ? Math.max(1, Math.floor(s / 60)) + " min ago" : s < 86400 ? Math.floor(s / 3600) + " h ago" : Math.floor(s / 86400) + " d ago"
  }

  onOpenedChanged: if (opened) { status = ""; picking = false; armed = ""; reportFile.reload(); refreshWalk() }

  FileView {
    id: reportFile
    path: root.cache
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { try { root.report = JSON.parse(text()) } catch (e) {} }
  }

  Process { id: checkProc; command: [root.dir + "seccheck", "run"]; onExited: { root.status = ""; reportFile.reload() } }
  Process { id: fixProc; onExited: function(code) { root.runCheck(); root.status = code === 0 ? "Permissions updated. Checking again…" : "Some permissions couldn't be changed." } }
  Process {
    id: walkProc
    command: [root.dir + "walkaway", "status"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: { try { root.walk = JSON.parse(text) } catch (e) {} } }
  }
  Process {
    id: devProc
    command: [root.dir + "walkaway", "devices"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: { try { root.devices = JSON.parse(text) } catch (e) {} } }
  }
  Process { id: toggleProc; onExited: root.refreshWalk() }
  // The device goes over stdin, so its address and name stay out of process arguments.
  Process {
    id: setProc
    property string payload: ""
    command: [root.dir + "walkaway", "set"]
    onStarted: { write(payload + "\n"); payload = ""; stdinEnabled = false }
    onExited: { root.picking = false; root.refreshWalk() }
  }
  Timer { interval: 5000; repeat: true; running: root.opened; onTriggered: root.refreshWalk() }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.report.bad > 0 ? "󰒙" : "󰒃"
    tooltipText: root.problems > 0 ? root.problems + " security issue(s)" : "Security: all good"
    onPressed: function(b) { root.toggle() }

    Rectangle {
      visible: root.problems > 0
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.rightMargin: -2
      width: Math.max(height, secBadge.implicitWidth + 3)
      height: secBadge.implicitHeight
      radius: height / 2
      color: root.report.bad > 0 ? "#e5484d" : "#f76b15"
      Text {
        textFormat: Text.PlainText
        id: secBadge
        anchors.centerIn: parent
        text: String(root.problems)
        color: root.bar ? root.bar.background : Commons.Color.background
        font.family: root.font
        font.pixelSize: Math.max(7, Math.round(Style.font.caption * 0.7))
        font.bold: true
      }
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(540))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(12)

        Item {
          width: parent.width
          implicitHeight: hero.implicitHeight
          Row {
            id: hero
            spacing: Style.space(14)
            Text { textFormat: Text.PlainText; text: root.report.bad > 0 ? "󰒙" : "󰒃"; color: root.report.bad > 0 ? "#e5484d" : root.fg; font.family: root.font; font.pixelSize: Style.font.display; anchors.verticalCenter: parent.verticalCenter }
            Column {
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)
              Text { textFormat: Text.PlainText; text: "Security"; color: root.fg; font.family: root.font; font.pixelSize: Style.font.title; font.bold: true }
              Text {
                textFormat: Text.PlainText
                text: (root.report.bad + " problems · " + root.report.warn + " warnings · checked " + root.ago(root.report.at)).toUpperCase()
                color: Qt.darker(root.fg, 1.4); font.family: root.font; font.pixelSize: Style.font.caption; font.bold: true; font.letterSpacing: 1.2
              }
            }
          }
          Button {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            iconText: "󰑓"; text: checkProc.running ? "Checking…" : "Run now"
            fontSize: Style.font.caption
            foreground: root.fg; fontFamily: root.font; bordered: true
            enabled: !checkProc.running
            onClicked: root.runCheck()
          }
        }

        Text {
          textFormat: Text.PlainText
          visible: root.status !== ""
          text: root.status
          color: Commons.Color.accent; font.family: root.font; font.pixelSize: Style.font.bodySmall
        }

        // ---------- Checks ----------
        Column {
          width: parent.width
          spacing: Style.space(4)

          Repeater {
            model: root.report.checks || []
            delegate: Rectangle {
              id: chk
              required property var modelData
              readonly property bool open: root.expanded === modelData.id
              width: parent.width
              implicitHeight: chkCol.implicitHeight + Style.space(12)
              radius: Style.cornerRadius
              color: area.containsMouse ? Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.08) : Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.04)

              MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: chk.modelData.items.length || chk.modelData.fix ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: { root.armed = ""; root.expanded = chk.open ? "" : chk.modelData.id }
              }

              Column {
                id: chkCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Style.space(6)
                anchors.leftMargin: Style.space(10)
                spacing: Style.space(4)

                Row {
                  width: parent.width
                  spacing: Style.space(8)
                  Text { textFormat: Text.PlainText; text: root.statusIcon(chk.modelData.status); color: root.statusColor(chk.modelData.status); font.family: root.font; font.pixelSize: Style.font.body }
                  Column {
                    width: parent.width - Style.space(30)
                    Text { textFormat: Text.PlainText; text: chk.modelData.title; color: root.fg; font.family: root.font; font.pixelSize: Style.font.bodySmall; font.bold: true }
                    Text {
                      textFormat: Text.PlainText
                      width: parent.width
                      wrapMode: Text.Wrap
                      text: chk.modelData.detail
                      color: Qt.darker(root.fg, 1.4); font.family: root.font; font.pixelSize: Style.font.caption
                    }
                  }
                }

                Repeater {
                  model: chk.open ? chk.modelData.items : []
                  delegate: Text {
                    textFormat: Text.PlainText
                    required property var modelData
                    width: chkCol.width
                    leftPadding: Style.space(28)
                    text: "· " + modelData
                    color: Qt.darker(root.fg, 1.3); font.family: root.font; font.pixelSize: Style.font.caption
                    elide: Text.ElideMiddle
                  }
                }

                Button {
                  visible: chk.open && !!chk.modelData.fix
                  x: Style.space(28)
                  text: !chk.modelData.fix ? "" : root.armed === chk.modelData.id && chk.modelData.fix.confirm ? chk.modelData.fix.confirm : chk.modelData.fix.label
                  iconText: "󰁨"
                  fontSize: Style.font.caption
                  foreground: root.fg; fontFamily: root.font; bordered: true
                  onClicked: root.applyFix(chk.modelData)
                }
              }
            }
          }
        }

        PanelSeparator { foreground: root.fg }

        // ---------- Walk-away lock ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(walkInfo.implicitHeight, walkSwitch.implicitHeight)
          Column {
            id: walkInfo
            anchors.left: parent.left
            anchors.right: walkSwitch.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)
            Text { textFormat: Text.PlainText; text: "Walk-away lock"; color: root.fg; font.family: root.font; font.pixelSize: Style.font.body; font.bold: true }
            Text {
              textFormat: Text.PlainText
              width: parent.width
              wrapMode: Text.Wrap
              color: Qt.darker(root.fg, 1.4); font.family: root.font; font.pixelSize: Style.font.caption
              text: {
                var c = root.walk.config || {}, s = root.walk.state || {}
                if (!c.device) return "Locks the screen when your phone leaves Bluetooth range. Pair your phone in Bluetooth settings, then choose it here."
                var line = "Phone: " + c.name + " · locks after " + c.awayAfterSeconds + " s away"
                if (!c.enabled) return line + " · off"
                if (s.bluetooth === false) return line + " · Bluetooth is off, so it can't lock"
                if (!s.seenOnce) return line + " · waiting to see the phone once"
                return line + " · " + (s.present ? "phone nearby" + (s.rssi ? " (" + s.rssi + " dBm)" : "") : "phone not seen " + root.ago(s.lastSeen))
              }
            }
          }
          ToggleSwitch {
            id: walkSwitch
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            foreground: root.fg
            checked: !!(root.walk.config && root.walk.config.enabled)
            onToggled: {
              if (!root.walk.config.device) { root.picking = true; devProc.running = true; return }
              toggleProc.command = [root.dir + "walkaway", checked ? "off" : "on"]
              toggleProc.running = true
            }
          }
        }

        Button {
          text: root.picking ? "Cancel" : (root.walk.config && root.walk.config.device ? "Choose another device" : "Choose your phone")
          iconText: "󰄜"
          fontSize: Style.font.caption
          foreground: root.fg; fontFamily: root.font; bordered: true
          onClicked: { root.picking = !root.picking; if (root.picking) devProc.running = true }
        }

        Column {
          visible: root.picking
          width: parent.width
          spacing: Style.space(4)
          Text {
            textFormat: Text.PlainText
            width: parent.width
            wrapMode: Text.Wrap
            text: root.devices.some(function(d) { return d.icon === "phone" }) ? "Choosing a device turns the lock on. Paired devices:" : "No phone is paired yet — pair it in the Bluetooth panel first. Choosing a device turns the lock on. Other paired devices:"
            color: Qt.darker(root.fg, 1.4); font.family: root.font; font.pixelSize: Style.font.caption
          }
          Repeater {
            model: root.devices
            delegate: Button {
              required property var modelData
              width: parent.width
              iconText: modelData.icon === "phone" ? "󰏲" : modelData.icon.indexOf("audio") === 0 ? "󰋋" : modelData.icon.indexOf("input") === 0 ? "󰌌" : "󰂯"
              text: modelData.name + (modelData.icon === "phone" ? "" : "  (not a phone)")
              fontSize: Style.font.caption
              foreground: root.fg; fontFamily: root.font; bordered: true
              onClicked: {
                if (setProc.running) return
                setProc.payload = JSON.stringify({ mac: modelData.mac, name: modelData.name })
                setProc.stdinEnabled = true
                setProc.running = true
              }
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          wrapMode: Text.Wrap
          text: "It only locks and never unlocks, because a Bluetooth signal can be faked."
          color: Qt.darker(root.fg, 1.8); font.family: root.font; font.pixelSize: Style.font.caption
        }
      }
    }
  }
}

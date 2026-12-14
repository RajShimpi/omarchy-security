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
  moduleName: "rajshimpi.security"
  ipcTarget: "rajshimpi.security"
  manageIpc: true

  readonly property string dir: decodeURIComponent(Qt.resolvedUrl("scripts/").toString().replace(/^file:\/\//, ""))
  // No file is read here. The helpers read the plugin's files with a size limit
  // and print a small, fixed set of fields; a reply longer than they can print
  // is not parsed, and what is kept from one is cut to size again below.
  readonly property int replyChars: 300000
  readonly property color fg: root.bar ? root.bar.foreground : Commons.Color.foreground
  readonly property string font: root.bar ? root.bar.fontFamily : Style.font.family

  property var report: boundedReport(null)
  property var walk: boundedWalk(null)
  property var devices: []
  property bool picking: false
  property string expanded: ""
  property string status: ""
  property string armed: ""      // check id waiting for the confirming click
  // Asked for while one was running: run once more, so that what is shown is
  // never the answer to an older question.
  property bool checkAgain: false
  property bool walkAgain: false
  property bool reportAgain: false

  readonly property int problems: report.bad + report.warn
  readonly property int notChecked: report.unknown   // checks that could not be carried out

  function runCheck() {
    if (checkProc.running) { checkAgain = true; return }
    status = "Checking…"
    checkProc.running = true
  }
  function refreshWalk() {
    if (walkProc.running) walkAgain = true
    else walkProc.running = true
  }
  function loadReport() {
    if (reportProc.running) reportAgain = true
    else reportProc.running = true
  }

  // What the model keeps of a helper's reply: the fields that are shown, a
  // limited number of entries, and strings cut to a limited length.
  function str(v, n) { return typeof v === "string" ? v.slice(0, n) : "" }
  function parsed(text) {
    try { if (text.length <= replyChars) return JSON.parse(text) } catch (e) {}
    return null
  }
  function boundedReport(d) {
    var out = { checks: [], bad: 0, warn: 0, unknown: 0, at: 0 }
    if (!d || typeof d !== "object" || d.v !== 3 || !Array.isArray(d.checks)) return out
    out.at = typeof d.at === "number" ? d.at : 0
    for (var i = 0; i < d.checks.length && out.checks.length < 16; i++) {
      var c = d.checks[i]
      if (!c || typeof c !== "object") continue
      var items = [], listed = Array.isArray(c.items) ? c.items : []
      for (var j = 0; j < listed.length && j < 50; j++) items.push(str(listed[j], 300))
      var f = c.fix && typeof c.fix === "object" ? c.fix : null
      // Only "ok" and "info" count as answered; anything unrecognised is "not checked".
      var status = ["bad", "warn", "info", "ok"].indexOf(c.status) >= 0 ? c.status : "unknown"
      out.checks.push({ id: str(c.id, 40), title: str(c.title, 80), status: status, detail: str(c.detail, 600), items: items,
                        fix: f ? { label: str(f.label, 80), action: str(f.action, 40), confirm: str(f.confirm, 80) } : null })
      if (status !== "info" && status !== "ok") out[status]++
    }
    return out
  }
  function boundedWalk(w) {
    var c = w && w.config && typeof w.config === "object" ? w.config : {}
    var s = w && w.state && typeof w.state === "object" ? w.state : {}
    return { error: !!(w && w.error),
             config: { enabled: c.enabled === true, device: str(c.device, 17), name: str(c.name, 100),
                       awayAfterSeconds: typeof c.awayAfterSeconds === "number" ? c.awayAfterSeconds : 0 },
             state: { bluetooth: s.bluetooth !== false, lockFailed: s.lockFailed === true, seenOnce: s.seenOnce === true,
                      present: s.present === true, rssi: typeof s.rssi === "number" ? s.rssi : 0,
                      lastSeen: typeof s.lastSeen === "number" ? s.lastSeen : 0 } }
  }
  function boundedDevices(list) {
    var out = []
    for (var i = 0; Array.isArray(list) && i < list.length && out.length < 50; i++) {
      var d = list[i], mac = d && typeof d === "object" ? str(d.mac, 18) : ""
      if (/^([0-9A-F]{2}:){5}[0-9A-F]{2}$/.test(mac))
        out.push({ mac: mac, name: str(d.name, 100) || "Unnamed device", icon: str(d.icon, 40), connected: d.connected === true })
    }
    return out
  }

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

  // Only "ok" is drawn as passed; anything else unrecognised counts as not checked.
  function statusColor(s) { return s === "bad" ? "#e5484d" : s === "warn" ? "#f76b15" : s === "info" ? "#3e9bff" : s === "ok" ? "#30a46c" : "#8b8d98" }
  function statusIcon(s) { return s === "bad" ? "󰅙" : s === "warn" ? "󰀦" : s === "info" ? "󰋼" : s === "ok" ? "󰄬" : "󰋗" }
  function ago(ts) {
    if (!ts) return "never"
    var s = Date.now() / 1000 - ts
    return s < 3600 ? Math.max(1, Math.floor(s / 60)) + " min ago" : s < 86400 ? Math.floor(s / 3600) + " h ago" : Math.floor(s / 86400) + " d ago"
  }

  onOpenedChanged: if (opened) { status = ""; picking = false; armed = ""; loadReport(); refreshWalk() }

  // The saved report is only watched here, so that the daily check shows on
  // the bar; "seccheck report" reads it.
  FileView {
    path: Quickshell.env("HOME") + "/.cache/omarchy/seccheck.json"
    preload: false
    watchChanges: true
    printErrors: false
    onFileChanged: root.loadReport()
  }
  Process {
    id: reportProc
    command: [root.dir + "seccheck", "report"]
    running: true
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.report = root.boundedReport(root.parsed(text)) }
    onExited: if (root.reportAgain) { root.reportAgain = false; Qt.callLater(root.loadReport) }
  }

  Process {
    id: checkProc
    command: [root.dir + "seccheck", "run"]
    onExited: function(code) {
      root.status = code === 0 ? "" : "The check did not finish. This is the last saved result."
      root.loadReport()
      if (root.checkAgain) { root.checkAgain = false; Qt.callLater(root.runCheck) }
    }
  }
  Process { id: fixProc; onExited: function(code) { root.runCheck(); root.status = code === 0 ? "Permissions updated. Checking again…" : "Some permissions couldn't be changed." } }
  Process {
    id: walkProc
    command: [root.dir + "walkaway", "status"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: { var w = root.parsed(text); if (w && typeof w === "object") root.walk = root.boundedWalk(w) } }
    onExited: if (root.walkAgain) { root.walkAgain = false; Qt.callLater(root.refreshWalk) }
  }
  Process {
    id: devProc
    command: [root.dir + "walkaway", "devices"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.devices = root.boundedDevices(root.parsed(text)) }
  }
  Process { id: toggleProc; onExited: function(code) { if (code !== 0) root.status = "The walk-away lock couldn't be changed."; root.refreshWalk() } }
  // The device goes over stdin, so its address and name stay out of process arguments.
  Process {
    id: setProc
    property string payload: ""
    command: [root.dir + "walkaway", "set"]
    onStarted: { write(payload + "\n"); payload = ""; stdinEnabled = false }
    onExited: function(code) { if (code !== 0) root.status = "The device couldn't be saved."; root.picking = false; root.refreshWalk() }
  }
  Timer { interval: 5000; repeat: true; running: root.opened; onTriggered: root.refreshWalk() }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.report.bad > 0 ? "󰒙" : "󰒃"
    tooltipText: root.problems > 0 ? root.problems + " security issue(s)" : root.notChecked > 0 ? "Security: " + root.notChecked + " check(s) could not be done" : root.report.at > 0 ? "Security: no problems found" : "Security: not checked yet"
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
                text: (root.report.bad + " problems · " + root.report.warn + " warnings · " + (root.notChecked > 0 ? root.notChecked + " not checked · " : "") + "checked " + root.ago(root.report.at)).toUpperCase()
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
            model: root.report.checks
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
                var c = root.walk.config, s = root.walk.state
                if (root.walk.error) return "~/.config/omarchy/walkaway.json can't be read, so the walk-away lock is off. Fix or delete that file."
                if (!c.device) return "Locks the screen when your phone leaves Bluetooth range. Pair your phone in Bluetooth settings, then choose it here."
                var line = "Phone: " + c.name + " · locks after " + c.awayAfterSeconds + " s away"
                if (!c.enabled) return line + " · off"
                if (!s.bluetooth) return line + " · Bluetooth is off or not available, so it can't lock"
                if (s.lockFailed) return line + " · the last attempt to lock the screen failed"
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
            checked: root.walk.config.enabled
            busy: toggleProc.running
            onToggled: {
              if (!root.walk.config.device) { root.picking = true; devProc.running = true; return }
              toggleProc.command = [root.dir + "walkaway", checked ? "off" : "on"]
              toggleProc.running = true
            }
          }
        }

        Button {
          text: root.picking ? "Cancel" : (root.walk.config.device ? "Choose another device" : "Choose your phone")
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

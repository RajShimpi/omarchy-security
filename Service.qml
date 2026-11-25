import QtQuick
import Quickshell
import Quickshell.Io

// Walk-away tick every 20 s (the script returns at once when it's off), and
// the security check once a day, with a notification if something is wrong.
Item {
  id: root
  readonly property string dir: Qt.resolvedUrl("scripts/").toString().replace(/^file:\/\//, "")
  readonly property string cache: Quickshell.env("HOME") + "/.cache/omarchy/seccheck.json"

  // Make files left by earlier versions private, on start and every hour.
  Process { id: tighten; command: [root.dir + "seccheck", "tighten"]; running: true }

  Process { id: walk; command: [root.dir + "walkaway", "tick"] }
  Timer { interval: 20000; repeat: true; running: true; onTriggered: if (!walk.running) walk.running = true }

  Process {
    id: check
    command: [root.dir + "seccheck", "run"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var d = JSON.parse(text)
          if (d.bad > 0 || d.warn > 0)
            Quickshell.execDetached(["omarchy-notification-send", "-g", "󰒃", "Security check: " + d.bad + " problem(s), " + d.warn + " warning(s)", "Open the shield icon on the bar to see and fix them"])
        } catch (e) {}
      }
    }
  }
  FileView {
    id: last
    path: root.cache
    printErrors: false
    onLoaded: {
      var age = 1e12
      // A report from an older version is replaced at once.
      try { var d = JSON.parse(text()); if (d.v === 2) age = Date.now() / 1000 - d.at } catch (e) {}
      if (age > 86400 && !check.running) check.running = true
    }
    onLoadFailed: if (!check.running) check.running = true
  }
  Timer { interval: 3600000; repeat: true; running: true; triggeredOnStart: false; onTriggered: { if (!tighten.running) tighten.running = true; last.reload() } }
}

import QtQuick
import Quickshell
import Quickshell.Io

// Walk-away tick every 20 s, only while the lock is switched on with a device
// chosen, and the security check once a day, with a notification if something
// is wrong.
//
// No file is read here. The helpers read the plugin's files with a size limit
// and print a small, fixed set of fields; a reply longer than they can print
// is not parsed. The helpers also end by themselves (see their headers):
// nothing here is relied on to stop one.
Item {
  id: root
  readonly property string dir: decodeURIComponent(Qt.resolvedUrl("scripts/").toString().replace(/^file:\/\//, ""))
  readonly property int replyChars: 300000
  property bool walkOn: false
  property bool walkAgain: false   // the settings changed while they were being read

  function readWalk() {
    if (walkState.running) walkAgain = true
    else walkState.running = true
  }

  // The settings say whether there is anything to tick for. The file is only
  // watched, so choosing a device or flipping the switch in the panel starts
  // and stops the timer; while the lock is off there is no tick and no scan.
  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/walkaway.json"
    preload: false
    watchChanges: true
    printErrors: false
    onFileChanged: root.readWalk()
  }
  Process {
    id: walkState
    command: [root.dir + "walkaway", "status"]
    running: true
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var on = false
        try {
          if (text.length <= root.replyChars) {
            var w = JSON.parse(text)
            on = !w.error && w.config.enabled === true && typeof w.config.device === "string" && w.config.device !== ""
          }
        } catch (e) {}
        root.walkOn = on
      }
    }
    onExited: if (root.walkAgain) { root.walkAgain = false; Qt.callLater(root.readWalk) }
  }
  Process { id: walk; command: [root.dir + "walkaway", "tick"] }
  Timer { interval: 20000; repeat: true; running: root.walkOn; onTriggered: if (!walk.running) walk.running = true }

  Process {
    id: check
    command: [root.dir + "seccheck", "run"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          if (text.length > root.replyChars) return
          var d = JSON.parse(text)
          var bad = Math.floor(Number(d.bad)) || 0, warn = Math.floor(Number(d.warn)) || 0
          if (bad > 0 || warn > 0)
            Quickshell.execDetached(["omarchy-notification-send", "-g", "󰒃", "Security check: " + bad + " problem(s), " + warn + " warning(s)", "Open the shield icon on the bar to see and fix them"])
        } catch (e) {}
      }
    }
  }
  // When the saved report is from: {} stands for none, or one from another
  // version, which is replaced at once.
  Process {
    id: last
    command: [root.dir + "seccheck", "report"]
    running: true
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var age = -1
        try {
          if (text.length <= root.replyChars) {
            var d = JSON.parse(text)
            if (d.v === 3 && typeof d.at === "number") age = Date.now() / 1000 - d.at
          }
        } catch (e) {}
        if (!(age >= 0 && age <= 86400) && !check.running) check.running = true
      }
    }
  }
  // Every hour: is the report a day old, and (as every helper command does)
  // make files left by earlier versions private.
  Timer { interval: 3600000; repeat: true; running: true; onTriggered: { if (!last.running) last.running = true; root.readWalk() } }
}

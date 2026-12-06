// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   U P D A T E S   S E R V I C E                                          │
// │   pending packages · apt list --upgradable                               │
// │                                                                          │
// │   github.com/andreumassanet/impasto                                      │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import "../theme"

// Counts pending updates with `updates.py` (`apt list --upgradable`). Nothing
// is installed from here; the packages panel opens a terminal for that.
//
// `tool` is apt when the list answered. apt exits 0 whether or not anything
// is pending.
Singleton {
    id: root

    // 30 minutes.
    readonly property int pollInterval: 1800000

    property int watchers: 0
    property bool available: false
    property bool checking: false

    property int count: 0
    property var packages: []
    // `{ name, from, to, source }`, source "repo". `packages` holds only the
    // first few names, for the module's single line.
    property var updates: []
    // The report leaves this false; the count is the repositories only.
    property bool aur: false
    property string tool: ""
    property real checkedAt: 0

    // Query on construction: the bar only builds the module once `available`
    // is known, and reading it is what constructs the singleton.
    Component.onCompleted: root.refresh()

    // Wall-clock, so "checked … ago" moves between polls rather than jumping.
    readonly property SystemClock clock: SystemClock {
        precision: SystemClock.Minutes
        enabled: root.watchers > 0
    }

    readonly property string age: {
        if (root.checkedAt <= 0)
            return ""
        const minutes = Math.max(0, Math.round(
            (root.clock.date.getTime() - root.checkedAt) / 60000))
        if (minutes < 1)
            return Tr.t("just now")
        if (minutes < 60)
            return Tr.t("%1 min ago").arg(minutes)
        const hours = Math.floor(minutes / 60)
        return Tr.t("%1 h %2 min ago").arg(hours).arg(minutes % 60)
    }

    function subscribe(): void {
        root.watchers += 1
    }

    function release(): void {
        root.watchers = Math.max(0, root.watchers - 1)
    }

    function refresh(): void {
        if (root.checking)
            return
        root.checking = true
        root.query.running = true
    }

    readonly property Timer poller: Timer {
        interval: root.pollInterval
        repeat: true
        running: root.watchers > 0
        onTriggered: root.refresh()
    }

    readonly property Process query: Process {
        command: [Quickshell.shellPath("scripts/updates.py")]
        onExited: root.checking = false
        stdout: StdioCollector {
            // Per stream, never per chunk: JSON.parse on half a document
            // throws, and the collector fires as the pipe fills.
            onStreamFinished: {
                let report = null
                try {
                    report = JSON.parse(text)
                } catch (error) {
                    console.warn("Cannot parse the updates report:", error)
                    return
                }
                root.available = report.available === true
                if (!root.available)
                    return
                root.count = report.count ?? 0
                root.packages = report.packages ?? []
                root.updates = report.updates ?? []
                root.aur = report.aur === true
                root.tool = report.tool ?? ""
                if (report.manager === "apt")
                    PackagesService.manager = report.manager
                root.checkedAt = Date.now()
            }
        }
    }
}

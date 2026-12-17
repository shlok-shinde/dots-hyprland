pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Simple polled resource usage service with RAM, Swap, and CPU usage.
 */
Singleton {
    id: root
	property real memoryTotal: 1
	property real memoryFree: 0
	property real memoryUsed: memoryTotal - memoryFree
    property real memoryUsedPercentage: memoryUsed / memoryTotal
    property real swapTotal: 1
	property real swapFree: 0
	property real swapUsed: swapTotal - swapFree
    property real swapUsedPercentage: swapTotal > 0 ? (swapUsed / swapTotal) : 0
    property real cpuUsage: 0
    property var previousCpuStats

    // The NVIDIA GPU (nvidia branch). Read only while an app is using it: reading it
    // (nvidia-smi) wakes it and keeps it awake, which would cost battery for nothing
    property bool gpuPresent: false   // an NVIDIA GPU with its driver
    property bool gpuAvailable: false // being read: awake and in use
    property real gpuUsage: 0
    property string gpuName: ""
    property real gpuVramUsed: 0      // MiB
    property real gpuVramTotal: 0
    property string gpuUsers: ""      // the apps using it, e.g. "steam,llama-server"

    property string maxAvailableMemoryString: kbToGbString(ResourceUsage.memoryTotal)
    property string maxAvailableSwapString: kbToGbString(ResourceUsage.swapTotal)
    property string maxAvailableCpuString: "--"

    readonly property int historyLength: Config?.options.resources.historyLength ?? 60
    property list<real> cpuUsageHistory: []
    property list<real> memoryUsageHistory: []
    property list<real> swapUsageHistory: []
    property list<real> gpuUsageHistory: []

    function kbToGbString(kb) {
        return (kb / (1024 * 1024)).toFixed(1) + " GB";
    }

    function updateMemoryUsageHistory() {
        memoryUsageHistory = [...memoryUsageHistory, memoryUsedPercentage]
        if (memoryUsageHistory.length > historyLength) {
            memoryUsageHistory.shift()
        }
    }
    function updateSwapUsageHistory() {
        swapUsageHistory = [...swapUsageHistory, swapUsedPercentage]
        if (swapUsageHistory.length > historyLength) {
            swapUsageHistory.shift()
        }
    }
    function updateCpuUsageHistory() {
        cpuUsageHistory = [...cpuUsageHistory, cpuUsage]
        if (cpuUsageHistory.length > historyLength) {
            cpuUsageHistory.shift()
        }
    }
    function updateGpuUsageHistory() {
        gpuUsageHistory = [...gpuUsageHistory, gpuAvailable ? gpuUsage : 0]
        if (gpuUsageHistory.length > historyLength) {
            gpuUsageHistory.shift()
        }
    }
    function updateHistories() {
        updateMemoryUsageHistory()
        updateSwapUsageHistory()
        updateCpuUsageHistory()
        if (gpuPresent) updateGpuUsageHistory()
    }

	Timer {
		interval: 1
        running: true 
        repeat: true
		onTriggered: {
            // Reload files
            fileMeminfo.reload()
            fileStat.reload()
            if (!gpuStateProc.running) gpuStateProc.running = true

            // Parse memory and swap usage
            const textMeminfo = fileMeminfo.text()
            memoryTotal = Number(textMeminfo.match(/MemTotal: *(\d+)/)?.[1] ?? 1)
            memoryFree = Number(textMeminfo.match(/MemAvailable: *(\d+)/)?.[1] ?? 0)
            swapTotal = Number(textMeminfo.match(/SwapTotal: *(\d+)/)?.[1] ?? 1)
            swapFree = Number(textMeminfo.match(/SwapFree: *(\d+)/)?.[1] ?? 0)

            // Parse CPU usage
            const textStat = fileStat.text()
            const cpuLine = textStat.match(/^cpu\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)/)
            if (cpuLine) {
                const stats = cpuLine.slice(1).map(Number)
                const total = stats.reduce((a, b) => a + b, 0)
                const idle = stats[3]

                if (previousCpuStats) {
                    const totalDiff = total - previousCpuStats.total
                    const idleDiff = idle - previousCpuStats.idle
                    cpuUsage = totalDiff > 0 ? (1 - idleDiff / totalDiff) : 0
                }

                previousCpuStats = { total, idle }
            }

            root.updateHistories()
            interval = Config.options?.resources?.updateInterval ?? 3000
        }
	}

	FileView { id: fileMeminfo; path: "/proc/meminfo" }
    FileView { id: fileStat; path: "/proc/stat" }

    Process {
        id: findCpuMaxFreqProc
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        command: ["bash", "-c", "lscpu | grep 'CPU max MHz' | awk '{print $4}'"]
        running: true
        stdout: StdioCollector {
            id: outputCollector
            onStreamFinished: {
                root.maxAvailableCpuString = (parseFloat(outputCollector.text) / 1000).toFixed(0) + " GHz"
            }
        }
    }

    // Every tick, a look that doesn't wake the GPU (sysfs and /proc only): is there an
    // NVIDIA GPU, is it awake, and which of your apps have it open (a game, an AI
    // model, prime-run...). nvidia-smi only runs while one does; an awake GPU that no
    // app holds is about to sleep, and reading it would keep it up. (Other users' and
    // root's apps can't be seen from here: for those the chip says "off".)
    Process {
        id: gpuStateProc
        environment: ({ LANG: "C", LC_ALL: "C" })
        command: ["bash", "-c", `
            d=$(ls -d /sys/bus/pci/drivers/nvidia/0000:* 2>/dev/null | head -1)
            [ -n "$d" ] || { echo "none -"; exit 0; }
            st=$(cat "$d/power/runtime_status" 2>/dev/null)
            # asleep: nothing holds it (a holder keeps it awake), so no need to look through the processes
            [ "$st" = suspended ] && { echo "suspended -"; exit 0; }
            u=$(find /proc/[0-9]*/fd -maxdepth 1 -lname '/dev/nvidia[0-9]*' -printf '%h\\n' 2>/dev/null \\
                | cut -d/ -f3 | sort -u | while read -r p; do cat "/proc/$p/comm" 2>/dev/null; done \\
                | grep -vx nvidia-smi | sort -u | paste -sd,)
            echo "$st \${u:--}"`]
        stdout: StdioCollector {
            onStreamFinished: {
                const [state, users] = (text || "").trim().split(" ");
                root.gpuPresent = state !== "none" && state !== "";
                root.gpuUsers = users && users !== "-" ? users : "";
                const read = state === "active" && root.gpuUsers.length > 0;
                if (read === gpuPollTimer.running) return;
                gpuPollTimer.running = read;
                if (read) {
                    if (!gpuPollProc.running) gpuPollProc.running = true; // a reading now
                } else {
                    root.gpuAvailable = false;
                    root.gpuUsage = 0;
                    root.gpuVramUsed = 0;
                }
            }
        }
    }

    Timer {
        id: gpuPollTimer
        interval: Config.options?.resources?.gpuUpdateInterval ?? 1000
        repeat: true
        onTriggered: if (!gpuPollProc.running) gpuPollProc.running = true
    }

    Process {
        id: gpuPollProc
        environment: ({ LANG: "C", LC_ALL: "C" })
        command: ["nvidia-smi", "--query-gpu=utilization.gpu,name,memory.used,memory.total", "--format=csv,noheader,nounits"]
        stdout: StdioCollector {
            onStreamFinished: {
                // "53, NVIDIA GeForce RTX 2050, 2679, 4096"
                const parts = (text || "").trim().split("\n")[0].split(",").map(part => part.trim());
                const usage = parseFloat(parts[0]);
                if (!gpuPollTimer.running || isNaN(usage) || usage < 0 || usage > 100) {
                    root.gpuAvailable = false;
                    return;
                }
                root.gpuUsage = usage / 100;
                root.gpuName = parts[1] ?? "";
                root.gpuVramUsed = parseFloat(parts[2]) || 0;
                root.gpuVramTotal = parseFloat(parts[3]) || 0;
                root.gpuAvailable = true;
            }
        }
    }
}

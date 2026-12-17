pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell

/**
 * The bar's resource chips: which there are, their order and when each shows.
 * Settings > Bar > Resources sets them (bar.resources in the config).
 */
Singleton {
    id: root

    readonly property var all: [
        { id: "memory", name: Translation.tr("Memory"), icon: "memory" },
        { id: "swap", name: Translation.tr("Swap"), icon: "swap_horiz" },
        { id: "cpu", name: "CPU", icon: "planner_review" },
        { id: "gpu", name: "GPU", icon: "videogame_asset" }, // NVIDIA (nvidia branch)
        { id: "vram", name: "VRAM", icon: "storage" }, // its video memory
    ]
    readonly property var options: Config.options.bar.resources

    // The saved order, then the chips it doesn't name (one an update brought)
    readonly property list<string> order: {
        const known = root.all.map(chip => chip.id);
        const saved = Array.from(root.options.order ?? []).filter(id => known.includes(id));
        return [...saved, ...known.filter(id => !saved.includes(id))];
    }

    function chip(id) {
        return root.all.find(chip => chip.id === id) ?? null;
    }
    function alwaysKey(id) {
        return `alwaysShow${id.charAt(0).toUpperCase()}${id.slice(1)}`;
    }

    // "always", "auto" (only while no media plays, to leave the room to it) or "off"
    function mode(id) {
        if (Array.from(root.options.hidden ?? []).includes(id)) return "off";
        return (root.options[root.alwaysKey(id)] ?? true) ? "always" : "auto";
    }
    function setMode(id, mode) {
        const hidden = Array.from(root.options.hidden ?? []).filter(other => other !== id);
        if (mode === "off") hidden.push(id);
        else root.options[root.alwaysKey(id)] = mode === "always";
        root.options.hidden = hidden;
    }
    function move(id, step) {
        const order = root.order.slice();
        const from = order.indexOf(id);
        const to = from + step;
        if (from < 0 || to < 0 || to >= order.length) return;
        order.splice(from, 1);
        order.splice(to, 0, id);
        root.options.order = order;
    }

    // The percentage from which a chip turns red
    function threshold(id) {
        return root.options[`${id}WarningThreshold`] ?? 90;
    }
    function setThreshold(id, value) {
        root.options[`${id}WarningThreshold`] = value;
    }

    // What a chip shows now: value (0-1), text instead of the percentage, whether
    // this computer has it, and whether it's empty (swap nothing is in)
    function reading(id) {
        switch (id) {
        case "memory":
            return { value: ResourceUsage.memoryUsedPercentage, present: true };
        case "swap":
            return { value: ResourceUsage.swapUsedPercentage, present: ResourceUsage.swapTotal > 1, idle: ResourceUsage.swapUsedPercentage <= 0 };
        case "cpu":
            return { value: ResourceUsage.cpuUsage, present: true };
        case "gpu": // "off" while it sleeps: it's read only while an app uses it
            return { value: ResourceUsage.gpuAvailable ? ResourceUsage.gpuUsage : 0, text: ResourceUsage.gpuAvailable ? "" : "off", present: ResourceUsage.gpuPresent };
        case "vram":
            return { value: ResourceUsage.gpuAvailable && ResourceUsage.gpuVramTotal > 0 ? ResourceUsage.gpuVramUsed / ResourceUsage.gpuVramTotal : 0, text: ResourceUsage.gpuAvailable ? "" : "off", present: ResourceUsage.gpuPresent };
        }
        return { value: 0, present: false };
    }

    // Whether the horizontal bar shows a chip now
    function shownInBar(id, mediaPlaying, showAll) {
        const reading = root.reading(id);
        const mode = root.mode(id);
        if (!reading.present || mode === "off") return false;
        return (mode === "always" && !reading.idle) || !mediaPlaying || showAll;
    }
}

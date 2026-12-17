import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.functions as CF

/**
 * The settings app's search index. It reads the pages' own QML, so every
 * setting a page shows is found without a list to keep up to date: each
 * labelled control (a switch, a slider, a choice, a section...) is an entry,
 * with the section it's in, its tooltip, and its choices as extra words.
 * The shortcuts come from Hyprland, as on the Shortcuts page.
 */
Item {
    id: root
    visible: false

    required property var pages     // settings.qml's pages: { name, icon, component }
    property var fileEntries: []    // per page: the entries read from its file
    readonly property var entries: {
        const all = [];
        for (let i = 0; i < root.pages.length; i++) {
            all.push({ page: i, label: root.pages[i].name, icon: root.pages[i].icon, section: "", subsection: "", keywords: [], description: "", isPage: true });
            for (const entry of (root.fileEntries[i] ?? [])) all.push(entry);
        }
        const shortcutsPage = root.pages.findIndex(page => page.component.endsWith("ShortcutsConfig.qml"));
        if (shortcutsPage >= 0) {
            for (const bind of ShortcutSettings.defaults) {
                if (!bind.description) continue;
                const split = bind.description.indexOf(":");
                all.push({
                    page: shortcutsPage,
                    label: split > 0 ? bind.description.slice(split + 1).trim() : bind.description,
                    section: split > 0 ? bind.description.slice(0, split).trim() : "",
                    subsection: "",
                    icon: "keyboard",
                    keywords: [Translation.tr("shortcut"), Translation.tr("keybind")],
                    description: "",
                    keys: bind.keys,
                    raw: true // Hyprland's text, not a translation key
                });
            }
        }
        return all;
    }

    Instantiator {
        model: root.pages
        delegate: FileView {
            required property int index
            required property var modelData
            path: Quickshell.shellPath(modelData.component)
            blockLoading: true
            onLoaded: {
                const list = root.fileEntries.slice();
                list[index] = root.parsePage(index, text());
                root.fileEntries = list;
            }
        }
    }

    // A label's text as shown: the translation of what the file says
    function shown(entry, text) {
        return entry.raw ? text : Translation.tr(text);
    }

    // Reads a page file's labelled objects. Tracks the objects by their braces
    // (strings and comments skipped), and the Translation.tr("...") text of
    // their properties.
    function parsePage(page, source) {
        const labelProps = ["text", "title", "mainText", "buttonText", "placeholderText"];
        const optionProps = ["displayName", "title", "name", "text", "mainText"];
        const iconProps = ["buttonIcon", "icon", "materialIcon"];
        const found = [];
        const stack = [];
        const token = /(\w+)\s*:\s*Translation\.tr\(\s*(?:"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)')\s*\)|(\w+)\s*:\s*"([^"\\\n]*)"|([A-Z][\w.]*)\s*\{|\{|\}|\/\/[^\n]*|\/\*[\s\S]*?\*\/|"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'|`(?:[^`\\]|\\.)*`/g;
        let match;

        function context(from) {
            const result = { section: "", subsection: "" };
            for (let i = from; i >= 0; i--) {
                const frame = stack[i];
                if (frame.type === "ContentSubsection" && !result.subsection && !result.section) result.subsection = frame.props.title ?? "";
                if (frame.type === "ContentSection" && !result.section) result.section = frame.props.title ?? "";
            }
            return result;
        }
        function namedAncestor() {
            for (let i = stack.length - 1; i >= 0; i--)
                if (stack[i].type) return stack[i];
            return null;
        }

        while ((match = token.exec(source)) !== null) {
            const top = stack[stack.length - 1];
            if (match[1] !== undefined) { // prop: Translation.tr("...") or ('...')
                if (top && !(match[1] in top.props)) top.props[match[1]] = (match[2] ?? match[3]).replace(/\\(.)/g, "$1");
            } else if (match[4] !== undefined) { // prop: "plain string"
                if (top && iconProps.includes(match[4]) && !top.icon) top.icon = match[5];
            } else if (match[6] !== undefined) {
                stack.push({ type: match[6], props: {}, keywords: [], description: "", icon: "" });
            } else if (match[0] === "{") {
                stack.push({ type: null, props: {}, keywords: [], description: "", icon: "" });
            } else if (match[0] === "}") {
                const frame = stack.pop();
                if (!frame) continue;
                const parent = namedAncestor();
                if (frame.type === "StyledToolTip") {
                    if (parent && frame.props.text) parent.description = frame.props.text;
                    continue;
                }
                if (frame.props.tooltip) frame.description = frame.props.tooltip;
                let label = "";
                if (frame.type) {
                    label = labelProps.map(p => frame.props[p]).find(v => v) ?? "";
                } else {
                    label = optionProps.map(p => frame.props[p]).find(v => v) ?? "";
                    // a choice of a control: one of its words. Otherwise (a list on
                    // the page itself, like the default apps) an entry of its own
                    if (label && parent && parent.type !== "ContentPage" && stack.length > 1) {
                        parent.keywords.push(label);
                        continue;
                    }
                }
                // No label (a row, a choice list): its words and tooltip belong
                // to the label just before it ("AI" over its choices), else to
                // what holds it
                if (!label && frame.type && parent) {
                    const owner = parent.lastEntry ?? parent;
                    for (const word of frame.keywords) owner.keywords.push(word);
                    owner.description = owner.description || frame.description;
                    continue;
                }
                if (!label || /%\d/.test(label)) continue; // "Back to %1": filled in at run time
                if (label.length <= 3 && label === label.toLowerCase()) continue; // "at" in "suspend at 5 %"
                // A paragraph explains its section; it isn't a setting
                if (label.length > 70) {
                    if (parent) parent.description = parent.description || label;
                    continue;
                }
                const where = context(stack.length - 1);
                const entry = {
                    page: page,
                    label: label,
                    section: frame.type === "ContentSection" ? "" : where.section,
                    subsection: frame.type === "ContentSubsection" ? "" : where.subsection,
                    icon: frame.icon || frame.props.icon || "",
                    keywords: frame.keywords,
                    description: frame.description,
                    isSection: frame.type === "ContentSection" // lit by its heading only; a subsection with its controls
                };
                found.push(entry);
                if (parent) parent.lastEntry = entry;
            }
        }
        // The same label twice in one place: keep one
        const seen = {};
        return found.filter(entry => {
            const key = `${entry.label}|${entry.section}|${entry.subsection}`;
            if (seen[key]) return false;
            seen[key] = true;
            return true;
        });
    }

    // Best matches first: a label that is the query, starts with it, has all
    // its words; then the words found in its choices, tooltip or section
    function search(query) {
        const q = query.trim().toLowerCase();
        if (q.length === 0) return [];
        const words = q.split(/\s+/);
        const results = [];
        for (const entry of root.entries) {
            const label = root.shown(entry, entry.label).toLowerCase();
            const english = entry.label.toLowerCase();
            const section = [entry.section, entry.subsection].filter(s => s).map(s => root.shown(entry, s)).join(" ").toLowerCase();
            const extra = entry.keywords.map(k => root.shown(entry, k)).join(" ").toLowerCase();
            const description = entry.description ? root.shown(entry, entry.description).toLowerCase() : "";
            const page = root.pages[entry.page].name.toLowerCase();
            const everything = `${label} ${english} ${section} ${extra} ${description} ${page}`;
            if (!words.every(word => everything.includes(word))) continue;

            let score = 0;
            if (label === q || english === q) score = 100;
            else if (label.startsWith(q) || english.startsWith(q)) score = 85;
            else if (label.includes(q) || english.includes(q)) score = 70;
            else if (words.every(word => label.includes(word) || english.includes(word))) score = 60;
            else if (words.some(word => label.includes(word) || english.includes(word))) score = 40;
            else if (words.every(word => extra.includes(word))) score = 35;
            else if (words.every(word => section.includes(word))) score = 25;
            else score = 10;
            if (entry.isPage) score += 4;
            else if (entry.isSection) score += 2;
            if (entry.raw) score -= 3; // settings before shortcuts of the same name
            results.push({ entry: entry, score: score });
        }
        results.sort((a, b) => b.score - a.score || a.entry.page - b.entry.page);
        return results.slice(0, 60).map(result => result.entry);
    }

    // Where an entry is: "Interface › Dock"
    function breadcrumb(entry) {
        const parts = [root.pages[entry.page].name];
        if (entry.section) parts.push(root.shown(entry, entry.section));
        if (entry.subsection) parts.push(root.shown(entry, entry.subsection));
        return parts.join("  ›  ");
    }
}

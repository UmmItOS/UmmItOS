import Quickshell
import Quickshell.Io
import QtQuick
import ".."

// One provider's file, which claude-ds or claude-glm reads (script/misc/), as Settings → Agent shows and changes it.
Scope {
    id: root

    // "ds" or "glm": the file's and the command's name. Fixed for each instance, so a key cannot land in the other file.
    required property string name
    // The models offered, and what a new file starts from.
    required property var models
    required property var defaults
    readonly property string file: (Quickshell.env("XDG_CONFIG_HOME") || Settings.home + "/.config") + "/ummitos/claude-" + root.name + ".conf"
    // The file's text; it holds the key, which no field shows again.
    property string text: ""
    readonly property var values: root.parse(root.text)
    // The last write failed, so what the page shows is not in the file.
    property bool failed: false
    readonly property bool tokenSaved: (root.values.ANTHROPIC_AUTH_TOKEN ?? "") !== ""
    // NAME=value lines; a later line wins, one pair of quotes comes off. The same rules as the script.
    function parse(text: string): var {
        const out = {};
        for (const line of text.split("\n")) {
            const bare = line.replace(/\r$/, "");
            const cut = bare.indexOf("=");
            if (cut < 1 || bare.startsWith("#"))
                continue;
            let value = bare.slice(cut + 1);
            if (value.length > 1 && value.startsWith("\"") && value.endsWith("\""))
                value = value.slice(1, -1);
            out[bare.slice(0, cut)] = value;
        }
        return out;
    }

    // The known choices, and the saved one when it was typed into the file by hand.
    function choices(known: var, current: string): var {
        return current === "" || known.indexOf(current) >= 0 ? known : known.concat([current]);
    }

    // The text with `changes` made: lines replaced where they are, new ones at the end, "" removes. The rest is kept.
    function compose(text: string, changes: var): string {
        const done = {};
        const out = [];
        for (const line of text.split("\n")) {
            const cut = line.indexOf("=");
            const name = cut < 1 || line.startsWith("#") ? "" : line.slice(0, cut);
            if (!Object.prototype.hasOwnProperty.call(changes, name)) {
                out.push(line);
            } else if (!done[name]) {
                done[name] = true;
                if (changes[name] !== "")
                    out.push(name + "=" + changes[name]);
            }
        }
        while (out.length && out[out.length - 1] === "")
            out.pop();
        for (const name in changes) {
            if (!done[name] && changes[name] !== "")
                out.push(name + "=" + changes[name]);
        }
        return out.length ? out.join("\n") + "\n" : "";
    }

    // Why a value cannot be saved, in English for I18n.t, or "".
    function problem(name: string, value: string): string {
        if (name === "ANTHROPIC_BASE_URL")
            return /^https:\/\/[^\s"'\/]+[^\s"']*$/.test(value) ? "" : "The address must start with https://.";
        if (name === "ANTHROPIC_AUTH_TOKEN")
            return /^[A-Za-z0-9._-]{8,200}$/.test(value) ? "" : "That does not look like a key.";
        if (name === "CLAUDE_CODE_AUTO_COMPACT_WINDOW")
            return /^[1-9][0-9]{2,8}$/.test(value) ? "" : "Use a whole number of tokens.";
        return /^[^\s"'\x00-\x1f]{1,100}$/.test(value) ? "" : "Use one word, without spaces or quotes.";
    }

    // Saves one value under every name given. Returns why not, or "".
    function set(names: var, value: string): string {
        const v = value.trim();
        const why = root.problem(names[0], v);
        if (why !== "")
            return why;
        const changes = {};
        for (const name of names)
            changes[name] = v;
        root.write(root.compose(root.text === "" ? root.compose("", root.defaults) : root.text, changes));
        return "";
    }

    function clearToken(): void {
        root.write(root.compose(root.text, {
            ANTHROPIC_AUTH_TOKEN: ""
        }));
    }

    function write(next: string): void {
        root.text = next;
        saver.pending = true;
        if (!saver.running)
            saver.save();
    }

    FileView {
        id: view

        path: root.file
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            if (!saver.running)
                root.text = text();
        }
        onLoadFailed: {
            if (!saver.running)
                root.text = "";
        }
    }

    // Through stdin so no process list shows the key, readable by this user only, and whole or not at all.
    Process {
        id: saver

        property bool pending: false

        function save(): void {
            pending = false;
            stdinEnabled = true;
            running = true;
        }

        command: ["sh", "-c", 'umask 077; mkdir -p "${1%/*}" && cat > "$1.new" && mv "$1.new" "$1"', "sh", root.file]
        onStarted: {
            write(root.text);
            stdinEnabled = false;
        }
        onExited: code => {
            root.failed = code !== 0;
            if (pending)
                save();
            else if (root.failed)
                // Show what the file really holds again.
                view.reload();
        }
    }
}

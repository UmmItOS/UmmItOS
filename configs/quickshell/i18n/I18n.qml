pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property string lang: "en"

    readonly property var languages: [
        {
            code: "en",
            name: "English"
        },
        {
            code: "zh-HK",
            name: "廣東話"
        },
        {
            code: "zh-TW",
            name: "台灣華語"
        }
    ]

    property var words: ({})
    readonly property var locale: lang === "en" ? Qt.locale() : Qt.locale(lang.replace("-", "_"))

    function t(text: string): string {
        return root.words[text] ?? text;
    }

    function set(code: string): void {
        lang = code;
        saved.setText(code + "\n");
    }

    FileView {
        id: saved

        onLoaded: {
            const code = text().trim();
            if (root.languages.some(l => l.code === code))
                root.lang = code;
        }

        path: Quickshell.statePath("language.txt")
        blockLoading: true
        printErrors: false
        blockWrites: false
    }

    FileView {
        onLoaded: {
            try {
                root.words = JSON.parse(text());
            } catch (e) {
                console.warn("i18n: " + root.lang + ".json is not valid JSON: " + e);
                root.words = {};
            }
        }

        onLoadFailed: root.words = {}

        onPathChanged: if (path === "")
            root.words = {}

        path: root.lang === "en" ? "" : Qt.resolvedUrl(root.lang + ".json").toString().replace("file://", "")
        blockLoading: true
    }
}

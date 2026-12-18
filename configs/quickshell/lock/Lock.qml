pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import QtQuick
import QtMultimedia
import ".."

Singleton {
    id: root

    property bool locked: false
    property bool previewing: false
    readonly property bool shown: locked || previewing

    property bool unlocking: false

    property bool checking: false
    property bool failed: false
    property int attempts: 0
    property bool intruder: false
    property var cameraView: null
    readonly property bool recording: camera.item?.recorder.recorderState === MediaRecorder.RecordingState
    property bool filming: false
    readonly property bool sirenOn: intruder && shown
    property string intruderAt: ""
    property string pending: ""
    property bool checkLocked: false

    property bool hasFace: false
    readonly property url face: hasFace ? "file://" + Quickshell.env("HOME") + "/.face" : Qt.resolvedUrl("avatar.webp")

    readonly property string shotDir: Quickshell.env("XDG_RUNTIME_DIR") + "/ummitos-lock"
    property int shot: 0
    property bool preparing: false
    property bool captured: false

    signal wrong

    function shotOf(screenName: string): string {
        return "file://" + shotDir + "/" + screenName + ".ppm?" + shot;
    }

    function capture(then: var): void {
        preparing = true;
        captured = false;
        grab.then = then;
        const pic = Wake.dark > 0 && Wake.shot > 0 ? 'cp "' + Wake.shotDir + '/$o.ppm"' : 'timeout 2 grim -t ppm -o "$o"';
        grab.command = ["sh", "-c", 'mkdir -p -m 700 "$1" && d="$1" && shift && ok=0 && for o; do ' + pic + ' "$d/$o.ppm" || ok=1; done; exit $ok', "sh", shotDir, ...Quickshell.screens.map(s => s.name)];
        grab.running = true;
    }

    function lock(): void {
        if (locked && unlocking) {
            release.stop();
            unlocking = false;
            return;
        }
        if (locked)
            return;
        failed = false;
        attempts = 0;
        intruder = false;
        const take = () => {
            release.stop();
            unlocking = false;
            locked = true;
        };
        if (preparing)
            grab.then = take;
        else
            capture(take);
    }

    function preview(): void {
        if (previewing) {
            previewing = false;
            intruder = false;
            stopClip();
        }
        else if (!preparing)
            capture(() => previewing = true);
    }

    function readyCheck(): void {
        if (!preparing || !captured)
            return;
        for (let i = 0; i < preload.count; i++) {
            const s = preload.objectAt(i)?.status;
            if (s !== Image.Ready && s !== Image.Error)
                return;
        }
        waitLimit.stop();
        release2();
    }

    function release2(): void {
        preparing = false;
        const next = grab.then;
        grab.then = null;
        next?.();
    }

    function submit(password: string): void {
        if (checking || password === "")
            return;
        pending = password;
        checking = true;
        checkLocked = locked;
        failed = false;
        if (!pam.start())
            fail();
    }

    function fail(): void {
        if (!checking)
            return;
        checking = false;
        pending = "";
        failed = true;
        attempts++;
        wrong();
        if (attempts === 2) {
            intruder = true;
            intruderAt = Qt.formatDateTime(new Date(), "HH:mm:ss");
            intruderShot.preview = false;
            intruderShot.running = true;
        }
    }

    function stopClip(): void {
        camera.item?.recorder.stop();
    }

    onSirenOnChanged: siren.running = sirenOn

    FileView {
        onLoaded: root.hasFace = true
        onLoadFailed: root.hasFace = false

        path: Quickshell.env("HOME") + "/.face"
        printErrors: false
    }

    Process {
        id: grab

        property var then: null

        onExited: code => {
            if (code !== 0) {
                root.shot = 0;
                root.release2();
                return;
            }
            root.shot++;
            root.captured = true;
            waitLimit.restart();
        }
    }

    Instantiator {
        id: preload

        model: Quickshell.screens

        Image {
            required property var modelData

            onStatusChanged: root.readyCheck()

            asynchronous: true
            cache: true
            source: root.captured && root.shot > 0 && (root.locked || root.preparing) ? root.shotOf(modelData.name) : ""
        }
    }

    Timer {
        id: waitLimit

        onTriggered: root.release2()

        interval: Theme.duration.lockWait
    }

    Process {
        id: forget

        command: ["rm", "-rf", root.shotDir]
    }

    Timer {
        id: release

        onTriggered: {
            root.locked = false;
            root.previewing = false;
            root.unlocking = false;
            forget.running = true;
        }

        interval: Theme.duration.expressiveDefaultSpatial
    }

    PamContext {
        id: pam

        onResponseRequiredChanged: {
            if (responseRequired) {
                respond(root.pending);
                root.pending = "";
            }
        }

        onCompleted: result => {
            if (result !== PamResult.Success)
                return root.fail();
            root.checking = false;
            if (root.checkLocked !== root.locked)
                return;
            root.failed = false;
            root.attempts = 0;
            root.intruder = false;
            root.stopClip();
            root.unlocking = true;
            release.restart();
        }

        onError: root.fail()

        configDirectory: Quickshell.shellDir + "/lock/pam"
        config: "password"
    }

    IpcHandler {
        function lock(): void {
            root.lock();
        }

        function isLocked(): bool {
            return root.locked;
        }

        function preview(): void {
            root.preview();
        }

        function alarm(): void {
            if (root.locked)
                return;
            root.intruder = true;
            root.intruderAt = Qt.formatDateTime(new Date(), "HH:mm:ss");
            intruderShot.preview = true;
            intruderShot.running = true;
            if (!root.previewing)
                root.preview();
        }

        target: "lock"
    }

    Process {
        id: siren

        onExited: if (root.sirenOn)
            Qt.callLater(() => siren.running = root.sirenOn)

        command: ["sh", "-c", 'while kill -0 $$ 2>/dev/null; do wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; v=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ | cut -d" " -f2); awk -v v="$v" -v f="$2" "BEGIN { exit !(v < f) }" && wpctl set-volume @DEFAULT_AUDIO_SINK@ "$2"; sleep 1; done & exec pw-play "$1"', "sh", Sounds.dir + "/intruder", String(Theme.lock.sirenVolume)]
    }

    Process {
        id: intruderShot

        property bool preview: false

        command: ["sh", "-c", 'd=$(readlink -f "$1"); for s in "$d/../../script/misc/intruder.sh" "$HOME/script/misc/intruder.sh"; do [ -x "$s" ] && exec "$s" "$2"; done', "sh", Quickshell.shellDir, preview ? "--preview" : ""]

        stdout: SplitParser {
            onRead: line => {
                const recorder = camera.item?.recorder;
                if (root.intruder && recorder && line !== "") {
                    recorder.outputLocation = "file://" + line;
                    recorder.record();
                    root.filming = true;
                    clipEnd.restart();
                }
            }
        }
    }

    Loader {
        id: camera

        active: root.intruder || root.filming

        sourceComponent: CaptureSession {
            camera: Camera {
                active: true
            }
            videoOutput: root.cameraView
            recorder: MediaRecorder {
                onRecorderStateChanged: {
                    if (recorderState !== MediaRecorder.StoppedState)
                        return;
                    root.filming = false;
                    if (intruderShot.preview)
                        Quickshell.execDetached(["rm", "-rf", Quickshell.env("XDG_RUNTIME_DIR") + "/ummitos-intruder-preview"]);
                }
            }
        }
    }

    Timer {
        id: clipEnd

        onTriggered: root.stopClip()

        interval: Theme.lock.clipLength
    }
}

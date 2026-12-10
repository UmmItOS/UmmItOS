pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    // The desktop's "animations" switch (GNOME's key, which GTK apps follow too); false means reduce motion.
    property bool reduceMotion: false
    // Set by services/PowerSave.qml: a low battery that is not charging.
    property bool powerSaving: false
    // No animation: the system asks for less, or the battery is low.
    readonly property bool calm: reduceMotion || powerSaving

    readonly property color bg: Qt.rgba(20 / 255, 20 / 255, 35 / 255, 0.72)
    readonly property color bgAlt: Qt.rgba(30 / 255, 25 / 255, 45 / 255, 0.82)
    // One step brighter than bgAlt, for a tray sitting on top of a panel.
    readonly property color bgTray: Qt.rgba(44 / 255, 37 / 255, 62 / 255, 0.78)
    // Saved from the bar's picker; accentText/accent2 derive from it.
    readonly property color defaultAccent: "#5003c0"
    property string savedAccent: ""
    readonly property color accent: /^#[0-9a-f]{6}([0-9a-f]{2})?$/i.test(savedAccent) ? savedAccent : defaultAccent
    readonly property color accentText: Qt.hsla(Math.max(0, accent.hslHue), Math.min(accent.hslSaturation, 0.86), 0.72, 1)
    readonly property color accent2: Qt.hsla(Math.max(0, accent.hslHue), accent.hslSaturation, 0.82, 1)
    // Text and icons drawn on an accent fill: ink on a light accent, fg on a dark one (WCAG luminance, 0.17 is where both contrast equally).
    readonly property color accentOn: luminance(accent) > 0.17 ? Qt.rgba(bg.r, bg.g, bg.b, 1) : fg
    // Ink over a panel on Hyprland's blur; lower shows more of it.
    readonly property real panelTint: 0.45
    // A card on a blurred panel: a faint sheen, not a fill.
    readonly property color glass: Qt.rgba(1, 1, 1, 0.04)
    readonly property color fg: "#e8e8f0"
    // About 7:1 over the panel; 0.45 sat on the 4.5:1 line and fell below it over a bright wallpaper.
    readonly property color dim: Qt.rgba(1, 1, 1, 0.7)
    readonly property color urgent: "#ff6b6b"
    readonly property color warn: "#ffc46b"
    readonly property color good: "#6bdf9a"
    // The window border's hues, darkened, for the cheat sheet ring.
    readonly property list<color> ring: ["#4a3d94", "#5a4f8c", "#12131b", "#2f4a7d"]

    readonly property string font: "SF Pro Text"
    readonly property string fontDisplay: "SF Pro Display"
    // Raw content and hex dumps, where columns must line up.
    readonly property string fontMono: "JetBrains Mono"
    // A lone Chinese glyph drawn large, in Hong Kong forms rather than whatever fallback Qt finds.
    readonly property string fontCjk: "Noto Sans CJK HK"

    // Material 3 scales, from caelestia-dots/shell tokens.hpp.
    readonly property QtObject rounding: QtObject {
        readonly property int extraSmall: 4
        readonly property int medium: 12
        readonly property int large: 16
        readonly property int largeIncreased: 20
        readonly property int extraLarge: 32
        readonly property int extraExtraLarge: 48
        readonly property int full: 1000
    }

    readonly property QtObject spacing: QtObject {
        // Optical nudge for text flush against a rounded edge.
        readonly property int hair: 2
        readonly property int extraSmall: 4
        readonly property int small: 8
        readonly property int medium: 12
        readonly property int large: 16
        readonly property int largeIncreased: 20
        readonly property int extraLarge: 32
    }

    readonly property QtObject fontSize: QtObject {
        readonly property int small: 12
        readonly property int smaller: 13
        readonly property int normal: 15
        readonly property int larger: 17
        readonly property int large: 21
        readonly property int extraLarge: 32
        // The launcher's query line, which is the whole of its chrome.
        readonly property int query: 54
        // The dashboard clock.
        readonly property int hero: 78
        // The OSD's number, which is the only thing on screen when it appears.
        readonly property int huge: 46
    }

    // Small labels want wider tracking and more weight.
    readonly property QtObject tracking: QtObject {
        readonly property real wide: 0.4
        readonly property real wider: 0.8
    }

    readonly property QtObject weight: QtObject {
        readonly property int light: 300
        readonly property int regular: 400
        readonly property int medium: 500
        readonly property int bold: 700
    }

    readonly property int barHeight: 44
    // Hyprland gaps_out (20) + border_size (3).
    readonly property int windowInset: 23
    // How far the waking line's soft light spills.
    readonly property int wakeGlow: 90
    // How wide the soft edge of the waking circle is.
    readonly property int wakeSoft: 320
    // The wake's haze: the screen before sleep, heavily blurred.
    readonly property int wakeBlur: 64
    // How dark the waking picture starts, before it brightens to the screen.
    readonly property real wakeDim: 0.3

    // How far a pressed control sinks under the finger.
    readonly property real pressScale: 0.92
    // Where an opening surface grows from, as a fraction of its full size.
    readonly property real popScale: 0.94
    // The "Activate Linux" joke's grey: how much of the text colour shows.
    readonly property real activateOpacity: 0.45
    // A control that cannot be used right now.
    readonly property real disabledOpacity: 0.4
    // A countdown number lands from this size.
    readonly property real landScale: 1.6
    // How out of focus a surface is when it starts to arrive (MotionBlur).
    // None when the system asks for less motion: things fade in sharp.
    readonly property int motionBlur: calm ? 0 : 40
    // Pointer travel under this is jitter, not a move.
    readonly property int pointerSlop: 2
    // How far a small target's click area reaches past what it draws.
    readonly property int hitSlop: 4
    // A divider's thickness.
    readonly property int hairline: 1
    // A window's size before it knows its screen.
    readonly property size fallbackScreen: Qt.size(1920, 1080)

    // Qt.lighter() on a Surface's top edge; larger surfaces take less, or it shows as a band.
    readonly property QtObject lift: QtObject {
        readonly property real card: 1.22
        readonly property real panel: 1.12
        readonly property real sheet: 1.1
        readonly property real osd: 1.3
        // Where the lift has faded into the tone.
        readonly property real reach: 0.6
    }

    // Scrim alphas behind full-screen surfaces.
    readonly property QtObject shade: QtObject {
        readonly property real light: 0.45
        readonly property real normal: 0.5
        readonly property real heavy: 0.78
        // The preview's backdrop where the screen has no window.
        readonly property real stage: 0.94
        // A card inside a glass panel.
        readonly property real card: 0.35
        // Outside a screenshot selection.
        readonly property real outside: 0.6
    }

    // A live indicator's breath.
    readonly property QtObject pulse: QtObject {
        // How far a blinking icon dims.
        readonly property real charging: 0.35
        readonly property real recording: 0.3
        readonly property real haloScale: 1.8
        readonly property real haloOpacity: 0.35
    }

    readonly property QtObject icon: QtObject {
        // An app's own icon beside its notification, at caption size.
        readonly property int tiny: 16
        readonly property int small: 20
        // Tray icons: the size SNI items are drawn for.
        readonly property int tray: 22
        readonly property int normal: 24
        readonly property int large: 30
        readonly property int extraLarge: 46
        readonly property int huge: 52
        // Launcher tiles, where the icon is the content.
        readonly property int app: 112
        // Material Symbols GRAD: a lighter stroke, which reads right on a dark ground.
        readonly property int grade: -25
    }

    // How far in from a wallpaper card's edge its picture fades out, so no edge shows.
    readonly property int cardFeather: 56
    // The desktop now-playing card: the cover, how far it swells with the beat, the live bars and the title's scroll.
    readonly property QtObject media: QtObject {
        readonly property int art: 64
        readonly property real beat: 0.07
        readonly property int bars: 5
        readonly property int barWidth: 4
        readonly property int barMax: 26
        readonly property int barMin: 3
        // Pixels per second the overflowing title moves, and the pause at each end.
        readonly property int scrollSpeed: 40
        readonly property int scrollPause: 1600
        // How wide the soft edge of a scrolling title is, where text runs on beyond it.
        readonly property int fade: 24
        readonly property int progress: 3
        // How far a new track's text rises in from.
        readonly property int rise: 10
    }

    // A desktop widget's width (a medium macOS widget).
    readonly property int widgetWidth: 340

    // The countdown (services/Countdown.qml, desktop/CountdownCard.qml).
    readonly property QtObject countdown: QtObject {
        // Seconds before the start at which a notice is sent: a day, an hour, ten minutes.
        readonly property var leads: [86400, 3600, 600]
        // How often the countdown moves, in ms.
        readonly property int tick: 20000
        readonly property int titleMax: 80
    }

    // Power saving (services/PowerSave.qml).
    readonly property QtObject powerSave: QtObject {
        // Points above the limit at which animations come back.
        readonly property int margin: 5
        // Degrees below the heat limit at which they come back.
        readonly property int cooldown: 10
        // How often the temperature is read, in ms.
        readonly property int heatPoll: 10000
    }

    // The audio spectrum (services/Cava.qml): frames a second, a bar needs no more.
    readonly property QtObject cava: QtObject {
        readonly property int framerate: 30
    }

    // The Claude Code usage card (desktop/ClaudeCard.qml).
    readonly property QtObject claude: QtObject {
        // How often the countdown to a reset moves on, in ms.
        readonly property int tick: 30000
        // Percent used at which a bar turns amber, then red.
        readonly property int warn: 75
        readonly property int high: 90
        readonly property int bar: 8
    }

    // The DeepSeek card's balance graph (desktop/DeepSeekChart.qml).
    readonly property QtObject deepseek: QtObject {
        readonly property int chartHeight: 56
        // Days of readings kept and drawn.
        readonly property int days: 7
        // Seconds after which an unchanged balance is recorded again, so a flat line still has points.
        readonly property int keepEvery: 3600
    }
    // The longest line a hover list shows before it elides.
    readonly property int tipWidth: 420

    // The frame-rate counter (desktop/FpsMeter.qml).
    readonly property QtObject fps: QtObject {
        // How often the number is read, in ms.
        readonly property int interval: 500
    }

    // The heavy process warning (services/ProcWatch.qml): % of the whole machine, and samples in a row.
    readonly property QtObject hog: QtObject {
        readonly property int cpu: 50
        readonly property int gpu: 80
        readonly property int samples: 3
    }

    // The lecture pen (draw/).
    readonly property QtObject draw: QtObject {
        readonly property var widths: [3, 6, 12]
        // A highlighter is this much wider than the pen, and see-through.
        readonly property real highlightWidth: 4
        readonly property real highlightAlpha: 0.35
        readonly property real zoomMax: 6
        readonly property real zoomStep: 1.15
        // Touchpad scroll arrives in pixels; this many make one zoom step.
        readonly property real scrollPixels: 40
        // Zoom steps per keypress.
        readonly property int keySteps: 3
        // The toolbar steps back while a stroke is drawn.
        readonly property real toolbarDrawing: 0.2
    }

    // The QR scanner (scan/).
    readonly property QtObject scan: QtObject {
        // How far the highlight reaches past a code's edge.
        readonly property int reach: 12
        // A code's label, at most.
        readonly property int card: 340
        // The detail panel beside the codes.
        readonly property int panel: 500
        // The code's own picture in the panel: at least this tall, else this share of the panel's height.
        readonly property int picture: 168
        readonly property real pictureShare: 0.2
        // Past this many bytes the hex dump stops and says how many are left.
        readonly property int hexBytes: 512
        readonly property int hexColumns: 8
        // The accent wash over a code, at rest and when picked.
        readonly property real tint: 0.14
        readonly property real tintPeak: 0.3
    }

    // The settings panel (settings/).
    readonly property QtObject settings: QtObject {
        readonly property int width: 940
        readonly property int sidebar: 190
        // A setting's control column, so every chooser lines up.
        readonly property int choice: 320
        // How far a page travels as it leaves and the next one arrives.
        readonly property int pageShift: 24
    }

    readonly property QtObject control: QtObject {
        // A list row in a flyout or the clipboard.
        readonly property int row: 46
        // A text field or an action chip.
        readonly property int field: 34
        // A round icon button.
        readonly property int button: 40
        // A tray app's right-click menu.
        readonly property int menu: 300
        // A small centred dialog (the recording one).
        readonly property int dialog: 420
        // A pill-shaped button or search field.
        readonly property int pill: 44
        // Room for a live number ("12.4 M", "100 %") so it does not jitter.
        readonly property int readout: 46
        // A notification's preview image.
        readonly property int thumbWidth: 120
        readonly property int thumbHeight: 68
        readonly property int toggleKnob: 20
        readonly property int toggleInset: 3
        readonly property int slider: 28
        readonly property int sliderTrack: 8
        readonly property int sliderKnob: 16
        // A bar dropdown; the height is for one that does not hug its content.
        readonly property int flyout: 380
        readonly property int flyoutHeight: 420
    }

    readonly property QtObject bar: QtObject {
        // The little cover with audio bars beside the clock: the cover, the gap to the bars, how far they reach, and how many per half.
        readonly property int mediaArt: 24
        readonly property int mediaGap: 2
        readonly property int mediaReach: 6
        readonly property int mediaBars: 8
        // The latest-file-change label, before it elides.
        readonly property int fileWatch: 220
        // The bandwidth history on hover: width, height and seconds of it, the line, and how strongly the area under it shows.
        readonly property int chartWidth: 240
        readonly property int chartHeight: 64
        readonly property int chartSamples: 60
        readonly property int chartLine: 2
        readonly property real chartFill: 0.25
        // The pill round a group of bar items.
        readonly property int cluster: 32
        readonly property int accentColumns: 4
        // Your own colours shown at most, one row.
        readonly property int accentYours: 4
        // How much a swatch lightens under the pointer.
        readonly property real swatchHover: 1.15
        // Bytes per second; below it the bandwidth arrows stay idle.
        readonly property int busyAt: 2048
        readonly property int workspace: 24
        readonly property int workspaceMin: 30
        readonly property int workspaceDot: 10
        // Marks a bar button whose action is narrowed, like shuffle limited to one folder.
        readonly property int badge: 6
        readonly property real workspaceIdle: 0.28
        // The network label is read at a glance, not looked at.
        readonly property real netInfo: 0.5
        readonly property int netName: 140
        readonly property real workspaceGlowBlur: 0.9
        readonly property real workspaceGlow: 0.55
    }

    readonly property QtObject battery: QtObject {
        // Percent; drivers report "fully charged" briefly on plug-in.
        readonly property int full: 99
        readonly property real low: 0.2
        readonly property real critical: 0.15
    }

    readonly property QtObject volume: QtObject {
        // Per wheel notch; touchpads send fractions of one.
        readonly property real wheelStep: 0.05
        // Below this reads as silent.
        readonly property real silent: 0.01
        // Above this the icon shows full waves.
        readonly property real high: 0.5
    }

    readonly property QtObject osd: QtObject {
        readonly property int size: 208
        readonly property int segments: 16
        readonly property int segmentWidth: 6
        readonly property int segmentHeight: 14
        // The input method dots, and the pill marking the one in use.
        readonly property int dot: 8
        readonly property int dotPill: 22
        readonly property real mutedIcon: 0.4
        readonly property real brightnessHigh: 0.6
        readonly property real brightnessMedium: 0.25
    }

    readonly property QtObject notification: QtObject {
        // Toasts and the panel alike.
        readonly property int width: 420
        // How far a toast slides in from.
        readonly property int slide: 60
        readonly property int lines: 6
        readonly property int collapsedLines: 4
        // Toasts on screen at once; a flood that never expires still leaves the screen usable (older ones stay in history).
        readonly property int max: 6
        // A body is cut here before parsing: megabytes of markup would stall the shell for seconds.
        readonly property int bodyChars: 4000
    }

    // The copy notices (toast/).
    readonly property QtObject toast: QtObject {
        readonly property int width: 620
        // A burst of copies should not climb up the whole screen.
        readonly property int max: 5
        // A leaving pill slides this share of the column.
        readonly property real exit: 1 / 3
    }

    readonly property QtObject launcher: QtObject {
        readonly property int cellMin: 220
        // The icon plus two lines of name.
        readonly property int cellHeight: 224
        readonly property int minColumns: 4
        readonly property int nameLines: 2
        readonly property real glow: 0.5
        readonly property real activeScale: 1.04
    }

    readonly property QtObject gallery: QtObject {
        // A thumbnail's width at least; the grid widens them to fill the row.
        readonly property int cellMin: 340
        readonly property int minColumns: 3
        // No more than this many to a row, so the pictures stay big on a wide screen.
        readonly property int maxColumns: 4
        // Height over width of a thumbnail.
        readonly property real ratio: 0.5625
        // The name and time under it.
        readonly property int label: 52
        // The cards fly in from scattered spots: a pause per card, how far they start (a share of the grid), the most they tilt, and how long a card created after opening still joins in.
        readonly property int stagger: 22
        readonly property real scatter: 0.9
        readonly property int tilt: 40
        readonly property int arrival: 1600
        readonly property real glow: 0.5
        readonly property real activeScale: 1.03
        // The mouse wheel: a share of a row per notch, notches within this many ms count as one burst, each extra one adds a share, up to a streak limit.
        readonly property real wheelStep: 0.5
        readonly property int wheelBurst: 140
        readonly property real wheelAccel: 0.6
        readonly property int wheelMaxStreak: 5
        // How far past an end a glide may go, in rows, before it springs back.
        readonly property real stretch: 0.25
        // A flick runs long over thousands of cards: slower to stop, faster to start.
        readonly property int deceleration: 2200
        readonly property int maxVelocity: 6000
        // The scroll indicator stays this long after the last movement.
        readonly property int linger: 900
        // How big the grid grows while it leaves for the folder you opened.
        readonly property real enterScale: 1.12
    }

    readonly property QtObject clipboard: QtObject {
        readonly property int width: 980
        readonly property int height: 600
        // The index; narrow on purpose, it is for scanning.
        readonly property int index: 360
        readonly property int decode: 1100
        readonly property real lineHeight: 1.35
    }

    readonly property QtObject wifiAsk: QtObject {
        readonly property int card: 480
        readonly property int badge: 88
        readonly property int field: 52
        readonly property real tint: 0.16
    }

    readonly property QtObject session: QtObject {
        readonly property int tile: 156
        readonly property real activeScale: 1.06
        readonly property real glow: 0.6
    }

    // The display chooser (displays/): a mode card and the two screens drawn on it.
    readonly property QtObject displays: QtObject {
        readonly property int card: 176
        readonly property int cardHeight: 156
        readonly property int screenWidth: 56
        readonly property int screenHeight: 36
        // How far the screen behind peeks out when duplicating.
        readonly property int screenShift: 10
        // A screen that is off, as a share of the ink.
        readonly property real screenOff: 0.3
        readonly property real activeScale: 1.04
    }

    readonly property QtObject doctor: QtObject {
        readonly property int width: 1000
        readonly property int height: 640
        // The columns of a line: the group (":: Shell") and the check's name.
        readonly property int group: 120
        readonly property int title: 200
    }

    readonly property QtObject cheatsheet: QtObject {
        readonly property int width: 1400
        readonly property int ring: 3
        // Padding round the ring's capture, or its blur stops at the edge.
        readonly property int glowPad: 48
        readonly property real glowBrightness: 0.45
        readonly property real glowSaturation: 0.4
        readonly property real ringOpacity: 0.5
        // The light that follows the pointer.
        readonly property int spot: 360
        readonly property real spotCore: 0.28
        readonly property real spotEdge: 0.1
        readonly property real spotEdgeAt: 0.45
        readonly property int column: 440
        readonly property int keys: 180
    }

    readonly property QtObject dashboard: QtObject {
        readonly property int width: 1100
        readonly property int height: 520
        readonly property int clock: 210
        readonly property int gauge: 170
        readonly property int gaugeRing: 10
        readonly property int gaugeStart: 130
        readonly property int gaugeSweep: 280
        // System facts: a value may take this share of the row.
        readonly property int factShare: 4
        readonly property int systemCard: 92
        readonly property int workspaceColumns: 4
        readonly property int workspaceCell: 120
        readonly property int workspaceLines: 3
        readonly property real otherMonth: 0.5
        readonly property int art: 170
        // How far the audio bars reach out from the art.
        readonly property int artReach: 34
        readonly property int artDecode: 380
        readonly property int play: 52
        readonly property int progress: 6
        readonly property int chip: 28
    }

    // Hyprland's window border (appearance.lua): the same colours and width; check-switcher.mjs keeps them equal.
    readonly property QtObject hyprBorder: QtObject {
        readonly property var active: ["#A594F9", "#CDC1FF", "#24273A", "#8aadf4"]
        readonly property var inactive: ["#24273A", "#24273A", "#24273A", "#27273A"]
        readonly property var stops: [0, 1 / 3, 2 / 3, 1]
        readonly property int width: 3
    }

    readonly property QtObject switcher: QtObject {
        // The hot corner's size.
        readonly property int corner: 3
        readonly property int columns: 3
        // A fourth column past this many costs less than a fourth row.
        readonly property int wideAfter: 8
        readonly property int maxColumns: 4
        readonly property int cellMax: 620
        readonly property real aspect: 0.62
        // Windows previewed per card.
        readonly property int previews: 4
        readonly property real dim: 0.5
        readonly property real dimOverview: 0.35
        // Alt+Tab's strip: the chosen card's share of the screen's width, how much the others shrink and fade, and how far from it a card is still captured.
        readonly property real heroWidth: 0.5
        readonly property real sideInset: 0.07
        readonly property real fall: 0.4
        readonly property real floor: 0.15
        readonly property int reach: 2
        readonly property int dot: 6
        readonly property int dotLong: 22
        // Alt+Tab: a card recedes by darkening up to this much, staying opaque.
        readonly property real veil: 0.7
        readonly property real dotRest: 0.45
        readonly property real captionWidth: 0.7
        // The sharp picture fades in faster than the zoom.
        readonly property real shotFade: 1.6
        readonly property int rings: 3
        readonly property int ringReach: 384
        readonly property real ringSpeed: 1.4
        readonly property real ringStagger: 0.2
        readonly property real ringOpacity: 0.9
    }

    readonly property QtObject screenshot: QtObject {
        readonly property real zoomMax: 4
        readonly property real zoomStep: 1.15
        // Smaller than this is a click, which takes the whole screen.
        readonly property int minSelection: 4
        // Smaller windows are popups and tooltips, not pickable.
        readonly property int minWindow: 40
        readonly property int blurMax: 64
        readonly property real blur: 0.45
        readonly property real blurWindow: 0.25
        readonly property real hint: 0.75
        readonly property int tendrilTip: 4
        readonly property int tendrilSegments: 40
        // Bezier control points as shares of the run.
        readonly property real bendX: 0.7
        readonly property real bendY: 0.4
        readonly property int swayMax: 18
        readonly property real sway: 0.04
        readonly property real waves: 1.6
        // Where in the sprout the corner dots arrive.
        readonly property real cornersAt: 0.6
        readonly property real cornerPulse: 0.2
    }

    readonly property QtObject wallpaper: QtObject {
        // A full-size 4K decode costs frames; 1.25x leaves room for the crop.
        readonly property real decodeScale: 1.25
        // awww's corner origin; it measures y from the bottom, so 0.969 is near the top.
        readonly property real originX: 0.977
        readonly property real originY: 0.969
    }

    readonly property QtObject picker: QtObject {
        readonly property int cardWidth: 420
        readonly property int cardHeight: 236
        readonly property real shrink: 0.5
        readonly property int height: 460
        // Room above the focused card for its lift.
        readonly property int headroom: 40
        readonly property real fadeAt: 0.45
        readonly property real fadeAlpha: 0.72
        readonly property real floorAlpha: 0.94
        // The page turn's starting angle.
        readonly property int swing: 80
        // Cards on screen: the width over this share of a card.
        readonly property real cardSpan: 0.72
        readonly property int minCards: 3
        readonly property int focusLift: -18
        readonly property real unfocused: 0.62
        readonly property real folder: 0.45
        readonly property int dot: 8
    }

    readonly property QtObject browser: QtObject {
        // The drawer on the right edge; the desktop beside it shows the hover preview.
        readonly property int drawerWidth: 440
        // How far of its own width the drawer travels as it arrives.
        readonly property real slideShare: 0.3
        readonly property int columns: 2
        // A thumbnail's height over its width (16:10).
        readonly property real thumbRatio: 0.625
        // The picture's name under a thumbnail.
        readonly property int nameBand: 24
        readonly property real hoverScale: 1.04
        // The current-wallpaper check badge, and the scale it grows from.
        readonly property int badge: 24
        readonly property real badgeFrom: 0.4
    }

    readonly property QtObject charge: QtObject {
        readonly property int sparks: 700
        readonly property int steps: 90
        readonly property int line: 2
        // Past the farthest corner, so the ring leaves the screen.
        readonly property real reach: 1.05
        // The ring runs ahead so it leaves while the glitter settles.
        readonly property real lead: 1.25
        readonly property real band: 0.2
        readonly property real echo: 0.72
        readonly property real echoAlpha: 0.35
        readonly property real fadeFrom: 0.6
        readonly property real labelIn: 0.15
    }

    readonly property QtObject wake: QtObject {
        // Beats along the wake's progress.
        readonly property real drawEnd: 0.3
        readonly property real openStart: 0.22
        readonly property real hazeStart: 0.3
        readonly property real haloBrightness: 0.2
        readonly property real coreBlur: 0.6
        readonly property real coreOpacity: 0.8
    }

    readonly property QtObject record: QtObject {
        // Seconds counted down before recording starts.
        readonly property int countdown: 3
    }

    readonly property QtObject duration: QtObject {
        // How often the time on the current accent is counted and saved.
        readonly property int accentTick: 60000
        // How often the heavy process sampler runs.
        readonly property int hogPoll: 4000
        // Animation times: all 0 when calm. Never wait or divide by one of these; use the fixed times below.
        readonly property int small: root.calm ? 0 : 200
        readonly property int normal: root.calm ? 0 : 400
        readonly property int extraLarge: root.calm ? 0 : 1000
        readonly property int expressiveFastSpatial: root.calm ? 0 : 350
        readonly property int expressiveDefaultSpatial: root.calm ? 0 : 500
        readonly property int expressiveFastEffects: root.calm ? 0 : 150
        readonly property int expressiveDefaultEffects: root.calm ? 0 : 200
        readonly property int expressiveSlowEffects: root.calm ? 0 : 300
        // Waits that are not animations, so they stay when everything else is 0.
        readonly property int second: 1000
        readonly property int cutLimit: 2000
        readonly property int copyHold: 2000
        readonly property int wakeTrial: 400
        readonly property int micDebounce: 200
        readonly property int shotSettle: 400
        // One turn of a spinner.
        readonly property int spin: 900
        // One breath of a status dot's glow.
        readonly property int glow: 1800
        // The screen coming up out of black on wake.
        readonly property int wake: 2400
        // How long a wake hold() may stay black without a play().
        readonly property int wakeSafety: 6000
        // Gap between siblings entering one after another.
        readonly property int stagger: 40
        // How long the pointer rests on an icon-only control before its tip shows.
        readonly property int tipDelay: 600
        // How often the desktop weather is fetched again.
        readonly property int weatherRefresh: 1800000
        // How soon a fetch that failed for want of network is tried again.
        readonly property int weatherRetry: 60000
        // How long the recorder may take to report in before its dialog opens again.
        readonly property int recordStart: 8000
        // How long the panel's "Clear all?" waits for the second click.
        readonly property int confirmHold: 3000
        // A toast that set no timeout of its own.
        readonly property int toast: 6000
        // How long a new display setting waits to be kept before it is undone.
        readonly property int displayConfirm: 15000
        // How long after start the quiet health check runs.
        readonly property int doctorStart: 20000
        // The update count is read this long after login, then this often.
        readonly property int updatesFirst: 45000
        readonly property int updatesCheck: 21600000
        // After start, how long the first microphone reading is the state we began in, not news.
        readonly property int micSettle: 4000
        // An image copied this soon after a screenshot is that screenshot, which has its shutter already.
        readonly property int shotCopy: 3000
        // The longest a colour pick may take before its copy is heard again.
        readonly property int pickMute: 60000
        // Hyprland sends a pair of urgent events about 10 ms apart for one request; clicks even 150 ms apart stay separate.
        readonly property int urgentRepeat: 150
        // An app that sent its own notification this recently gets no attention notice on top.
        readonly property int urgentQuiet: 5000
        readonly property int osdHide: 1400
        // Settle before arming the OSD, or a new sink flashes a volume nobody touched.
        readonly property int osdArm: 1200
        // The shortest gap between two volume pops, so a dragged slider ticks instead of rattling.
        readonly property int volumePop: 90
        // How often the Wi-Fi page updates the connected time.
        readonly property int wifiTick: 30000
        // How often the Wi-Fi menu re-reads each network's dBm.
        readonly property int wifiLevels: 3000
        // NetworkManager sends events in bursts; one re-read after they settle.
        readonly property int netSettle: 300
        // A method change this soon after a focus change is that window's own, not a switch.
        // How often the battery screen's logger takes a sample.
        readonly property int batteryLog: 60000
        readonly property int imeFocus: 400
        // A method switch is a glance, not a value to watch, so it leaves sooner than osdHide.
        readonly property int imeHide: 600
        // An input card leaves faster than a volume card: it was only a glance.
        readonly property int imeLeave: 250
        // Before listening for switches again after fcitx or the bus went away.
        readonly property int imeRetry: 5000
        // How long a Wi-Fi scan may run before the spinner gives up.
        readonly property int scanGrace: 12000
        // awww's --transition-duration 2.5.
        readonly property int wallpaperReveal: 2500
        readonly property int previewDebounce: 140
        readonly property int decodeDebounce: 120
        readonly property int ringTurn: 5000
        // One sway of the screenshot tendrils.
        readonly property int sway: 2600
        // Held this long, so brushing past the hot corner does not count.
        readonly property int hotCorner: 80
        // The most the switcher waits for its previews to warm up.
        readonly property int warmLimit: 150
        // The most the lock waits on a picture before releasing.
        readonly property int lockWait: 300
        readonly property int frame: 16
        // A wrong password's head shake, step by step.
        readonly property list<int> shake: [50, 90, 80, 60]
    }

    // The lock screen's sizes, kept from hyprlock so the switch looks the same.
    readonly property QtObject lock: QtObject {
        readonly property real sirenVolume: 0.6
        // The intruder warning: how far the red glow reaches in from each edge, its pulse, and the photo shown back.
        readonly property int alarmEdge: 160
        readonly property real alarmGlow: 0.75
        // Flash, dark, flash, rest: a double beat about once a second, kept at 2 Hz or slower so it never strobes.
        readonly property int flashOn: 90
        readonly property int flashOff: 260
        readonly property int flashRest: 560
        readonly property real flashLow: 0.12
        // A faint red over the whole screen that flashes with the edges.
        readonly property real alarmWash: 0.14
        // The screen under the warning goes dark, so the clock steps back and the warning is all that reads.
        readonly property real alarmShade: 0.92
        readonly property real alarmDim: 0.4
        readonly property int alarmPhoto: 560
        readonly property real alarmTop: 0.1
        // The photo shown back looks like a security camera: cold, grey, hard, with scan lines and a blinking REC.
        readonly property real cctvSaturation: -0.85
        readonly property real cctvContrast: 0.35
        readonly property real cctvBright: -0.05
        readonly property color cctvTint: "#7fd3c3"
        readonly property real cctvTintMix: 0.25
        readonly property int scanGap: 3
        readonly property real scanAlpha: 0.18
        readonly property int recBlink: 600
        readonly property int clipLength: 30000
        readonly property int clock: 180
        readonly property int date: 32
        readonly property int user: 28
        readonly property int hint: 18
        readonly property int battery: 14
        readonly property int avatar: 100
        readonly property int ring: 3
        readonly property int field: 60
        // hyprlock's background: light blur, some contrast, brightness 0.8.
        readonly property int blurMax: 32
        readonly property real blur: 0.3
        readonly property real contrast: 0.08
        readonly property real veil: 0.2
        // hyprlock's per-element shadow: size, passes and how it spreads.
        readonly property int shadow: 3
        readonly property int shadowClock: 4
        readonly property int shadowText: 2
        readonly property int shadowPasses: 2
        readonly property int shadowBlurMax: 16
        readonly property real shadowOpacity: 0.85
        readonly property real shadowScale: 1.02
        // Positions as shares of the screen height, and widths of its width.
        readonly property real margin: 0.01
        readonly property real dateAt: 0.15
        readonly property real clockAt: 0.05
        readonly property real avatarAt: -0.15
        readonly property real userAt: -0.21
        readonly property real hintAt: -0.24
        readonly property real fieldAt: -0.29
        readonly property real fieldWidth: 0.15
        // The music behind the clock: its width and height as shares of the screen, the gap between bars as a share of each slot, the quietest bar, how fast a bar follows, and how far it sits below the digits' baseline.
        readonly property real spectrumWidth: 0.3
        readonly property real spectrumHeight: 0.15
        readonly property real spectrumGap: 0.35
        readonly property real spectrumFloor: 0.04
        readonly property real spectrumOpacity: 0.85
        // Bars per Cava band, and how much lower the ends sit than the middle.
        readonly property int spectrumSpread: 2
        readonly property real spectrumTaper: 0.7
        readonly property int spectrumEase: 90
        readonly property int spectrumDrop: 8
        readonly property color dateInk: Qt.rgba(1, 1, 1, 0.8)
        readonly property color userInk: Qt.rgba(1, 1, 1, 1)
        readonly property color hintInk: Qt.rgba(1, 1, 1, 0.8)
        readonly property color placeholderInk: Qt.rgba(1, 1, 1, 0.5)
        readonly property color ringInk: Qt.rgba(1, 1, 1, 0.3)
        readonly property color glass: Qt.rgba(1, 1, 1, 0.1)
        readonly property color glassStrong: Qt.rgba(1, 1, 1, 0.2)
        readonly property color failed: Qt.rgba(root.urgent.r, root.urgent.g, root.urgent.b, 0.7)
        // Frames to wait for the wallpaper (about lockWait) and after it is ready.
        readonly property int maxFrames: 18
        readonly property int settleFrames: 2
    }

    // The battery screen (power/).
    readonly property QtObject power: QtObject {
        readonly property int width: 1100
        readonly property int range: 420
        readonly property int curve: 140
        readonly property int line: 2
        readonly property int row: 36
        // The fill under the curve, in the accent.
        readonly property real fillAlpha: 0.22
        // An app row: icon, name over a thin share bar.
        readonly property int appIcon: 32
        readonly property int bar: 4
        // The "why" tiles.
        readonly property int tile: 116
        readonly property int tiles: 3
        // Apps listed; the rest are too small to matter, and the sheet must fit the screen.
        readonly property int apps: 8
        // Cards and rows rise in one after another, this far apart and from this far down.
        readonly property int stagger: 40
        readonly property int rise: 16
    }

    // The SAO menu (sao/): Sword Art Online's own palette and sizes, apart from the shell's look on purpose.
    readonly property QtObject sao: QtObject {
        readonly property color paper: "#cfd0c5"
        readonly property color paperDeep: "#bdbeb2"
        readonly property color ink: "#616256"
        // SAO's ink, darker: the anime's palette was made for large text on a TV, this one reads at desktop sizes.
        readonly property color inkDeep: "#4a4b41"
        readonly property color orange: "#d49c17"
        readonly property color accept: "#5898be"
        readonly property color decline: "#e2576e"
        // The ○ and × marks; paper on those discs is under 2.5:1.
        readonly property color mark: "#ffffff"
        readonly property color hpHigh: "#8ec63f"
        readonly property color hpMid: "#e6c63c"
        readonly property color hpLow: "#e2576e"
        readonly property color mp: "#5898be"
        // A card's inner well, the anime's inset shadow, fading out this far in from each edge.
        readonly property color well: Qt.alpha(ink, 0.35)
        readonly property real wellFade: 0.2
        // The paper floats over the world; the anime never dims it, so a shadow keeps it readable instead.
        readonly property color shadow: Qt.rgba(0, 0, 0, 0.45)
        readonly property int shadowBlur: 24
        // HP turns yellow, then red, under these.
        readonly property real hpWarn: 0.5
        readonly property real hpDanger: 0.2
        readonly property int button: 64
        // The ring sits this far outside the disc.
        readonly property int ringGap: 4
        readonly property int ring: 2
        readonly property int gap: 20
        // The column's place: in from the left edge, and down from the bar.
        readonly property int inset: 40
        readonly property int top: 40
        readonly property int ribbon: 40
        readonly property int ribbonWidth: 180
        readonly property int ribbonTip: 16
        readonly property int panel: 380
        readonly property int panelMax: 520
        readonly property int scroll: 4
        readonly property int bar: 10
        readonly property int avatar: 72
        readonly property int dialog: 360
        readonly property int choice: 44
        readonly property int choiceMark: 18
        readonly property int choiceStroke: 4
        readonly property int choiceGap: 120
        // The focused choice grows a ring this far out.
        readonly property int choiceRing: 3
        // The drag-down strip on the left edge, how far down it reaches, and how far a drag must go.
        readonly property int edge: 4
        readonly property real edgeReach: 0.35
        readonly property int pull: 80
        // Each button drops in this long after the one above.
        readonly property int stagger: 35
        readonly property int drop: 48
        // A card swings open from this angle, like a door; the dialog flips down from the top.
        readonly property real swing: -70
        readonly property real flip: -90
    }

    // The picture converter (convert/): GTA V's weapon wheel and mission banner, apart from the shell's look on purpose.
    readonly property QtObject gta: QtObject {
        readonly property color slot: Qt.rgba(0, 0, 0, 0.45)
        readonly property color slotLit: Qt.rgba(1, 1, 1, 0.3)
        // Fainter than a slot: the hub's words need a ground over a busy screen.
        readonly property color hub: Qt.rgba(0, 0, 0, 0.3)
        readonly property color text: "#ffffff"
        readonly property color soft: Qt.rgba(1, 1, 1, 0.75)
        // GTA's white lettering carries a thin black outline instead of a panel.
        readonly property color outline: "#000000"
        readonly property color gold: "#f0c850"
        readonly property color red: "#d8393a"
        readonly property color band: Qt.rgba(0, 0, 0, 0.55)
        // The ring's outer and inner radius, and the clear gap between its slots.
        readonly property int outer: 360
        readonly property int inner: 160
        readonly property int gap: 4
        readonly property int icon: 44
        readonly property int name: 22
        readonly property int hint: 13
        readonly property int thumb: 88
        // The picked slot's icon and name grow by this; the wheel by `dropScale` while a drag is over it.
        readonly property real lit: 1.1
        readonly property real dropScale: 1.04
        readonly property real openScale: 0.85
        // The banner: its band's height and centre (a share of the screen), the title's height, and the size it lands from.
        readonly property int bandHeight: 230
        readonly property real bandAt: 0.42
        readonly property int title: 96
        readonly property real titleFrom: 1.4
        // The title's drop shadow, down and right like the game's.
        readonly property int shadowOffset: 4
        readonly property real shadowBlur: 0.3
        readonly property int headline: 26
        readonly property int detail: 16
        // How long the banner stays, like the game's.
        readonly property int hold: 4500
    }

    // Lower damping overshoots more.
    readonly property QtObject spring: QtObject {
        readonly property real stiffness: 12
        readonly property real damping: 0.55
        // The password dots land with more bounce.
        readonly property real dotDamping: damping * 0.6
    }

    // Bezier control points for Easing.BezierSpline.
    readonly property QtObject curve: QtObject {
        readonly property list<real> standard: [0.2, 0, 0, 1, 1, 1]
        readonly property list<real> standardDecel: [0, 0, 0, 1, 1, 1]
        readonly property list<real> emphasized: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1]
        readonly property list<real> emphasizedAccel: [0.3, 0, 0.8, 0.15, 1, 1]
        readonly property list<real> emphasizedDecel: [0.05, 0.7, 0.1, 1, 1, 1]
        readonly property list<real> expressiveFastSpatial: [0.42, 1.67, 0.21, 0.9, 1, 1]
        readonly property list<real> expressiveDefaultSpatial: [0.38, 1.21, 0.22, 1, 1, 1]
        readonly property list<real> expressiveDefaultEffects: [0.34, 0.8, 0.34, 1, 1, 1]
        readonly property list<real> expressiveSlowEffects: [0.34, 0.88, 0.34, 1, 1, 1]
    }

    function luminance(c: color): real {
        const lin = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
    }

    function setAccent(c: color): void {
        savedAccent = c.toString();
        accentFile.setText(savedAccent);
    }

    // Ink, not black: black reads as a hole and kills the blur behind.
    function scrim(alpha: real): color {
        return Qt.rgba(bg.r, bg.g, bg.b, alpha);
    }

    Process {
        running: true
        command: ["gsettings", "get", "org.gnome.desktop.interface", "enable-animations"]

        stdout: StdioCollector {
            onStreamFinished: root.reduceMotion = text.trim() === "false"
        }
    }

    // The program itself, not a pipeline, so a reload cannot orphan it.
    Process {
        running: true
        command: ["gsettings", "monitor", "org.gnome.desktop.interface", "enable-animations"]

        stdout: SplitParser {
            onRead: line => root.reduceMotion = line.trim().endsWith("false")
        }
    }

    FileView {
        id: accentFile

        onLoaded: root.savedAccent = text().trim()

        path: Quickshell.statePath("accent.txt")
        printErrors: false
        blockWrites: false
    }
}

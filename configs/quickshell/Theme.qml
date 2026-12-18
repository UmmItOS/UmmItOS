pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property bool reduceMotion: false
    property bool powerSaving: false
    readonly property bool calm: reduceMotion || powerSaving

    readonly property color bg: Qt.rgba(20 / 255, 20 / 255, 35 / 255, 0.72)
    readonly property color bgAlt: Qt.rgba(30 / 255, 25 / 255, 45 / 255, 0.82)
    readonly property color bgTray: Qt.rgba(44 / 255, 37 / 255, 62 / 255, 0.78)
    readonly property color defaultAccent: "#5003c0"
    property string savedAccent: ""
    readonly property color accent: /^#[0-9a-f]{6}([0-9a-f]{2})?$/i.test(savedAccent) ? savedAccent : defaultAccent
    readonly property color accentText: Qt.hsla(Math.max(0, accent.hslHue), Math.min(accent.hslSaturation, 0.86), 0.72, 1)
    readonly property color accent2: Qt.hsla(Math.max(0, accent.hslHue), accent.hslSaturation, 0.82, 1)
    readonly property color accentOn: luminance(accent) > 0.17 ? Qt.rgba(bg.r, bg.g, bg.b, 1) : fg
    readonly property real panelTint: 0.45
    readonly property color glass: Qt.rgba(1, 1, 1, 0.04)
    readonly property color fg: "#e8e8f0"
    readonly property color dim: Qt.rgba(1, 1, 1, 0.7)
    readonly property color urgent: "#ff6b6b"
    readonly property color warn: "#ffc46b"
    readonly property color good: "#6bdf9a"

    readonly property string font: "SF Pro Text"
    readonly property string fontDisplay: "SF Pro Display"
    readonly property string fontMono: "JetBrains Mono"
    readonly property string fontCjk: "Noto Sans CJK HK"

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
        readonly property int query: 54
        readonly property int hero: 78
        readonly property int huge: 46
    }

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
    readonly property int windowInset: 23
    readonly property int wakeGlow: 90
    readonly property int wakeSoft: 320
    readonly property int wakeBlur: 64
    readonly property real wakeDim: 0.3

    readonly property real pressScale: 0.92
    readonly property real popScale: 0.94
    readonly property real activateOpacity: 0.45
    readonly property real disabledOpacity: 0.4
    readonly property real landScale: 1.6
    readonly property int motionBlur: calm ? 0 : 40
    readonly property int pointerSlop: 2
    readonly property int hitSlop: 4
    readonly property int hairline: 1
    readonly property size fallbackScreen: Qt.size(1920, 1080)

    readonly property QtObject lift: QtObject {
        readonly property real card: 1.22
        readonly property real panel: 1.12
        readonly property real sheet: 1.1
        readonly property real osd: 1.3
        readonly property real reach: 0.6
    }

    readonly property QtObject shade: QtObject {
        readonly property real light: 0.45
        readonly property real normal: 0.5
        readonly property real heavy: 0.78
        readonly property real stage: 0.94
        readonly property real card: 0.35
        readonly property real outside: 0.6
    }

    readonly property QtObject pulse: QtObject {
        readonly property real charging: 0.35
        readonly property real recording: 0.3
        readonly property real haloScale: 1.8
        readonly property real haloOpacity: 0.35
    }

    readonly property QtObject icon: QtObject {
        readonly property int tiny: 16
        readonly property int small: 20
        readonly property int tray: 22
        readonly property int normal: 24
        readonly property int large: 30
        readonly property int extraLarge: 46
        readonly property int huge: 52
        readonly property int app: 112
        readonly property int grade: -25
    }

    readonly property int cardFeather: 56
    readonly property QtObject media: QtObject {
        readonly property int art: 64
        readonly property real beat: 0.07
        readonly property int bars: 5
        readonly property int barWidth: 4
        readonly property int barMax: 26
        readonly property int barMin: 3
        readonly property int scrollSpeed: 40
        readonly property int scrollPause: 1600
        readonly property int fade: 24
        readonly property int progress: 3
        readonly property int rise: 10
    }

    readonly property int widgetWidth: 340

    readonly property QtObject countdown: QtObject {
        readonly property var leads: [86400, 3600, 600]
        readonly property int tick: 20000
        readonly property int titleMax: 80
    }

    readonly property QtObject powerSave: QtObject {
        readonly property int margin: 5
        readonly property int cooldown: 10
        readonly property int heatPoll: 10000
    }

    readonly property QtObject cava: QtObject {
        readonly property int framerate: 30
    }

    readonly property QtObject usage: QtObject {
        readonly property int poll: 300000
        readonly property int tick: 30000
        readonly property int warn: 75
        readonly property int high: 90
        readonly property int bar: 8
    }

    readonly property QtObject deepseek: QtObject {
        readonly property int chartHeight: 56
        readonly property int days: 7
        readonly property int keepEvery: 3600
    }
    readonly property int tipWidth: 420

    readonly property QtObject fps: QtObject {
        readonly property int interval: 500
    }

    readonly property QtObject hog: QtObject {
        readonly property int cpu: 50
        readonly property int gpu: 80
        readonly property int samples: 3
    }

    readonly property QtObject draw: QtObject {
        readonly property var widths: [3, 6, 12]
        readonly property real highlightWidth: 4
        readonly property real highlightAlpha: 0.35
        readonly property real zoomMax: 6
        readonly property real zoomStep: 1.15
        readonly property real scrollPixels: 40
        readonly property int keySteps: 3
        readonly property real toolbarDrawing: 0.2
    }

    readonly property QtObject scan: QtObject {
        readonly property int reach: 12
        readonly property int card: 340
        readonly property int panel: 500
        readonly property int picture: 168
        readonly property real pictureShare: 0.2
        readonly property int hexBytes: 512
        readonly property int hexColumns: 8
        readonly property real tint: 0.14
        readonly property real tintPeak: 0.3
    }

    readonly property QtObject settings: QtObject {
        readonly property int width: 940
        readonly property int sidebar: 190
        readonly property int choice: 320
        readonly property int pageShift: 24
    }

    readonly property QtObject control: QtObject {
        readonly property int row: 46
        readonly property int field: 34
        readonly property int button: 40
        readonly property int menu: 300
        readonly property int dialog: 420
        readonly property int pill: 44
        readonly property int readout: 46
        readonly property int thumbWidth: 120
        readonly property int thumbHeight: 68
        readonly property int toggleKnob: 20
        readonly property int toggleInset: 3
        readonly property int slider: 28
        readonly property int sliderTrack: 8
        readonly property int sliderKnob: 16
        readonly property int flyout: 380
        readonly property int flyoutHeight: 420
    }

    readonly property QtObject bar: QtObject {
        readonly property int mediaArt: 24
        readonly property int mediaGap: 2
        readonly property int mediaReach: 6
        readonly property int mediaBars: 8
        readonly property int fileWatch: 220
        readonly property int chartWidth: 240
        readonly property int chartHeight: 64
        readonly property int chartSamples: 60
        readonly property int chartLine: 2
        readonly property real chartFill: 0.25
        readonly property int cluster: 32
        readonly property int accentColumns: 4
        readonly property int accentYours: 4
        readonly property real swatchHover: 1.15
        readonly property int busyAt: 2048
        readonly property int workspace: 24
        readonly property int workspaceMin: 30
        readonly property int workspaceDot: 10
        readonly property int badge: 6
        readonly property real workspaceIdle: 0.28
        readonly property real netInfo: 0.5
        readonly property int netName: 140
        readonly property real workspaceGlowBlur: 0.9
        readonly property real workspaceGlow: 0.55
    }

    readonly property QtObject battery: QtObject {
        readonly property int full: 99
        readonly property real low: 0.2
        readonly property real critical: 0.15
    }

    readonly property QtObject volume: QtObject {
        readonly property real wheelStep: 0.05
        readonly property real silent: 0.01
        readonly property real high: 0.5
    }

    readonly property QtObject osd: QtObject {
        readonly property int size: 208
        readonly property int segments: 16
        readonly property int segmentWidth: 6
        readonly property int segmentHeight: 14
        readonly property int dot: 8
        readonly property int dotPill: 22
        readonly property real mutedIcon: 0.4
        readonly property real brightnessHigh: 0.6
        readonly property real brightnessMedium: 0.25
    }

    readonly property QtObject notification: QtObject {
        readonly property int width: 420
        readonly property int slide: 60
        readonly property int lines: 6
        readonly property int collapsedLines: 4
        readonly property int max: 6
        readonly property int bodyChars: 4000
    }

    readonly property QtObject toast: QtObject {
        readonly property int width: 620
        readonly property int max: 5
        readonly property real exit: 1 / 3
    }

    readonly property QtObject launcher: QtObject {
        readonly property int cellMin: 220
        readonly property int cellHeight: 224
        readonly property int minColumns: 4
        readonly property int nameLines: 2
        readonly property real glow: 0.5
        readonly property real activeScale: 1.04
    }

    readonly property QtObject gallery: QtObject {
        readonly property int cellMin: 340
        readonly property int minColumns: 3
        readonly property int maxColumns: 4
        readonly property real ratio: 0.5625
        readonly property int label: 52
        readonly property int stagger: 22
        readonly property real scatter: 0.9
        readonly property int tilt: 40
        readonly property int arrival: 1600
        readonly property real glow: 0.5
        readonly property real activeScale: 1.03
        readonly property real wheelStep: 0.5
        readonly property int wheelBurst: 140
        readonly property real wheelAccel: 0.6
        readonly property int wheelMaxStreak: 5
        readonly property real stretch: 0.25
        readonly property int deceleration: 2200
        readonly property int maxVelocity: 6000
        readonly property int linger: 900
        readonly property real enterScale: 1.12
    }

    readonly property QtObject clipboard: QtObject {
        readonly property int width: 980
        readonly property int height: 600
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

    readonly property QtObject displays: QtObject {
        readonly property int card: 176
        readonly property int cardHeight: 156
        readonly property int screenWidth: 56
        readonly property int screenHeight: 36
        readonly property int screenShift: 10
        readonly property real screenOff: 0.3
        readonly property real activeScale: 1.04
    }

    readonly property QtObject doctor: QtObject {
        readonly property int width: 1000
        readonly property int height: 640
        readonly property int group: 120
        readonly property int title: 200
    }

    readonly property QtObject cheatsheet: QtObject {
        readonly property int width: 1400
        readonly property int ring: 3
        readonly property int glowPad: 48
        readonly property real glowBrightness: 0.45
        readonly property real glowSaturation: 0.4
        readonly property real ringOpacity: 0.5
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
        readonly property int factShare: 4
        readonly property int systemCard: 92
        readonly property int workspaceColumns: 4
        readonly property int workspaceCell: 120
        readonly property int workspaceLines: 3
        readonly property real otherMonth: 0.5
        readonly property int art: 170
        readonly property int artReach: 34
        readonly property int artDecode: 380
        readonly property int play: 52
        readonly property int progress: 6
        readonly property int chip: 28
    }

    readonly property QtObject hyprBorder: QtObject {
        readonly property var active: ["#A594F9", "#CDC1FF", "#24273A", "#8aadf4"]
        readonly property var inactive: ["#24273A", "#24273A", "#24273A", "#27273A"]
        readonly property var stops: [0, 1 / 3, 2 / 3, 1]
        readonly property int width: 3
    }

    readonly property QtObject switcher: QtObject {
        readonly property int corner: 3
        readonly property int columns: 3
        readonly property int wideAfter: 8
        readonly property int maxColumns: 4
        readonly property int cellMax: 620
        readonly property real aspect: 0.62
        readonly property int previews: 4
        readonly property real dim: 0.5
        readonly property real dimOverview: 0.35
        readonly property real heroWidth: 0.5
        readonly property real sideInset: 0.07
        readonly property real fall: 0.4
        readonly property real floor: 0.15
        readonly property int reach: 2
        readonly property int dot: 6
        readonly property int dotLong: 22
        readonly property real veil: 0.7
        readonly property real dotRest: 0.45
        readonly property real captionWidth: 0.7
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
        readonly property int minSelection: 4
        readonly property int minWindow: 40
        readonly property int blurMax: 64
        readonly property real blur: 0.45
        readonly property real blurWindow: 0.25
        readonly property real hint: 0.75
        readonly property int tendrilTip: 4
        readonly property int tendrilSegments: 40
        readonly property real bendX: 0.7
        readonly property real bendY: 0.4
        readonly property int swayMax: 18
        readonly property real sway: 0.04
        readonly property real waves: 1.6
        readonly property real cornersAt: 0.6
        readonly property real cornerPulse: 0.2
    }

    readonly property QtObject wallpaper: QtObject {
        readonly property real decodeScale: 1.25
        readonly property real originX: 0.977
        readonly property real originY: 0.969
    }

    readonly property QtObject picker: QtObject {
        readonly property int cardWidth: 420
        readonly property int cardHeight: 236
        readonly property real shrink: 0.5
        readonly property int height: 460
        readonly property int headroom: 40
        readonly property real fadeAt: 0.45
        readonly property real fadeAlpha: 0.72
        readonly property real floorAlpha: 0.94
        readonly property int swing: 80
        readonly property real cardSpan: 0.72
        readonly property int minCards: 3
        readonly property int focusLift: -18
        readonly property real unfocused: 0.62
        readonly property real folder: 0.45
        readonly property int dot: 8
    }

    readonly property QtObject browser: QtObject {
        readonly property int drawerWidth: 440
        readonly property real slideShare: 0.3
        readonly property int columns: 2
        readonly property real thumbRatio: 0.625
        readonly property int nameBand: 24
        readonly property real hoverScale: 1.04
        readonly property int badge: 24
        readonly property real badgeFrom: 0.4
    }

    readonly property QtObject charge: QtObject {
        readonly property int sparks: 700
        readonly property int steps: 90
        readonly property int line: 2
        readonly property real reach: 1.05
        readonly property real lead: 1.25
        readonly property real band: 0.2
        readonly property real echo: 0.72
        readonly property real echoAlpha: 0.35
        readonly property real fadeFrom: 0.6
        readonly property real labelIn: 0.15
    }

    readonly property QtObject wake: QtObject {
        readonly property real drawEnd: 0.3
        readonly property real openStart: 0.22
        readonly property real hazeStart: 0.3
        readonly property real haloBrightness: 0.2
        readonly property real coreBlur: 0.6
        readonly property real coreOpacity: 0.8
    }

    readonly property QtObject record: QtObject {
        readonly property int countdown: 3
    }

    readonly property QtObject duration: QtObject {
        readonly property int accentTick: 60000
        readonly property int hogPoll: 4000
        readonly property int small: root.calm ? 0 : 200
        readonly property int normal: root.calm ? 0 : 400
        readonly property int extraLarge: root.calm ? 0 : 1000
        readonly property int expressiveFastSpatial: root.calm ? 0 : 350
        readonly property int expressiveDefaultSpatial: root.calm ? 0 : 500
        readonly property int expressiveFastEffects: root.calm ? 0 : 150
        readonly property int expressiveDefaultEffects: root.calm ? 0 : 200
        readonly property int expressiveSlowEffects: root.calm ? 0 : 300
        readonly property int second: 1000
        readonly property int cutLimit: 2000
        readonly property int copyHold: 2000
        readonly property int wakeTrial: 400
        readonly property int micDebounce: 200
        readonly property int shotSettle: 400
        readonly property int cursorSettle: 1500
        readonly property int spin: 900
        readonly property int glow: 1800
        readonly property int wake: 2400
        readonly property int wakeSafety: 6000
        readonly property int stagger: 40
        readonly property int tipDelay: 600
        readonly property int weatherRefresh: 1800000
        readonly property int weatherRetry: 60000
        readonly property int recordStart: 8000
        readonly property int confirmHold: 3000
        readonly property int toast: 6000
        readonly property int displayConfirm: 15000
        readonly property int doctorStart: 20000
        readonly property int updatesFirst: 45000
        readonly property int updatesCheck: 21600000
        readonly property int micSettle: 4000
        readonly property int shotCopy: 3000
        readonly property int pickMute: 60000
        readonly property int urgentRepeat: 150
        readonly property int urgentQuiet: 5000
        readonly property int osdHide: 1400
        readonly property int osdArm: 1200
        readonly property int volumePop: 90
        readonly property int wifiTick: 30000
        readonly property int wifiLevels: 3000
        readonly property int netSettle: 300
        readonly property int batteryLog: 60000
        readonly property int imeFocus: 400
        readonly property int imeHide: 600
        readonly property int imeLeave: 250
        readonly property int imeRetry: 5000
        readonly property int scanGrace: 12000
        readonly property int wallpaperReveal: 2500
        readonly property int previewDebounce: 140
        readonly property int decodeDebounce: 120
        readonly property int ringTurn: 5000
        readonly property int sway: 2600
        readonly property int hotCorner: 80
        readonly property int warmLimit: 150
        readonly property int lockWait: 300
        readonly property int frame: 16
        readonly property list<int> shake: [50, 90, 80, 60]
    }

    readonly property QtObject lock: QtObject {
        readonly property real sirenVolume: 0.6
        readonly property int alarmEdge: 160
        readonly property real alarmGlow: 0.75
        readonly property int flashOn: 90
        readonly property int flashOff: 260
        readonly property int flashRest: 560
        readonly property real flashLow: 0.12
        readonly property real alarmWash: 0.14
        readonly property real alarmShade: 0.92
        readonly property real alarmDim: 0.4
        readonly property int alarmPhoto: 560
        readonly property real alarmTop: 0.1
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
        readonly property int blurMax: 32
        readonly property real blur: 0.3
        readonly property real contrast: 0.08
        readonly property real veil: 0.2
        readonly property int shadow: 3
        readonly property int shadowClock: 4
        readonly property int shadowText: 2
        readonly property int shadowPasses: 2
        readonly property int shadowBlurMax: 16
        readonly property real shadowOpacity: 0.85
        readonly property real shadowScale: 1.02
        readonly property real margin: 0.01
        readonly property real dateAt: 0.15
        readonly property real clockAt: 0.05
        readonly property real avatarAt: -0.15
        readonly property real userAt: -0.21
        readonly property real hintAt: -0.24
        readonly property real fieldAt: -0.29
        readonly property real fieldWidth: 0.15
        readonly property real spectrumWidth: 0.3
        readonly property real spectrumHeight: 0.15
        readonly property real spectrumGap: 0.35
        readonly property real spectrumFloor: 0.04
        readonly property real spectrumOpacity: 0.85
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
        readonly property int maxFrames: 18
        readonly property int settleFrames: 2
    }

    readonly property QtObject power: QtObject {
        readonly property int width: 1100
        readonly property int range: 420
        readonly property int curve: 140
        readonly property int line: 2
        readonly property int row: 36
        readonly property real fillAlpha: 0.22
        readonly property int appIcon: 32
        readonly property int bar: 4
        readonly property int tile: 116
        readonly property int tiles: 3
        readonly property int apps: 8
        readonly property int stagger: 40
        readonly property int rise: 16
    }

    readonly property QtObject sao: QtObject {
        readonly property color paper: "#cfd0c5"
        readonly property color paperDeep: "#bdbeb2"
        readonly property color ink: "#616256"
        readonly property color inkDeep: "#4a4b41"
        readonly property color orange: "#d49c17"
        readonly property color accept: "#5898be"
        readonly property color decline: "#e2576e"
        readonly property color mark: "#ffffff"
        readonly property color hpHigh: "#8ec63f"
        readonly property color hpMid: "#e6c63c"
        readonly property color hpLow: "#e2576e"
        readonly property color mp: "#5898be"
        readonly property color well: Qt.alpha(ink, 0.35)
        readonly property real wellFade: 0.2
        readonly property color shadow: Qt.rgba(0, 0, 0, 0.45)
        readonly property int shadowBlur: 24
        readonly property real hpWarn: 0.5
        readonly property real hpDanger: 0.2
        readonly property int button: 64
        readonly property int ringGap: 4
        readonly property int ring: 2
        readonly property int gap: 20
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
        readonly property int choiceRing: 3
        readonly property int edge: 4
        readonly property real edgeReach: 0.35
        readonly property int pull: 80
        readonly property int stagger: 35
        readonly property int drop: 48
        readonly property real swing: -70
        readonly property real flip: -90
    }

    readonly property QtObject gta: QtObject {
        readonly property color slot: Qt.rgba(0, 0, 0, 0.45)
        readonly property color slotLit: Qt.rgba(1, 1, 1, 0.3)
        readonly property color hub: Qt.rgba(0, 0, 0, 0.3)
        readonly property color text: "#ffffff"
        readonly property color soft: Qt.rgba(1, 1, 1, 0.75)
        readonly property color outline: "#000000"
        readonly property color gold: "#f0c850"
        readonly property color red: "#d8393a"
        readonly property color band: Qt.rgba(0, 0, 0, 0.55)
        readonly property int outer: 360
        readonly property int inner: 160
        readonly property int gap: 4
        readonly property int icon: 44
        readonly property int name: 22
        readonly property int hint: 13
        readonly property int thumb: 88
        readonly property real lit: 1.1
        readonly property real dropScale: 1.04
        readonly property real openScale: 0.85
        readonly property int bandHeight: 230
        readonly property real bandAt: 0.42
        readonly property int title: 96
        readonly property real titleFrom: 1.4
        readonly property int shadowOffset: 4
        readonly property real shadowBlur: 0.3
        readonly property int headline: 26
        readonly property int detail: 16
        readonly property int hold: 4500
    }

    readonly property QtObject spring: QtObject {
        readonly property real stiffness: 12
        readonly property real damping: 0.55
        readonly property real dotDamping: damping * 0.6
    }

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

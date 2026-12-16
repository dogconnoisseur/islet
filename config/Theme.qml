pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Visual constants: colors, fonts, sizes, icons.
Singleton {
    // The colour theme picked in Settings (scripts/theme writes it): the shades that change
    // between themes. Each colour below falls back to the original violet.
    property var themeColors: ({})
    function pal(name, fallback) { return themeColors[name] ?? fallback }
    FileView {
        path: Quickshell.env("HOME") + "/.local/share/islet/appearance.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { themeColors = JSON.parse(text()).colors ?? {} } catch (e) {}
            // scripts/theme replaces the file (writes a copy, renames it over): watch the new one
            watchChanges = false
            watchChanges = true
        }
    }

    // Layout
    readonly property int islandTop: 2
    readonly property int restHeight: 30      // resting island height (date/time and playing pills)
    // The opened island's corners: Hyprland's window rounding (~/.config/hypr/hyprland.lua), so
    // a pop-up or the dashboard is shaped like the windows under it. Resting and one-line
    // pills (up to pillMaxHeight) stay fully round, and it eases between the two as it grows.
    readonly property int windowRadius: 10
    readonly property int pillMaxHeight: 34
    readonly property int idleWidth: 110
    readonly property int mediaExtraWidth: 40   // playing pill = date/time pill + this
    readonly property int restExtraWidth: 14    // added to every resting pill's width
    readonly property int dropWidth: 300      // focus pop-up when it drops down

    // Colors (dark, Apple-ish)
    // Solid near-black with the theme's tint: its background (the terminal's), made much deeper,
    // so the island reads as dark as a cutout yet stays part of the theme
    readonly property color island: Qt.darker(pal("bg", "#26232e"), 1.8)
    readonly property color fg: "#f2f2f7"
    readonly property color fgDim: pal("grey6", "#8e8a9c")   // grey with the theme's tint, like the terminal's
    readonly property color fgMuted: Qt.alpha(fgDim, 0.75)     // quieter than fgDim: past days, a hint under a hint
    readonly property color iconMuted: Qt.alpha(icon, 0.6)    // an icon for something off or idle
    readonly property color fgSoft: Qt.rgba(1, 1, 1, 0.75)       // secondary text that stays white
    // Layers of white on the dark: every fill, hover and line takes one of these, so they all
    // match across the island, Settings and the desktop
    readonly property color well: Qt.rgba(1, 1, 1, 0.04)        // a group of rows (Settings' cards)
    readonly property color fill: Qt.rgba(1, 1, 1, 0.06)        // fields and quiet chips
    readonly property color hover: Qt.rgba(1, 1, 1, 0.08)       // the pointer on a bare row
    readonly property color surface: Qt.rgba(1, 1, 1, 0.10)     // cards and buttons on the island
    readonly property color selected: Qt.rgba(1, 1, 1, 0.12)    // the picked row, under the keyboard's selection
    readonly property color track: Qt.rgba(1, 1, 1, 0.14)       // empty part of a slider, switch or progress bar
    readonly property color surfaceHover: Qt.rgba(1, 1, 1, 0.16)  // the pointer on a card or button
    readonly property color hairline: Qt.rgba(1, 1, 1, 0.08)    // borders and dividers
    readonly property color sunken: Qt.rgba(0, 0, 0, 0.25)      // set into a card: output, an error, a code line
    readonly property color accent: pal("accent", "#8b6cf6")   // violet by default
    readonly property color accentPalest: pal("accentPalest", "#ded5ff")   // focus rings; Hyprland's window border
    readonly property color ink: pal("bg", "#26232e")   // the terminal's background: dark text on light chips
    // The accent for text and icons, light enough to read on the dark island; fills keep `accent`
    readonly property color accentLight: Qt.lighter(accent, 1.45)
    // Every icon's colour. Only warnings keep their own (red, amber), and things that are off
    // or disconnected are dimmed (fgDim); see tint().
    readonly property color icon: pal("accentLight", "#b49dff")
    function tint(c) { return [red, orange, warning, yellow, fgDim].some(w => Qt.colorEqual(c, w)) ? c : icon }
    // Privacy indicators: red while an app has the microphone (OBS, calls, …)
    readonly property color micColor: red
    readonly property color cameraColor: "#ff7f9a"           // rose
    // The rest match the terminal's colours (and Neovim's, eza's, …: ~/.config/alacritty)
    readonly property color green: "#9cc5a1"       // sage
    readonly property color orange: "#f0a45a"      // amber
    readonly property color red: "#ff6b80"
    readonly property color yellow: "#f2c46b"      // butter
    readonly property color blue: "#6cb6e6"        // sky blue: Bluetooth connected
    readonly property color warning: "#f0a45a"     // amber: sits beside the violet without fighting it
    readonly property color selection: accent      // desktop drag-select box
    readonly property color textSelection: Qt.alpha(accent, 0.45)
    // Where the keyboard is: the ring around the picked control, and a text field being typed in
    readonly property color focusRing: accentPalest
    readonly property int focusWidth: 2
    // Something that can't be undone, waiting for a second press (or an error): its tint, its
    // outline, and text on it
    readonly property color dangerFill: Qt.alpha(red, 0.2)
    readonly property color dangerLine: Qt.alpha(red, 0.8)
    readonly property color dangerText: Qt.lighter(red, 1.3)
    // A dark backing with the theme's tint, for a menu or label that must read over anything
    readonly property color popover: island   // menus and popups: solid, like every surface
    // Text and icons on an accent fill (a picked option, today, a checkmark, selected text):
    // white, or the dark ink if a theme's accent is too light for it
    readonly property color onAccent: 0.299 * accent.r + 0.587 * accent.g + 0.114 * accent.b > 0.65 ? ink : "#ffffff"

    // Corners, one scale for the whole shell, stepping down from Hyprland's window rounding:
    // whole panels (the windows', the opened island's), cards, rows and buttons, small marks
    // and thumbnails. Each sits inside the one before, so it's never rounder than what holds it.
    // Pills use height / 2, and an outline inset in a card its radius minus the inset.
    readonly property int radiusSmall: 4
    readonly property int radiusMedium: 6
    readonly property int radiusLarge: 8
    readonly property int radiusPanel: windowRadius

    // Fonts
    readonly property string font: "CaskaydiaCove Nerd Font Propo"   // proportional version of the terminal font
    readonly property string uiFont: "Geist"   // the Settings app's text (ttf-geist-variable); technical values keep `font`
    readonly property int uiFontBump: 1        // px added to uiFont text: it looks smaller than `font` at the same size
    readonly property string iconFont: "CaskaydiaCove Nerd Font Propo"
    readonly property string emojiFont: "Twemoji"
    // Text sizes: every label takes one of these (big clock digits aside)
    readonly property int fontCaption: 9     // fine print: times under a bar, key hints
    readonly property int fontSmall: 10      // secondary lines
    readonly property int fontLabel: 11      // buttons, pills, rows' details
    readonly property int fontBody: 12       // the default
    readonly property int fontTitle: 15      // a card's or pop-up's main line, search fields
    readonly property int fontHeading: 17    // a Settings page's title
    // Glyph sizes, in step with the text beside them: inline marks, the default (rows, tiles),
    // buttons, media controls, the large ones (About, the mirror)
    readonly property int iconSmall: 12
    readonly property int iconMedium: 15
    readonly property int iconLarge: 18
    readonly property int iconXLarge: 22
    readonly property int iconHuge: 26

    // Island spring
    readonly property real spring: 3.2
    readonly property real damping: 0.34   // lower = bouncier
    // Motion: every animation takes one of these speeds and curves, so things move alike
    // (the split bubble's choreography and the island's bump keep their own)
    readonly property int motionQuick: 100    // a colour on hover or press
    readonly property int motionFast: 160     // fades, a selection sliding, small moves
    readonly property int motionMedium: 240   // panels and cards resizing or moving
    readonly property int motionSlow: 360     // the island's larger moves, a highlight fading out
    readonly property int motionPulse: 650    // each half of a breathing loop (recording, Claude)
    readonly property int wrongFor: 4000      // how long a wrong password's red stays before it clears
    readonly property int ease: Easing.OutCubic       // coming in, or moving
    readonly property int easeIn: Easing.InCubic      // going away
    readonly property int easeBoth: Easing.InOutCubic // a move that runs both ways (the power bar)
    readonly property int easePop: Easing.OutBack     // the island's playful pops
    readonly property int easeLoop: Easing.InOutSine  // breathing loops
    // A panel or menu opening (the cheat sheet, a menu): it fades in
    // over motionFast while growing from this scale (motionMedium; a menu, motionFast)
    readonly property real enterScale: 0.96

    // Nerd Font (Material Design) glyphs
    function g(cp) { return String.fromCodePoint(cp) }
    readonly property var icons: ({
        volHigh: g(0xF057E), volMid: g(0xF0580), volLow: g(0xF057F), volMute: g(0xF0581),
        bright: g(0xF00E0), brightLow: g(0xF00DF),
        wifi1: g(0xF091F), wifi2: g(0xF0922), wifi3: g(0xF0925), wifi4: g(0xF0928),
        wifiOff: g(0xF092E), ethernet: g(0xF0200),
        bt: g(0xF00AF), btOff: g(0xF00B2), btConnected: g(0xF00B1),
        headphones: g(0xF02CB), speaker: g(0xF04C3), monitor: g(0xF0379), mouse: g(0xF037D),
        phone: g(0xF011C), laptop: g(0xF0322), check: g(0xF012C),
        chevronLeft: g(0xF0141), chevronRight: g(0xF0142),
        folder: g(0xF024B), trash: g(0xF0A7A), pencil: g(0xF03EB),
        bat: [g(0xF007A), g(0xF007B), g(0xF007C), g(0xF007D), g(0xF007E),
              g(0xF007F), g(0xF0080), g(0xF0081), g(0xF0082), g(0xF0079)],
        batCharging: g(0xF0084), batAlert: g(0xF0083), plug: g(0xF06A5),
        bell: g(0xF009A), bellOff: g(0xF009B),
        play: g(0xF040A), pause: g(0xF03E4), next: g(0xF04AD), prev: g(0xF04AE),
        music: g(0xF075A), enter: g(0xF0311), grid: g(0xF0570), widgets: g(0xF136B), close: g(0xF0156), keyboard: g(0xF030C), search: g(0xF0349), app: g(0xF03D6), clipboard: g(0xF0147), mic: g(0xF036C), micOff: g(0xF036D), camera: g(0xF05A0), lock: g(0xF033E), sleep: g(0xF0594), logout: g(0xF0343), reboot: g(0xF0709), power: g(0xF0425), record: g(0xF044A), open: g(0xF03CC), resets: g(0xF0450), timer: g(0xF051B), game: g(0xF0297), code: g(0xF0169), console: g(0xF018D), diagError: g(0xF0159), diagWarn: g(0xF0026), restart: g(0xF0450), plus: g(0xF0415), stop: g(0xF04DB), image: g(0xF02E9), work: g(0xF00D6), palette: g(0xF03D8), cog: g(0xF0493), info: g(0xF02FD), account: g(0xF0004), island: g(0xF104F), robot: g(0xF06A9), sparkle: g(0xF0674), docker: g(0xF0868), hammer: g(0xF08EA), heart: g(0xF02D1), github: g(0xF02A4), git: g(0xF02A2), clock: g(0xF0150), calendar: g(0xF00ED), delete: g(0xF0A7A), storage: g(0xF02CA), langPython: g(0xF0320), langNode: g(0xF0399), langTs: g(0xF06E6), langGo: g(0xF07D3), langRust: g(0xF1617), langJava: g(0xF0B37), langC: g(0xF0671), langCpp: g(0xF0672), langLua: g(0xF08B1), langRuby: g(0xF0D2D), langPhp: g(0xF031F), langHaskell: g(0xF0C92), langCsharp: g(0xF031B), langKotlin: g(0xF1219), langR: g(0xF07D4), langBash: g(0xF1183), brightness: g(0xF00DF), nightLight: g(0xF0594), battery: g(0xF0079), download: g(0xF01DA), usb: g(0xF129E), sdCard: g(0xF07EF), eject: g(0xF01EA),
        layoutScrolling: g(0xF056D), layoutDwindle: g(0xF056E), layoutMaster: g(0xF0574)
    })

    function volumeIcon(v, muted) {
        if (muted || v <= 0.001) return icons.volMute
        return v < 0.34 ? icons.volLow : v < 0.67 ? icons.volMid : icons.volHigh
    }
    // A source file's language: its name and icon (Material Design Nerd Font glyph). Drawn in
    // the island's own colours, not the languages' brand colours.
    // lang("src/main.rs") -> { name: "Rust", icon }; null for anything else.
    readonly property var languages: ({
        lua: ["Lua", 0xF08B1], py: ["Python", 0xF0320], js: ["JavaScript", 0xF031E], mjs: ["JavaScript", 0xF031E],
        cjs: ["JavaScript", 0xF031E], jsx: ["React", 0xF0708], ts: ["TypeScript", 0xF06E6], tsx: ["React", 0xF0708],
        rs: ["Rust", 0xF1617], go: ["Go", 0xF07D3], c: ["C", 0xF0671], h: ["C", 0xF0671], cpp: ["C++", 0xF0672],
        cc: ["C++", 0xF0672], hpp: ["C++", 0xF0672], rb: ["Ruby", 0xF0D2D], java: ["Java", 0xF0B37],
        cs: ["C#", 0xF031B], html: ["HTML", 0xF031D], css: ["CSS", 0xF031C], json: ["JSON", 0xF0626],
        md: ["Markdown", 0xF0354], sh: ["Shell", 0xF018D], bash: ["Shell", 0xF018D], zsh: ["Shell", 0xF018D],
        php: ["PHP", 0xF031F], qml: ["QML", 0xF0169], nix: ["Nix", 0xF1105]
    })
    function lang(file) {
        const m = /\.([A-Za-z0-9]+)$/.exec(file ?? "")
        const l = m ? languages[m[1].toLowerCase()] : null
        return l ? { name: l[0], icon: g(l[1]) } : null
    }

    function batteryIcon(pct, charging) {
        if (charging) return icons.batCharging
        return icons.bat[Math.max(0, Math.min(9, Math.ceil(pct / 10) - 1))]
    }
    function wifiIcon(strength) {
        return strength > 75 ? icons.wifi4 : strength > 50 ? icons.wifi3 : strength > 25 ? icons.wifi2 : icons.wifi1
    }
}

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.config

// The Settings window (SUPER+comma, or "settings" in the launcher). Thirteen pages:
//   Profile     the name the shell shows for you, your picture (~/.face) and the account.
//   Appearance  the colour theme every app shares (the shell, Alacritty, Neovim, Zellij, Starship,
//               eza, Yazi, fastfetch, Hyprland's window border), the wallpaper and the cursor.
//               scripts/theme does the work; the shell's own colours follow through config/Theme.qml.
//   Languages   coding languages, tools and AI assistants installed, and their versions.
//   Code & terminal  Neovim's code colours, picked apart from the theme (its own, Catppuccin,
//               Tokyo Night, …), and the terminal's font and size (Alacritty's, so Neovim's too),
//               with a preview of them all; it shares the Appearance page's place in the window.
//   Apps        default apps (browser, files, images…), and each app: open, hide, uninstall.
//   Wi-Fi & Bluetooth  networks (connect, forget, type a password) and devices (pair, connect, forget).
//   Date & Time  12 or 24-hour clock, time zone, syncing.   Storage  disks, and cleaning up.
//   Sound       volume, mute, which speaker plays and which mic records, each app's volume.
//   Display & Power  brightness, scale, night light, battery, when to dim, lock and sleep.
//   Island      what it pops up for, how long, and how it behaves (kept by config/Config.qml).
//   Shortcuts   every key binding (config/Shortcuts.qml, which the cheat sheet shows too).
//   About       the shell's version, and this computer's hardware and software (from fastfetch).
//   h/j/k/l or arrows   pick a theme, code colours or a wallpaper     Enter   use it
//   Tab                 themes / code colours / code preview / wallpapers    Esc   close
//   c (on the wallpapers)  pick the folder they come from
//   1 – 9, 0            the first ten pages (Profile … Languages), in the list's order    h at a page's left edge: the page list
Singleton {
    id: root

    property bool open: false
    function toggle() { open ? close() : show() }
    function show() {
        if (open || openWait.running) return
        refresh()
        Power.detect()                // power-profiles-daemon just installed, say
        section = 0
        profileSection = 0
        page = 1                      // Appearance
        inList = false
        editingName = false
        query = ""
        aboutInfo.running = true      // so About's details can be searched
        // From the launcher, the island is still springing shut: mapping the window then (Hyprland
        // tiling it in, the other windows moving over) made that animation stutter. Show it once
        // the island has settled, and never later than a moment.
        if (IslandState.islandAtRest && !Launcher.open) open = true
        else { openWaited = 0; openWait.restart() }
    }
    function close() { openWait.stop(); open = false }
    property int openWaited: 0
    Timer {
        id: openWait
        interval: 16
        repeat: true
        onTriggered: {
            root.openWaited += interval
            if (root.openWaited >= 80 && IslandState.islandAtRest && !Launcher.open || root.openWaited >= 600) {
                stop()
                root.open = true
            }
        }
    }

    readonly property string script: Quickshell.shellDir + "/scripts/theme"
    readonly property string pictures: Quickshell.env("HOME") + "/Pictures"
    // Wallpapers come from the folder you picked (wallpaperDirSet, kept by scripts/theme), else
    // ~/Pictures/Wallpapers, or ~/Pictures itself when there's no such folder
    property string wallpaperDirSet: ""
    onWallpaperDirSetChanged: listPictures()
    // Read the folders again; if a read is under way, once more after it (it may have the old folder)
    property bool listAgain: false
    function listPictures() { if (pictureList.running) listAgain = true; else pictureList.running = true }
    property string wallpaperDir: pictures + "/Wallpapers"
    function setWallpaperDir(dir) {   // "" for the default
        wallpaperDirSet = dir
        dirSaver.command = [script, "wallpapers", dir || "default"]
        dirSaver.running = true
    }
    Process { id: dirSaver; onExited: root.listPictures() }

    // ---- the wallpaper folder (c on the wallpapers, or Change folder…) ----
    // The desktop's folder dialog (Nautilus with xdg-desktop-portal-gnome), from scripts/pick-folder
    function chooseWallpaperDir() {
        if (folderPicker.running) return
        folderPicker.command = [Quickshell.shellDir + "/scripts/pick-folder", wallpaperDir, "Wallpaper folder"]
        folderPicker.running = true
    }
    Process {
        id: folderPicker
        stdout: StdioCollector {
            onStreamFinished: {
                const dir = text.trim()
                if (dir) root.setWallpaperDir(dir === root.pictures + "/Wallpapers" ? "" : dir)   // the default folder: kept as the default
            }
        }
    }
    readonly property string wallpaperDirShown: wallpaperDir.replace(Quickshell.env("HOME"), "~")

    // ---- what's there, and what's set ----
    property var themes: []           // [{ id, name, colors }]
    property string theme: "violet"
    property var codes: []            // code colours: [{ id, name, source, colors }]; "accent" is the theme's own
    property string code: "accent"
    // A theme's colours with some code colours, as scripts/theme combines them (for the previews)
    function combined(t, c) {
        const colors = Object.assign({}, t?.colors ?? {})
        if (!("codeComment" in colors)) colors.codeComment = colors.grey5
        return Object.assign(colors, c?.colors ?? {})
    }
    readonly property var themeNow: themes.find(t => t.id === theme)
    readonly property var codeNow: codes.find(c => c.id === code)
    property string wallpaper: ""
    property string wallpaperFile: ""  // what's shown: the picture, or a PNG copy of one hyprpaper can't read (scripts/theme)
    property var wallpapers: []       // image paths in the wallpaper folder
    property var pictureFiles: []     // image paths in ~/Pictures, for the profile picture

    // ---- pages ----
    readonly property var pages: [
        { id: "profile", name: "Profile", icon: "account" },
        { id: "appearance", name: "Appearance", icon: "palette", section: "Personal" },
        { id: "island", name: "Island", icon: "island", section: "Personal" },
        { id: "power", name: "Display & Power", icon: "laptop", section: "System" },
        { id: "network", name: "Wi-Fi & Bluetooth", icon: "wifi4", section: "System" },
        { id: "sound", name: "Sound", icon: "speaker", section: "System" },
        { id: "input", name: "Keyboard & Touchpad", icon: "mouse", section: "System" },
        { id: "datetime", name: "Date & Time", icon: "clock", section: "System" },
        { id: "storage", name: "Storage", icon: "storage", section: "System" },
        { id: "apps", name: "Apps", icon: "app", section: "Software" },
        { id: "langs", name: "Languages", icon: "code", section: "Software" },
        { id: "code", name: "Code & terminal", icon: "console", section: "Software" },
        { id: "shortcuts", name: "Shortcuts", icon: "keyboard", section: "Help" },
        { id: "about", name: "About", icon: "info", section: "Help" }
    ]
    property int page: 1
    readonly property string pageId: pages[page]?.id ?? ""
    function goTo(id) { const i = pages.findIndex(p => p.id === id); if (i >= 0) page = i }
    onPageIdChanged: {
        if (pageId === "appearance" || pageId === "code") { const o = sectionsOf(pageId); if (!o.includes(section)) section = o[0] }
        zonePicking = false; editingName = false; armed = ""
        pageLoad.restart()
    }
    // A page's details, read once you stop on it: holding j down the page list read every page
    // it passed (a process each), and each answer rebuilt a page you'd already left
    Timer {
        id: pageLoad
        interval: 150
        onTriggered: {
            const id = root.pageId
            if (id === "about") aboutInfo.running = true; if (id === "apps") root.loadApps(); if (id === "langs") langList.running = true
            if (id === "datetime") timeInfo.running = true; if (id === "storage") root.loadStorage()
        }
    }

    // Read everything once in the background shortly after the shell starts, so the first open
    // shows every page filled in rather than empty sections that load in. Opening and visiting
    // a page still read them again, so nothing goes stale. (A few seconds in: not during login.)
    Timer {
        interval: 5000
        running: true
        onTriggered: {
            root.refresh()
            aboutInfo.running = true
            root.loadApps()
            langList.running = true
            root.loadStorage()
            timeInfo.running = true
        }
    }

    function refresh() {
        loadProfile()
        themeList.running = true
        codeList.running = true
        current.running = true
        pictureList.running = true
    }
    Process {
        id: themeList
        command: [root.script, "list"]
        stdout: StdioCollector {
            // Unchanged since the last open: keep the list, or every theme card is built again
            property string last
            onStreamFinished: { if (text === last) return; last = text; try { root.themes = JSON.parse(text) } catch (e) {} }
        }
    }
    Process {
        id: codeList
        command: [root.script, "codes"]
        stdout: StdioCollector {
            property string last
            onStreamFinished: { if (text === last) return; last = text; try { root.codes = JSON.parse(text) } catch (e) {} }
        }
    }
    Process {
        id: current
        command: [root.script, "current"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const s = JSON.parse(text)
                    root.theme = s.theme ?? "violet"
                    root.code = s.code ?? "accent"
                    root.termFont = s.font ?? ""
                    root.termFontSize = s.fontSize ?? 0
                    root.syncIndexes()
                    root.fastfetchLogo = s.logo ?? "tree"
                    root.logoFileName = s.logoFile ? (s.logoName ?? "Your file") : ""
                    root.wallpaperDirSet = s.wallpaperDir ?? ""
                    if (s.wallpaper) root.wallpaper = s.wallpaper
                    root.wallpaperFile = s.wallpaperFile ?? s.wallpaper ?? ""
                } catch (e) {}
                if (!root.wallpaper) paper.running = true
            }
        }
    }
    // Never set from here yet: ask hyprpaper what's showing
    Process {
        id: paper
        command: ["hyprctl", "hyprpaper", "listactive"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /:\s*(\/.+?)\s*$/m.exec(text)
                if (m) root.wallpaper = m[1]
            }
        }
    }
    Process {
        id: pictureList
        onExited: if (root.listAgain) { root.listAgain = false; running = true }
        // "D <wallpaper folder>", then "W <path>" for each wallpaper and "P <path>" for each picture
        command: ["sh", "-c", 'p="$1"; d="$2"; [ -d "$d" ] || d="$p/Wallpapers"; [ -d "$d" ] || d="$p"; echo "D $d"; '
            + 'list() { find "$1" -maxdepth 1 -type f -iregex ".*\\.\\(png\\|jpe?g\\|webp\\|bmp\\)" | sed "s|^|$2 |"; }; '
            + 'list "$d" W; list "$p" P', "sh", root.pictures, root.wallpaperDirSet]
        stdout: StdioCollector {
            // The same pictures as last time: keep the grids (and their loaded thumbnails) as they are
            property string last
            onStreamFinished: {
                if (text === last) return
                last = text
                const rows = text.split("\n").filter(l => l.length > 2)
                const of = k => rows.filter(l => l[0] === k).map(l => l.slice(2)).sort((a, b) => a.localeCompare(b))
                root.wallpaperDir = of("D")[0] ?? root.pictures
                root.wallpapers = of("W")
                root.pictureFiles = of("P")
                thumbMaker.command = [Quickshell.shellDir + "/scripts/thumbs"].concat([...new Set(root.wallpapers.concat(root.pictureFiles))])
                thumbMaker.running = true
            }
        }
    }
    // Small copies of the pictures (scripts/thumbs, made once): the grids show these, as the
    // full-size ones took a second of every core to decode each time Settings opened
    property var thumbs: ({})             // picture -> its thumbnail
    property bool thumbsReady: false
    Process {
        id: thumbMaker
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {}
                for (const line of text.split("\n")) {
                    const [pic, thumb] = line.split("\t")
                    if (pic && thumb) m[pic] = thumb
                }
                root.thumbs = m
                root.thumbsReady = true
            }
        }
    }
    // A picture's URL for the grids: its thumbnail, else the picture itself
    function thumbUrl(path) {
        if (!path) return ""
        const f = thumbs[path] ?? path
        return "file://" + f.split("/").map(encodeURIComponent).join("/")
    }

    // ---- Terminal logo (Profile): fastfetch's, written into its config by scripts/theme (LOGOS
    // there). A file of yours, picked (c) or dropped on the preview, is kept as text: a picture
    // made ASCII art in the accent. The preview is fastfetch's own output for the picked tile ----
    property string fastfetchLogo: "tree"
    property string logoFileName: ""        // the file of yours, once there is one
    readonly property var logoChoices: [
        { id: "tree", name: "Christmas tree" }, { id: "distro", name: "Distribution" },
        { id: "small", name: "Small" }, { id: "none", name: "None" }
    ].concat(logoFileName ? [{ id: "file", name: logoFileName }] : [])
    property int logoIndex: 0
    property string logoPreview: ""         // HTML
    property string logoPreviewOf: ""
    function setFastfetchLogo(id) {
        if (id === fastfetchLogo) return
        fastfetchLogo = id
        Quickshell.execDetached([script, "logo", id])
    }
    // The preview follows the picked tile (the keys, or the pointer), a moment after it settles
    readonly property string logoShown: profileSection === 2 ? (logoChoices[logoIndex]?.id ?? fastfetchLogo) : fastfetchLogo
    onLogoShownChanged: logoPreviewWait.restart()
    Timer { id: logoPreviewWait; interval: 120; onTriggered: root.loadLogoPreview() }
    function loadLogoPreview() {
        if (logoPreviewer.running) { logoPreviewWait.restart(); return }
        logoPreviewer.command = [script, "preview", logoShown]
        logoPreviewer.running = true
    }
    Process {
        id: logoPreviewer
        stdout: StdioCollector {
            onStreamFinished: { root.logoPreview = text.trim(); root.logoPreviewOf = root.logoShown }
        }
    }
    function chooseLogoFile() {
        if (logoPicker.running) return
        logoPicker.command = [Quickshell.shellDir + "/scripts/pick-folder", "--file", pictures, "Terminal logo"]
        logoPicker.running = true
    }
    Process {
        id: logoPicker
        stdout: StdioCollector { onStreamFinished: if (text.trim()) root.useLogoFile(text.trim()) }
    }
    // A file picked or dropped: kept, and used
    function useLogoFile(path) {
        logoFileWriter.command = [script, "logofile", path.replace(/^file:\/\//, "")]
        logoFileWriter.running = true
    }
    Process {
        id: logoFileWriter
        stderr: StdioCollector { onStreamFinished: if (text.trim()) console.warn("settings:", text.trim()) }
        onExited: code => {
            if (code !== 0) return
            root.fastfetchLogo = "file"
            current.running = true          // its name, for the tile
            Qt.callLater(() => { root.logoIndex = 4; root.loadLogoPreview() })
        }
    }

    // ---- changing them ----
    property string busy: ""          // the theme id or wallpaper path being applied
    function applyTheme(id) {
        if (busy || id === theme) return
        busy = id
        theme = id                    // show it picked straight away
        applier.command = [script, "apply", id]
        applier.running = true
    }
    // ---- the terminal's font and size (Alacritty's, and so Neovim's): scripts/theme font ----
    property string termFont: ""
    property real termFontSize: 0
    property var termFonts: []            // { family, nerd }
    readonly property var termSizes: [8, 9, 10, 11, 12, 14]
    property int fontIndex: 0
    property int fontSizeIndex: 0
    Process {
        running: true
        command: [root.script, "fonts"]
        stdout: StdioCollector { onStreamFinished: { try { root.termFonts = JSON.parse(text); root.syncIndexes() } catch (e) {} } }
    }
    Process { id: fontSetter }
    function setTermFont(family, size) {
        if (!family || !size || (family === termFont && size === termFontSize)) return
        termFont = family; termFontSize = size
        fontSetter.running = false
        fontSetter.command = [script, "font", family, String(size)]
        fontSetter.running = true
    }
    function applyCode(id) {
        if (busy || id === code) return
        busy = "code:" + id
        code = id
        applier.command = [script, "code", id]
        applier.running = true
    }
    function setWallpaper(path) {
        if (busy || path === wallpaper) return
        busy = path
        wallpaper = path
        applier.command = [script, "wallpaper", path]
        applier.running = true
    }
    Process {
        id: applier
        stderr: StdioCollector {
            onStreamFinished: if (text.trim()) console.warn("settings:", text.trim())
        }
        onExited: {
            root.busy = ""
            current.running = true
            Overview.refreshWallpapers()
        }
    }

    // ---- keyboard: which section, and which item in it ----
    // Appearance: 0 themes, 3 wallpapers, 4 cursors, 5 cursor size. Code & terminal: 1 the code
    // colours, 6 fonts, 7 font sizes (2, the code preview, was a stop once: no longer). sectionOrder is their order on the page you're on
    property int section: 0
    property int themeIndex: 0
    property int codeIndex: 0
    property int wallIndex: 0
    property int cursorIndex: 0
    property int cursorSizeIndex: 0
    readonly property var sectionOrder: sectionsOf(pageId)
    function sectionsOf(id) {
        return id === "code" ? [1].concat(termFonts.length ? [6, 7] : []) : [0].concat(wallpapers.length ? [3] : []).concat(cursorThemes.length ? [4, 5] : [])
    }
    // The next section down (d 1) or up (d -1) from this one, or -1 at the end
    function sectionStep(d) {
        const i = sectionOrder.indexOf(section) + d
        return i >= 0 && i < sectionOrder.length ? sectionOrder[i] : -1
    }
    function nextSection(d) {   // Tab and Shift+Tab, round and round
        const n = sectionOrder.length
        section = sectionOrder[((sectionOrder.indexOf(section) + d) % n + n) % n]
    }

    // ---- cursors: the themes installed, with pictures of four of their cursors (scripts/cursors).
    // The one in use is taken into Config the first time, so it shows before you've picked one.
    // Applied by scripts/input (services/Power.qml runs it when these change).
    property var cursorThemes: []         // { id, name, images }
    readonly property var cursorSizes: [{ value: 16, label: "Small" }, { value: 20, label: "Normal" },
        { value: 24, label: "Large" }, { value: 32, label: "Larger" }, { value: 48, label: "Largest" }]
    Process {
        id: cursorList
        running: true
        command: [Quickshell.shellDir + "/scripts/cursors"]
        stdout: StdioCollector { onStreamFinished: {
            let r = {}
            try { r = JSON.parse(text) } catch (e) { return }
            root.cursorThemes = r.themes ?? []
            if (!Config.cursorTheme && root.cursorThemes.some(t => t.id === r.current)) Config.set("cursorTheme", r.current)
            if (!Config.cursorSize && r.size > 0) Config.set("cursorSize", r.size)
            root.syncIndexes()
        } }
    }
    function setCursor(id) { Config.set("cursorTheme", id) }
    function setCursorSize(px) { Config.set("cursorSize", px) }
    onOpenChanged: if (open) Qt.callLater(syncIndexes)
    onThemesChanged: syncIndexes()
    onCodesChanged: syncIndexes()
    onWallpapersChanged: syncIndexes()
    function syncIndexes() {
        themeIndex = Math.max(0, themes.findIndex(t => t.id === theme))
        codeIndex = Math.max(0, codes.findIndex(c => c.id === code))
        wallIndex = Math.max(0, wallpapers.indexOf(wallpaper))
        cursorIndex = Math.max(0, cursorThemes.findIndex(t => t.id === Config.cursorTheme))
        cursorSizeIndex = Math.max(0, cursorSizes.findIndex(s => s.value === Config.cursorSize))
        fontIndex = Math.max(0, termFonts.findIndex(f => f.family === termFont))
        fontSizeIndex = Math.max(0, termSizes.indexOf(termFontSize))
        avatarIndex = Math.max(0, avatarChoices.indexOf(hasAvatar ? avatarSource : ""))
    }
    property int themeColumns: 3      // all three set by the window from its width
    property int codeColumns: 3
    property int fontColumns: 3
    property int wallColumns: 3
    property int cursorColumns: 3
    // In the page list on the left: h from a page's left edge gets there, j/k switch pages,
    // l or Enter go back into the page
    property bool inList: false
    // Moving with the keys: the page scrolls under a still pointer, which would count as hovering
    // whatever slides under it and pull the pick there. Hover counts again once the mouse moves.
    property bool keyboardNav: false
    // The page showing is scrolled past its big title: one pane at a time, the header shows the
    // page's name beside the back arrow instead (the pages set it)
    property bool titleUp: false
    // j/k at the first or last item, with nowhere further to go: the page scrolls the rest of
    // the way to its top or bottom (its title, or whatever is below the last item)
    signal pageEdge(int dy)
    function move(dx, dy) {
        if (inList) {
            if (dx > 0) inList = false
            else if (dy) page = Math.max(0, Math.min(pages.length - 1, page + dy))
            return
        }
        if (pageId === "profile") { moveProfile(dx, dy); return }
        if (rowsPage(pageId)) { moveRows(pageId, dx, dy); return }
        if (pageId !== "appearance" && pageId !== "code") { if (dx < 0) inList = true; return }   // About: j/k scroll (the window)
        if (section === 0) {
            const cols = Math.max(1, themeColumns)
            const row = Math.floor(themeIndex / cols), lastRow = Math.floor((themes.length - 1) / cols)
            if (dx < 0 && themeIndex % cols === 0) inList = true
            else if (dx) themeIndex = Math.max(0, Math.min(themes.length - 1, themeIndex + dx))
            else if (dy > 0 && row < lastRow) themeIndex = Math.min(themes.length - 1, themeIndex + cols)
            else if (dy > 0 && sectionStep(1) >= 0) section = sectionStep(1)
            else if (dy < 0 && row > 0) themeIndex -= cols
            else if (dy) pageEdge(dy)
        } else if (section === 1) {
            const cols = Math.max(1, codeColumns)
            const row = Math.floor(codeIndex / cols), lastRow = Math.floor((codes.length - 1) / cols)
            if (dx < 0 && codeIndex % cols === 0) inList = true
            else if (dx) codeIndex = Math.max(0, Math.min(codes.length - 1, codeIndex + dx))
            else if (dy > 0 && row < lastRow) codeIndex = Math.min(codes.length - 1, codeIndex + cols)
            else if (dy > 0 && sectionStep(1) >= 0) section = sectionStep(1)
            else if (dy > 0) pageEdge(dy)
            else if (dy < 0 && row > 0) codeIndex -= cols
            else if (dy < 0) pageEdge(dy)
        } else if (section === 2) {
            if (dx < 0) inList = true
            else if (dy < 0) section = sectionStep(-1)
            else if (dy > 0 && sectionStep(1) >= 0) section = sectionStep(1)
            else if (dy > 0) pageEdge(dy)
        } else if (section === 6) {
            // The fonts: a grid, as the code colours
            const cols = Math.max(1, fontColumns)
            const row = Math.floor(fontIndex / cols), lastRow = Math.floor((termFonts.length - 1) / cols)
            if (dx < 0 && fontIndex % cols === 0) inList = true
            else if (dx) fontIndex = Math.max(0, Math.min(termFonts.length - 1, fontIndex + dx))
            else if (dy > 0 && row < lastRow) fontIndex = Math.min(termFonts.length - 1, fontIndex + cols)
            else if (dy < 0 && row > 0) fontIndex -= cols
            else if (dy && sectionStep(dy) >= 0) section = sectionStep(dy)
        } else if (section === 7) {
            // The sizes: one row
            if (dx < 0 && fontSizeIndex === 0) inList = true
            else if (dx) fontSizeIndex = Math.max(0, Math.min(termSizes.length - 1, fontSizeIndex + dx))
            else if (dy && sectionStep(dy) >= 0) section = sectionStep(dy)
            else if (dy) pageEdge(dy)
        } else if (section === 4) {
            const cols = Math.max(1, cursorColumns)
            const row = Math.floor(cursorIndex / cols), lastRow = Math.floor((cursorThemes.length - 1) / cols)
            if (dx < 0 && cursorIndex % cols === 0) inList = true
            else if (dx) cursorIndex = Math.max(0, Math.min(cursorThemes.length - 1, cursorIndex + dx))
            else if (dy > 0 && row < lastRow) cursorIndex = Math.min(cursorThemes.length - 1, cursorIndex + cols)
            else if (dy > 0) section = 5
            else if (dy < 0 && row > 0) cursorIndex -= cols
            else if (dy < 0) section = sectionStep(-1)
        } else if (section === 5) {
            if (dx < 0 && cursorSizeIndex === 0) inList = true
            else if (dx) cursorSizeIndex = Math.max(0, Math.min(cursorSizes.length - 1, cursorSizeIndex + dx))
            else if (dy < 0) section = 4
            else if (dy > 0 && sectionStep(1) >= 0) section = sectionStep(1)
            else if (dy > 0) pageEdge(dy)
        } else {
            if (dx < 0 && wallIndex % wallColumns === 0) { inList = true; return }
            const i = wallIndex + dx + dy * wallColumns
            if (dy < 0 && i < 0) { section = sectionStep(-1); return }
            if (i >= 0 && i < wallpapers.length) wallIndex = i
            // j onto a shorter last row, with nothing straight below: its last picture
            else if (dy > 0 && Math.floor(wallIndex / wallColumns) < Math.floor((wallpapers.length - 1) / wallColumns)) wallIndex = wallpapers.length - 1
            else if (dy > 0 && sectionStep(1) >= 0) section = sectionStep(1)
            else if (dy > 0) pageEdge(dy)
        }
    }
    function activate() {
        if (inList) { inList = false; return }
        if (rowsPage(pageId)) { stepRow(rowsOf(pageId)[rowIndex(pageId)], 1); return }
        if (pageId === "profile") {
            if (profileSection === 0) editingName = true
            else if (profileSection === 2) { if (logoChoices[logoIndex]) setFastfetchLogo(logoChoices[logoIndex].id) }
            else chooseAvatar(avatarChoices[avatarIndex] ?? "")
            return
        }
        if (pageId !== "appearance" && pageId !== "code") return
        if (section === 0) { if (themes[themeIndex]) applyTheme(themes[themeIndex].id) }
        else if (section === 1) { if (codes[codeIndex]) applyCode(codes[codeIndex].id) }
        else if (section === 3 && wallpapers[wallIndex]) setWallpaper(wallpapers[wallIndex])
        else if (section === 6 && termFonts[fontIndex]) setTermFont(termFonts[fontIndex].family, termFontSize || 9)
        else if (section === 7) setTermFont(termFont, termSizes[fontSizeIndex])
        else if (section === 4 && cursorThemes[cursorIndex]) setCursor(cursorThemes[cursorIndex].id)
        else if (section === 5 && cursorSizes[cursorSizeIndex]) setCursorSize(cursorSizes[cursorSizeIndex].value)
    }

    // ---- Profile: the name to show, and a picture (~/.face, which login screens read too) ----
    readonly property string userName: Quickshell.env("USER") ?? ""
    readonly property string home: Quickshell.env("HOME") ?? ""
    readonly property string loginShell: (Quickshell.env("SHELL") ?? "").split("/").pop()
    readonly property string profileFile: home + "/.local/share/islet/profile.json"
    readonly property string avatarPath: home + "/.face"
    property string displayName: ""       // saved, else the account's full name, else the user name
    property string fullName: ""          // from the account (getent passwd)
    property string hostName: ""
    property bool hasAvatar: false
    property int avatarVersion: 0          // bumped on change, so images reload
    readonly property string avatarUrl: hasAvatar ? "file://" + avatarPath + "?v=" + avatarVersion : ""
    readonly property string shownName: displayName || fullName || userName
    readonly property string initials: shownName.split(/\s+/).filter(w => w).slice(0, 2).map(w => w[0].toUpperCase()).join("")
    Component.onCompleted: loadProfile()

    function loadProfile() {
        profileRead.running = true
        account.running = true
        host.running = true
        avatarCheck.running = true
    }
    Process {
        id: profileRead
        command: ["cat", root.profileFile]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const p = JSON.parse(text)
                    root.displayName = p.name ?? ""
                    root.avatarSource = p.picture ?? ""
                    root.avatarCrop = p.crop ?? null
                } catch (e) {}
                root.avatarIndex = Math.max(0, root.avatarChoices.indexOf(root.hasAvatar ? root.avatarSource : ""))
            }
        }
    }
    Process {
        id: account
        command: ["getent", "passwd", root.userName]
        stdout: StdioCollector {
            onStreamFinished: root.fullName = (text.split(":")[4] ?? "").split(",")[0].trim()
        }
    }
    Process {
        id: host
        command: ["cat", "/etc/hostname"]
        stdout: StdioCollector { onStreamFinished: root.hostName = text.trim() }
    }
    Process {
        id: avatarCheck
        command: ["test", "-f", root.avatarPath]
        onExited: code => { root.hasAvatar = code === 0; root.avatarVersion++ }
    }

    function setName(name) {
        displayName = name.trim()
        saveProfile()
    }
    // profile.json: { name, picture (the file ~/.face was made from, to mark it in use), crop }
    function saveProfile() {
        profileWriter.command = ["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s\\n" "$2" > "$1"',
                                 "sh", profileFile, JSON.stringify({ name: displayName, picture: avatarSource, crop: avatarCrop })]
        profileWriter.running = true
    }
    Process { id: profileWriter }

    // The pictures to choose from: none (initials), then ~/Pictures
    readonly property var avatarChoices: [""].concat(pictureFiles)
    property int avatarIndex: 0
    property int avatarColumns: 4          // set by the window from its width
    property string avatarSource: ""       // the picture ~/.face came from
    property var avatarCrop: null          // and the part of it: { x, y, size }, as cropX… below
    // A 512px square of the crop (scripts/face, with ImageMagick: a wallpaper is megabytes), else
    // a plain copy. No crop: the middle.
    function setAvatar(path, crop) {
        avatarSource = path
        avatarCrop = path ? crop ?? null : null
        saveProfile()
        avatarWriter.command = path
            ? [Quickshell.shellDir + "/scripts/face", path, avatarPath].concat(crop ? [crop.x, crop.y, crop.size].map(String) : [])
            : ["rm", "-f", avatarPath]
        avatarWriter.running = true
    }

    // ---- cropping a picture for it: a pop-up over the window (settings/AvatarCrop.qml) ----
    // Picking a picture opens it, on the crop it was used with before, else the middle. Drag or
    // h/j/k/l move the circle's picture, scroll or +/- zoom, Enter uses it, Esc cancels.
    property bool cropping: false
    property string cropPath: ""
    property real cropX: 0.5               // the circle's centre, as a fraction of the picture's width and height
    property real cropY: 0.5
    property real cropSize: 1              // its width, as a fraction of the picture's shorter side
    property real cropAspect: 1            // the picture's width / height, once the pop-up has it
    // The circle's half-width, as a fraction of the picture's width, and of its height
    readonly property real cropHalfX: cropSize / 2 * Math.min(1, 1 / cropAspect)
    readonly property real cropHalfY: cropSize / 2 * Math.min(1, cropAspect)
    function chooseAvatar(path) {
        if (!path) { setAvatar(""); return }
        const again = hasAvatar && path === avatarSource && avatarCrop
        cropX = again ? avatarCrop.x : 0.5
        cropY = again ? avatarCrop.y : 0.5
        cropSize = again ? avatarCrop.size : 1
        cropPath = path
        cropping = true
    }
    function cropTo(x, y, size) {
        cropSize = Math.max(0.1, Math.min(1, size ?? cropSize))
        cropX = Math.max(cropHalfX, Math.min(1 - cropHalfX, x))
        cropY = Math.max(cropHalfY, Math.min(1 - cropHalfY, y))
    }
    // A tenth of the circle each step
    function cropMove(dx, dy) { cropTo(cropX + dx * cropHalfX / 5, cropY + dy * cropHalfY / 5) }
    function cropZoom(f) { cropTo(cropX, cropY, cropSize * f) }
    onCropAspectChanged: if (cropping) cropTo(cropX, cropY)
    function cropUse() {
        cropping = false
        setAvatar(cropPath, { x: +cropX.toFixed(4), y: +cropY.toFixed(4), size: +cropSize.toFixed(4) })
    }
    function cropClose() { cropping = false }
    Process {
        id: avatarWriter
        onExited: avatarCheck.running = true
    }

    // Keyboard on the Profile page: the name (Enter or i to edit), then the pictures
    property int profileSection: 0         // 0 name, 1 pictures, 2 the terminal logo
    property bool editingName: false
    function moveProfile(dx, dy) {
        if (profileSection === 0) {
            if (dx < 0) inList = true
            else if (dy > 0) profileSection = 1
            else if (dy < 0) pageEdge(dy)
            return
        }
        if (profileSection === 2) {
            if (dx < 0 && logoIndex === 0) inList = true
            else if (dx) logoIndex = Math.max(0, Math.min(logoChoices.length - 1, logoIndex + dx))
            else if (dy < 0) profileSection = 1
            else if (dy > 0) pageEdge(dy)
            return
        }
        const cols = Math.max(1, avatarColumns)
        if (dx < 0 && avatarIndex % cols === 0) { inList = true; return }
        const i = avatarIndex + dx + dy * cols
        if (dy < 0 && i < 0) { profileSection = 0; return }
        if (i >= 0 && i < avatarChoices.length) avatarIndex = i
        else if (dy > 0) { profileSection = 2; logoIndex = Math.max(0, logoChoices.findIndex(c => c.id === fastfetchLogo)) }
    }

    // ---- Search: every setting and detail, by name ----
    // Each item: { title, detail, icon, page, go } where go() opens it (page, section, picked item)
    property string query: ""
    property string shortcutFocus: ""      // the shortcut a search opened: the page scrolls to it
    property int resultIndex: 0
    onQueryChanged: resultIndex = 0
    readonly property var searchItems: {
        const items = []
        const add = (title, detail, icon, page, words, go) => items.push({ title, detail, icon, page, words: words || "", go })
        // Profile
        add("Name", shownName, "account", "profile", "profile display user rename", () => { profileSection = 0; editingName = true })
        add("Picture", "Profile picture, ~/.face", "account", "profile", "avatar photo image face profile", () => { profileSection = 1 })
        add("Terminal logo", "fastfetch's logo, or a file of yours", "console", "profile", "fastfetch logo terminal ascii distro neofetch", () => { profileSection = 2 })
        add("Account", userName + (hostName ? "@" + hostName : ""), "account", "profile", "user name full home shell computer host", () => { profileSection = 0 })
        // Appearance
        add("Theme", "Colours for the shell and every app", "palette", "appearance", "colour color accent appearance", () => { section = 0 })
        themes.forEach((t, i) => add(t.name, "Theme", "palette", "appearance", "theme colour color accent", () => { section = 0; themeIndex = i }))
        add("Code colours", "Neovim's code colours, apart from the theme", "console", "code", "code syntax highlighting neovim editor colour color scheme", () => { section = 1 })
        codes.forEach((c, i) => add(c.name, "Code colours", "console", "code", "code syntax neovim colour color scheme", () => { section = 1; codeIndex = i }))
        add("Terminal font", "Alacritty's font and size, and so Neovim's", "console", "code", "font typeface size terminal alacritty neovim monospace", () => { section = 6 })
        termFonts.forEach((f, i) => add(f.family, "Terminal font", "console", "code", "font terminal monospace", () => { section = 6; fontIndex = i }))
        add("Cursor", "The pointer's look and size", "mouse", "appearance", "cursor pointer mouse arrow theme size", () => { section = 4 })
        cursorThemes.forEach((t, i) => add(t.name, "Cursor", "mouse", "appearance", "cursor pointer mouse theme", () => { section = 4; cursorIndex = i }))
        add("Wallpaper", "Pictures in " + wallpaperDirShown, "palette", "appearance", "background picture desktop image", () => { section = 3 })
        add("Wallpaper folder", wallpaperDirShown + " · c to change it", "palette", "appearance", "wallpaper folder directory change pick location", () => { section = 3; chooseWallpaperDir() })
        wallpapers.forEach((w, i) => add(w.split("/").pop(), "Wallpaper", "image", "appearance", "wallpaper background picture", () => { section = 3; wallIndex = i }))
        // Island
        add("Island", "What it shows, and how it behaves", "island", "island", "notch pill dynamic popup", () => { islandIndex = 0 })
        islandRows.forEach((row, i) => add(row.title, row.detail || row.group, "island", "island", "island " + row.group, () => { islandIndex = i }))
        // Display & Power
        add("Display & Power", "Brightness, scale, battery, sleep", "laptop", "power", "display screen power battery sleep idle", () => { powerIndex = 0 })
        powerRows.forEach((row, i) => add(row.title, row.detail || row.group, "laptop", "power", "display power " + row.group, () => { powerIndex = i }))
        // Wi-Fi & Bluetooth
        add("Wi-Fi & Bluetooth", "Networks and devices", "wifi4", "network", "wifi wi-fi wireless network internet bluetooth headphones pair devices", () => { networkIndex = 0 })
        add("Wi-Fi", "On or off, and the networks nearby", "wifi4", "network", "wifi wireless network internet", () => { networkIndex = 0 })
        add("Bluetooth", "On or off, and your devices", "bt", "network", "bluetooth pair devices headphones", () => { networkIndex = Math.max(0, networkRows.findIndex(r => r.group === "Bluetooth")) })
        // Keyboard & Touchpad
        add("Keyboard & Touchpad", "Layout, key repeat, tap to click, scrolling, pointer speed", "mouse", "input", "keyboard touchpad trackpad mouse pointer layout input", () => { inputIndex = 0 })
        inputRows.forEach((row, i) => add(row.title, row.detail || row.group, "mouse", "input", "input " + row.group, () => { inputIndex = i }))
        // Date & Time, Storage
        add("Date & Time", "Clock format, time zone, syncing", "clock", "datetime", "date time clock 24 hour timezone zone sync ntp", () => { datetimeIndex = 0 })
        add("24-hour clock", "Date & Time", "clock", "datetime", "clock time format 24 hour military", () => { datetimeIndex = 1 })
        add("Time zone", "Date & Time", "clock", "datetime", "timezone zone", () => { datetimeIndex = 3 })
        add("Storage", "Disk space, and cleaning up", "storage", "storage", "storage disk space free full clean cache trash logs packages", () => { storageIndex = 0 })
        add("Empty the trash", "Storage", "storage", "storage", "trash bin delete", () => { storageIndex = Math.max(0, storageRows.findIndex(r => r.title === "Trash")) })
        add("Clean the package cache", "Storage", "storage", "storage", "pacman cache paccache packages", () => { storageIndex = Math.max(0, storageRows.findIndex(r => r.title === "Package cache")) })
        // Sound
        add("Sound", "Volume, speakers, headphones, microphone", "speaker", "sound", "sound audio volume speaker headphones microphone mic output input", () => { soundIndex = 0 })
        soundRows.forEach((row, i) => add(row.title, row.detail || row.group, "speaker", "sound", "sound audio " + row.group, () => { soundIndex = i }))
        // Apps: the defaults and each app
        add("Apps", "Default apps, and every installed app", "app", "apps", "apps applications programs installed default uninstall remove hide updates upgrade update packages", () => { appsIndex = 0 })
        appsRows.forEach((row, i) => add(row.group === "Default apps" ? "Default: " + row.title : row.title,
            row.group === "Default apps" ? "Which app opens them" : row.detail, "app", "apps", "apps " + row.group, () => { appsIndex = i }))
        // Languages
        add("Languages", "Coding languages and their versions", "code", "langs", "languages coding programming compilers toolchains versions develop", () => { langsIndex = 0 })
        langsRows.forEach((row, i) => add(row.title, row.group, "code", "langs", "language coding tool ai " + row.group, () => { langsIndex = i }))
        // Shortcuts: each one; opening it scrolls to it and lights it up
        add("Shortcuts", "Every key binding", "keyboard", "shortcuts", "keys keyboard bindings hotkeys cheat sheet", () => {})
        Shortcuts.groups.forEach(g => g.items.forEach(it => add(it.text, it.keys.join(" + ") + "  ·  " + g.title, "keyboard", "shortcuts",
            "shortcut key keyboard binding", () => { shortcutFocus = ""; shortcutFocus = it.text })))
        // About
        add("About", "Version, hardware and software", "info", "about", "version system info computer", () => {})
        computer.concat(software).forEach(row => add(row.label, row.value, "info", "about", "about", () => {}))
        if (quickshellVersion) add("Quickshell", quickshellVersion, "info", "about", "about version", () => {})
        return items
    }
    // Every word typed has to appear in the title, the detail or the item's other words
    readonly property var results: {
        const words = query.toLowerCase().split(/\s+/).filter(w => w)
        if (!words.length) return []
        return searchItems
            .map(it => ({ it, hay: (it.title + " " + it.detail + " " + it.words).toLowerCase(), t: it.title.toLowerCase() }))
            .filter(x => words.every(w => x.hay.includes(w)))
            // Titles that start with what's typed first
            .sort((a, b) => (b.t.startsWith(words[0]) - a.t.startsWith(words[0])))
            .slice(0, 50)
            .map(x => x.it)
    }
    function moveResult(d) { resultIndex = Math.max(0, Math.min(results.length - 1, resultIndex + d)) }
    function openResult(i) {
        const it = results[i ?? resultIndex]
        if (!it) return
        query = ""
        inList = false
        goTo(it.page)
        it.go()
    }

    // ---- Island: its settings live in Config (~/.local/share/islet/island.json) ----
    // Each row a switch (Enter or Space flips it) or a choice (h/l pick, Enter steps on)
    readonly property var islandRows: {
        const sec = ms => (ms / 1000) + " s"
        const times = list => list.map(v => ({ value: v, label: sec(v) }))
        return [
            { group: "Behaviour", key: "position", title: "Position", detail: "Where along the edge the island sits (SUPER+ALT+Left/Right a step)",
              options: [["left", "Left"], ["center", "Centre"], ["right", "Right"]].map(([value, label]) => ({ value, label })) },
            { group: "Behaviour", key: "bottom", title: "At the bottom", detail: "The island sits at the bottom edge and opens upward (SUPER+ALT+Down, Up to go back)" },
            { group: "Behaviour", key: "dotted", title: "Rest as a dot", detail: "The island shrinks to a dot when nothing's showing, so it covers nothing (SUPER+I)" },
            { group: "Behaviour", key: "hoverDelay", title: "Open on hover after",
              options: [{ value: 0, label: "At once" }].concat(times([150, 300, 600]), [{ value: -1, label: "Never" }]) },
            { group: "Behaviour", key: "clickThrough", title: "Clicks go through the resting pill", detail: "Click what's under it instead, and hovering doesn't open it. SUPER+D opens the dashboard; notifications and other pop-ups still take clicks" },
            { group: "Behaviour", key: "hotCorner", title: "Hot corner", detail: "Rest the pointer in the top-right corner to open the overview" },
            { group: "Behaviour", key: "mountDrives", title: "Open USB drives as they're plugged in", detail: "Mounts a USB drive or SD card straight away, so its files are ready. It shows on the desktop either way; right-click it to eject" },
            { group: "Behaviour", key: "split", title: "Split island", detail: "With two things going on (music and a timer, say), the second shows in a bubble beside the island. Click the bubble to swap them" },
            { group: "Pop-ups", key: "showNotifications", title: "Notifications", detail: "Off: they still go to the history, and urgent ones still pop up" },
            { group: "Pop-ups", key: "showFocusEvents", title: "Window and workspace switches" },
            { group: "Pop-ups", key: "showOsd", title: "Volume and brightness" },
            { group: "Pop-ups", key: "showPower", title: "Charging and battery" },
            { group: "Pop-ups", key: "showNetwork", title: "Wi-Fi and network" },
            { group: "Pop-ups", key: "showPrivacy", title: "Microphone and camera use", detail: "The dots beside the island stay on either way" },
            { group: "Pop-ups", key: "showMicMute", title: "Microphone mute key" },
            { group: "Pop-ups", key: "showKeyboard", title: "Caps Lock and keyboard layout", detail: "When Caps Lock turns on or off, or you switch layouts" },
            { group: "Pop-ups", key: "showCaptures", title: "Screenshots and recordings", detail: "The preview you can click to open" },
            { group: "Pop-ups", key: "showClaude", title: "Claude Code", detail: "When it needs you, when a long turn is done, high usage" },
            { group: "Pop-ups", key: "showShifts", title: "Work shift reminders", detail: "An hour and 15 minutes before" },
            { group: "Pop-ups", key: "showMedia", title: "Now playing", detail: "The cover and title in the pill while music or a video plays. Off: the pill stays the clock, and the controls are still in the dashboard" },
            { group: "Pop-ups", key: "showDownloads", title: "Downloads", detail: "How far a browser download has got, in the bubble beside the island, and when it's done (click to open)" },
            { group: "Pop-ups", key: "showDrives", title: "USB drives and SD cards", detail: "Plugged in (click to open), safe to remove after ejecting, or pulled out without ejecting" },
            { group: "Pop-ups", key: "showAttention", title: "Apps asking for attention", detail: "A terminal bell, a browser or chat wanting you. Click to go to the window" },
            { group: "Pop-ups", key: "showCommands", title: "Finished commands", detail: "A terminal command that ran 10 seconds or more, when you're not in its terminal (scripts/island-hook.sh)" },
            { group: "Timing", key: "notifTimeout", title: "Notifications stay", options: times([3000, 5000, 8000, 12000]) },
            { group: "Timing", key: "statusTimeout", title: "Other pop-ups stay", options: times([1500, 2500, 4000]) },
            { group: "Timing", key: "shotTimeout", title: "Screenshot previews stay", options: times([2000, 4000, 8000]) },
            { group: "Timing", key: "osdTimeout", title: "Volume and brightness stay", options: times([1000, 1500, 3000]) },
            { group: "Timing", key: "lowBattery", title: "Low battery warning at", options: [10, 15, 20, 25].map(v => ({ value: v, label: v + "%" })) },
        ]
    }
    // ---- Display & Power: brightness, scale, night light, battery, idle (services/Power.qml) ----
    // Rows with get() and set(v) of their own; kind "slider" (0 to 1) or "info" (value() is text);
    // disabled ones explain what they need in their detail.
    readonly property var powerRows: {
        const min = s => s ? (s >= 3600 ? (s / 3600) + " h" : (s / 60) + " min") : "Never"
        const after = list => list.map(v => ({ value: v, label: min(v) }))
        const cfg = key => ({ key, get: () => Config[key], set: v => Config.set(key, v) })
        const rows = [
            Brightness.available
                ? { group: "Display", title: "Brightness", kind: "slider", get: () => Brightness.value, set: v => Brightness.set(v) }
                : { group: "Display", title: "Brightness", kind: "info", value: () => "No backlight to set" },
            Object.assign(cfg("scale"), { group: "Display", title: "Scale",
                options: [{ value: 0, label: "Auto" }].concat([1, 1.25, 1.5, 2].map(v => ({ value: v, label: (v * 100) + "%" }))) }),
            Object.assign(cfg("nightLight"), { group: "Display", title: "Night light", disabled: !Power.hasSunset,
                detail: Power.hasSunset ? "Warmer colours, easier on the eyes at night" : "Needs hyprsunset: sudo pacman -S hyprsunset" }),
            Object.assign(cfg("nightTemp"), { group: "Display", title: "Night light warmth", disabled: !Power.hasSunset,
                options: [[5500, "Slight"], [4500, "Warm"], [3500, "Warmer"], [2700, "Warmest"]].map(([value, label]) => ({ value, label })) }),
        ]
        if (Battery.available) {
            rows.push({ group: "Battery", title: "Battery", kind: "info", value: () =>
                Battery.percent + "%  ·  " + (Battery.full ? "Full" : Battery.charging ? "Charging" + (Power.timeToFull ? ", full in " + Power.duration(Power.timeToFull) : "")
                    : Battery.pluggedIn ? "Plugged in" : "On battery" + (Power.timeToEmpty ? ", " + Power.duration(Power.timeToEmpty) + " left" : "")) })
            if (Power.chargeLimit > 0 && Power.chargeLimit < 100)
                rows.push({ group: "Battery", title: "Charge limit", kind: "info", detail: "Set in the firmware, to keep the battery healthy", value: () => "Stops at " + Power.chargeLimit + "%" })
            if (Power.health >= 0)
                rows.push({ group: "Battery", title: "Health", kind: "info", detail: "What it holds now, against new", value: () => Power.health + "%" })
            if (Power.profiles.length)
                rows.push({ group: "Battery", title: "Power mode", disabled: !Power.hasProfiles,
                    detail: Power.hasProfiles ? "Saver for battery life, Performance for speed. The battery tile in the dashboard switches it too" : "Switching needs power-profiles-daemon: sudo pacman -S power-profiles-daemon",
                    get: () => Power.profile, set: v => Power.setProfile(v),
                    options: Power.profiles.map(p => ({ value: p, label: Power.profileName(p) })) })
        }
        if (Battery.available)
            rows.push(Object.assign(cfg("batterySaver"), { group: "Battery", title: "Battery saver",
                detail: "While unplugged: the power-saver mode" + (Power.hasProfiles ? "" : " (needs power-profiles-daemon)")
                    + ", no blur or shadows, and a still Claude spinner. All back when you plug in" }))
        rows.push(
            Object.assign(cfg("idleDim"), { group: "Screen and sleep", title: "Dim the screen after", options: after([0, 120, 300, 600]) }),
            Object.assign(cfg("idleScreenOff"), { group: "Screen and sleep", title: "Turn the screen off after", options: after([0, 300, 600, 900, 1800]) }),
            Object.assign(cfg("idleLock"), { group: "Screen and sleep", title: "Lock after", options: after([0, 300, 600, 1800, 3600]) }),
            Object.assign(cfg("idleSuspend"), { group: "Screen and sleep", title: "Suspend after", detail: "Locks first", options: after([0, 1800, 3600, 7200]) }),
        )
        return rows
    }

    // ---- Sound: volume and mute, which device plays and records, and each app playing ----
    // PipeWire's own state: no file of ours. Devices come from services/Sound.qml.
    readonly property var appStreams: (Pipewire.nodes.values ?? []).filter(n => n.audio && n.isStream && !n.isSink)
    // Volumes and mute states are only kept up to date for what's tracked: while the page shows
    PwObjectTracker { objects: root.open && root.pageId === "sound" ? Sound.devices.concat(root.appStreams) : [] }
    readonly property var soundRows: {
        const vol = node => ({ kind: "slider", get: () => node?.audio?.volume ?? 0, set: v => { if (node?.audio) node.audio.volume = v } })
        const mute = node => ({ get: () => node?.audio?.muted ?? false, set: v => { if (node?.audio) node.audio.muted = v } })
        const pick = n => ({ kind: "pick", title: Sound.label(n), detail: Sound.bluetooth(n) ? "Bluetooth" : "",
                             get: () => Sound.isDefault(n),
                             set: () => { if (n.isSink) Pipewire.preferredDefaultAudioSink = n; else Pipewire.preferredDefaultAudioSource = n } })
        const out = Sound.output, inp = Sound.input
        const rows = [
            Object.assign(vol(out), { group: "Output", title: "Volume", disabled: !out }),
            Object.assign(mute(out), { group: "Output", title: "Mute", disabled: !out }),
        ]
        Sound.outputs.forEach(n => rows.push(Object.assign(pick(n), { group: "Play through" })))
        rows.push(
            Object.assign(vol(inp), { group: "Input", title: "Microphone volume", disabled: !inp }),
            Object.assign(mute(inp), { group: "Input", title: "Mute microphone", detail: "The mic mute key does this too", disabled: !inp }),
        )
        Sound.inputs.forEach(n => rows.push(Object.assign(pick(n), { group: "Record from" })))
        // Each app playing now: its own volume
        appStreams.forEach(n => rows.push(Object.assign(vol(n), { group: "Apps playing",
            title: n.properties?.["application.name"] || n.description || n.name || "App",
            detail: n.properties?.["media.name"] ?? "" })))
        if (!appStreams.length) rows.push({ group: "Apps playing", kind: "info", title: "Nothing's playing", value: () => "" })
        return rows
    }

    // ---- Apps: the default app for each kind of file, and every installed app ----
    // scripts/apps reads the packages and the defaults (xdg-mime); the apps are the launcher's own
    // list (DesktopEntries), hidden ones included so they can be shown again.
    property var appInfo: ({ apps: {}, defaults: {}, kinds: {} })
    Process {
        id: appList
        command: [Quickshell.shellDir + "/scripts/apps", "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.appInfo = JSON.parse(text) } catch (e) {} } }
    }
    function loadApps() { appList.running = true }
    // An app (a .desktop file) appeared or went: read again, while the page shows
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { if (root.open && root.pageId === "apps") root.loadApps() }
    }
    readonly property var allApps: DesktopEntries.applications.values.filter(a => !a.noDisplay)
        .sort((x, y) => x.name.localeCompare(y.name))
    function appIcon(a) { return a?.icon ? Quickshell.iconPath(a.icon, true) : "" }
    function bytes(n) { return n >= 1e9 ? (n / 1e9).toFixed(1) + " GB" : n >= 1e6 ? Math.round(n / 1e6) + " MB" : Math.max(1, Math.round(n / 1e3)) + " KB" }
    // "Sure?" on a button that needs a second press: "<row id>:<label>"
    property string armed: ""
    property int rowButton: 0
    onAppsIndexChanged: { rowButton = 0; armed = "" }
    function uninstall(a, info) {
        const cmd = info.flatpak ? "flatpak uninstall " + a.id : "sudo pacman -Rns " + info.pkg
        // In a terminal: it asks for the password, and shows what else goes with it
        Quickshell.execDetached(Config.term({ title: "Uninstall " + a.name, cmd: ["bash", "-c",
            cmd + "; echo; read -n1 -s -p 'Press any key to close'"] }))
    }
    readonly property var appsRows: {
        const info = appInfo.apps, defaults = appInfo.defaults, kinds = appInfo.kinds
        const names = { browser: "Web browser", files: "Files", images: "Images", videos: "Videos",
                        music: "Music", pdf: "PDFs", text: "Text files" }
        const rows = []
        // Pending package updates (services/Updates): upgrade in a terminal, or check again
        const n = Updates.count
        rows.push({ group: "Updates", kind: "buttons", id: "updates", glyph: Theme.icons.restart, dim: !n && !Updates.upgrading,
            title: Updates.upgrading ? "Updating…" : n ? `${n} update${n > 1 ? "s" : ""} to install`
                : Updates.checked ? "Everything's up to date" : "Not checked yet",
            detail: Updates.checking ? "Checking…" : !Updates.checked ? "The first check runs a minute after the shell starts"
                : n ? [Updates.repo ? Updates.repo + " from the repos" : "", Updates.aur ? Updates.aur + " from the AUR" : ""].filter(t => t).join("  ·  ") + "  ·  installs in a terminal"
                : "Checked hourly",
            buttons: () => (n && !Updates.upgrading ? [{ label: "Update", run: () => { Updates.upgrade(); root.close() } }] : [])
                .concat(Updates.upgrading ? [] : [{ label: Updates.checked ? "Check again" : "Check now", run: () => Updates.check() }]) })
        for (const kind of Object.keys(names)) {
            const types = kinds[kind] ?? []
            // Who can open it: apps that say they open any of its types
            const can = allApps.filter(a => (info[a.id]?.mimes ?? []).some(m => types.includes(m)))
            if (!can.length && !defaults[kind]) continue
            const opts = can.map(a => ({ value: a.id, label: a.name, icon: appIcon(a) }))
            const cur = defaults[kind]
            if (cur && !opts.some(o => o.value === cur)) {
                const a = DesktopEntries.byId(cur)
                opts.unshift({ value: cur, label: a?.name ?? cur, icon: appIcon(a) })
            }
            rows.push({ group: "Default apps", title: names[kind], cycle: true, options: opts,
                get: () => root.appInfo.defaults[kind] ?? "",
                set: v => {
                    Quickshell.execDetached([Quickshell.shellDir + "/scripts/apps", "default", kind, v])
                    const d = Object.assign({}, root.appInfo.defaults); d[kind] = v
                    root.appInfo = Object.assign({}, root.appInfo, { defaults: d })
                } })
        }
        for (const a of allApps) {
            const i = info[a.id] ?? {}
            const hidden = Config.hiddenApps.includes(a.id)
            const where = i.flatpak ? "Flatpak" : i.pkg ? i.pkg + (i.size ? "  ·  " + bytes(i.size) : "") : "Added by hand"
            rows.push({ group: "Installed", kind: "buttons", id: a.id, title: a.name, icon: appIcon(a),
                detail: (hidden ? "Hidden from the launcher  ·  " : "") + where,
                buttons: () => {
                    const b = [{ label: "Open", run: () => { a.execute(); root.close() } },
                               { label: hidden ? "Show" : "Hide",
                                 run: () => Config.set("hiddenApps", hidden ? Config.hiddenApps.filter(x => x !== a.id) : Config.hiddenApps.concat([a.id])) }]
                    if (i.pkg || i.flatpak) b.push({ label: "Uninstall", danger: true, confirm: true, run: () => root.uninstall(a, i) })
                    return b
                } })
        }
        return rows
    }
    // A button: confirm-first ones say "Sure?" and run on the second press
    function pressButton(row, i) {
        const b = row.buttons()[i]
        if (!b) return
        const key = row.id + ":" + b.label
        if (b.confirm && armed !== key) { armed = key; return }
        armed = ""
        b.run()
    }

    // ---- Wi-Fi & Bluetooth: services/Wifi.qml (nmcli) and services/Bt.qml (BlueZ), as the island's pickers ----
    // While the page shows, Wi-Fi scans and Bluetooth looks for devices nearby
    readonly property bool networkShown: open && pageId === "network" && !query
    onNetworkShownChanged: { Wifi.settingsLooking = networkShown; Bt.settingsLooking = networkShown }
    // The Wi-Fi password field, as the island's: it pops in, shrinks away when it closes, and a
    // wrong password shakes the network's row and gives the keys back to the list. The rows are
    // made again whenever Wi-Fi changes, so what's happening is kept here, not in them.
    readonly property string wifiField: Wifi.trying || Wifi.asking   // the network whose field shows
    property string wifiFieldWas: ""
    property string wifiClosing: ""         // its field shrinking away, a moment, before the row comes back
    property string wifiOpened: ""          // its field has popped in already (a remade row doesn't pop again)
    property string wifiShake: ""           // a wrong password, for the row once it's back
    property string wifiBack: ""            // the row back from its field: its buttons pop in
    onWifiFieldChanged: {
        if (wifiField) wifiClosing = ""
        else if (wifiFieldWas) { wifiClosing = wifiFieldWas; wifiOpened = ""; wifiClosed.restart() }
        wifiFieldWas = wifiField
    }
    Timer {
        id: wifiClosed
        interval: Theme.motionFast
        onTriggered: {
            const ssid = root.wifiClosing
            root.wifiBack = ssid
            root.wifiClosing = ""
            // The selection back on the network (an error line above may have moved it)
            const i = root.networkRows.findIndex(r => r.id === "wifi:" + ssid)
            if (i >= 0) root.networkIndex = i
        }
    }
    Connections { target: Wifi; function onWrongPassword(ssid) { root.wifiShake = ssid } }
    function wifiEnter(ssid) { if (wifiOpened === ssid) return false; wifiOpened = ssid; return true }
    function wifiTakeBack(ssid) { if (wifiBack !== ssid) return false; wifiBack = ""; return true }
    function wifiTakeShake(ssid) { if (wifiShake !== ssid) return false; wifiShake = ""; return true }
    readonly property var networkRows: {
        const rows = [{ group: "Wi-Fi", title: "Wi-Fi", glyph: Wifi.enabled ? Theme.icons.wifi4 : Theme.icons.wifiOff,
                        detail: !Wifi.enabled ? "Off" : Wifi.networks.find(n => n.inUse) ? "Connected to " + Wifi.networks.find(n => n.inUse).ssid : "Not connected",
                        get: () => Wifi.enabled, set: v => Wifi.setEnabled(v) }]
        // A wrong password shows on its network's row instead (the list doesn't shift under you)
        if (Wifi.error && !Wifi.error.startsWith("Wrong password")) rows.push({ group: "Wi-Fi", kind: "info", title: Wifi.error, error: true, value: () => "" })
        if (Wifi.enabled) {
            for (const n of Wifi.networks) {
                // Typing its password, waiting to hear if it was right, or the field closing
                const closing = root.wifiClosing === n.ssid
                if (Wifi.asking === n.ssid || Wifi.trying === n.ssid || closing) {
                    rows.push({ group: "Wi-Fi", kind: "entry", id: "wifi-pass", title: n.ssid, glyph: Theme.wifiIcon(n.signal),
                        detail: Wifi.trying === n.ssid ? "Connecting…" : "Password", secret: true,
                        checking: () => Wifi.trying === n.ssid, closing: closing, enter: () => root.wifiEnter(n.ssid),
                        submit: t => Wifi.submitPassword(t), cancel: () => { Wifi.asking = "" } })
                    continue
                }
                const wrong = Wifi.error === "Wrong password for " + n.ssid
                const status = Wifi.connecting === n.ssid ? "Connecting…" : wrong ? "Wrong password · ↵ try again"
                    : n.inUse ? "Connected" : n.saved ? "Saved" : n.secure ? "Needs a password" : "Open"
                rows.push({ group: "Wi-Fi", kind: "buttons", id: "wifi:" + n.ssid, title: n.ssid, glyph: Theme.wifiIcon(n.signal),
                    dim: !n.inUse, detail: status + "  ·  " + n.signal + "%", detailError: wrong,
                    back: () => root.wifiTakeBack(n.ssid), shake: () => root.wifiTakeShake(n.ssid),
                    buttons: () => [{ label: n.inUse ? "Disconnect" : "Connect", run: () => Wifi.activate(Wifi.networks.indexOf(n)) }]
                        .concat(n.saved ? [{ label: "Forget", danger: true, confirm: true, run: () => Wifi.forget(Wifi.networks.indexOf(n)) }] : []) })
            }
            rows.push({ group: "Wi-Fi", kind: "buttons", id: "wifi-scan", title: Wifi.scanning ? "Looking for networks…" : Wifi.networks.length + " networks nearby",
                glyph: Theme.icons.search, dim: true, buttons: () => [{ label: "Look again", run: () => Wifi.rescan() }] })
        }
        if (!Bt.available) {
            rows.push({ group: "Bluetooth", kind: "info", title: "Bluetooth", glyph: Theme.icons.btOff,
                detail: "No adapter, or the bluetooth service isn't running (systemctl enable --now bluetooth)", value: () => "" })
            return rows
        }
        rows.push({ group: "Bluetooth", title: "Bluetooth", glyph: !Bt.enabled ? Theme.icons.btOff : Bt.connected.length ? Theme.icons.btConnected : Theme.icons.bt,
            detail: !Bt.enabled ? "Off" : Bt.connected.length ? "Connected to " + Bt.connected.map(d => Bt.label(d)).join(", ") : Bt.scanning ? "Looking for devices…" : "On",
            get: () => Bt.enabled, set: v => Bt.setEnabled(v) })
        if (Bt.error) rows.push({ group: "Bluetooth", kind: "info", title: Bt.error, error: true, value: () => "" })
        if (Bt.enabled) {
            const device = (d, group) => {
                const state = Bt.pairing === d ? "Pairing…" : Bt.connecting === d ? "Connecting…" : Bt.busy(d) ? "…"
                    : d.connected ? "Connected" + (d.batteryAvailable ? "  ·  " + Math.round(d.battery * 100) + "%" : "")
                    : d.paired ? "Not connected" : "Not paired"
                return { group, kind: "buttons", id: "bt:" + d.address, title: Bt.label(d), glyph: Bt.deviceIcon(d), dim: !d.connected, detail: state,
                    buttons: () => [{ label: d.connected ? "Disconnect" : d.paired ? "Connect" : "Pair", run: () => Bt.use(d) }]
                        .concat(d.paired ? [{ label: "Forget", danger: true, confirm: true, run: () => Bt.forgetDevice(d) }] : []) }
            }
            Bt.paired.forEach(d => rows.push(device(d, "My devices")))
            Bt.nearby.forEach(d => rows.push(device(d, "Nearby")))
            if (!Bt.nearby.length) rows.push({ group: "Nearby", kind: "info", title: Bt.scanning ? "Looking for devices…" : "Nothing nearby",
                detail: "Put the device in pairing mode", value: () => "" })
        }
        return rows
    }

    // A command that needs root, in a terminal: it asks for the password there, and shows what happens
    function inTerminal(title, cmd, after) {
        Quickshell.execDetached(Config.term({ title, cmd: ["bash", "-c",
            cmd + "; echo; read -n1 -s -p 'Press any key to close'"] }))
    }

    // ---- Date & Time: the clock's format (Config), the time zone and syncing (timedatectl) ----
    SystemClock { id: clock; precision: SystemClock.Seconds; enabled: root.open && root.pageId === "datetime" }
    property var timeState: ({ zone: "", ntp: false, synced: false })
    Process {
        id: timeInfo
        command: ["timedatectl", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = {}
                text.split("\n").forEach(l => { const i = l.indexOf("="); if (i > 0) f[l.slice(0, i)] = l.slice(i + 1) })
                root.timeState = { zone: f.Timezone ?? "", ntp: f.NTP === "yes", synced: f.NTPSynchronized === "yes" }
            }
        }
    }
    // Back from the terminal: read again (the window comes back into focus)
    Timer { interval: 4000; repeat: true; running: root.open && root.pageId === "datetime"; onTriggered: timeInfo.running = true }
    // Changing the time zone or syncing: timedatectl asks polkit, and the island asks for your password
    Process {
        id: timedateSet
        onExited: timeInfo.running = true
    }
    function timedate(args) { timedateSet.command = ["timedatectl"].concat(args); timedateSet.running = true }
    property bool zonePicking: false
    property var timezones: []
    Process {
        id: zoneList
        command: ["timedatectl", "list-timezones"]
        stdout: StdioCollector { onStreamFinished: root.timezones = text.trim().split("\n").filter(z => z) }
    }
    // The date as its own string: it changes once a day, so the rows aren't rebuilt every second
    readonly property string today: clock.date ? Qt.formatDateTime(clock.date, "dddd, d MMMM yyyy") : ""
    readonly property var datetimeRows: {
        const zone = timeState.zone
        return [
            { group: "Now", kind: "info", title: today, glyph: Theme.icons.clock,
              detail: zone, value: () => Qt.formatDateTime(clock.date, Config.clock24 ? "HH:mm:ss" : "h:mm:ss AP") },
            { group: "Clock", key: "clock24", title: "24-hour clock", detail: Config.clock24 ? "14:05" : "2:05 PM" },
            { group: "Time zone and syncing", title: "Set the time automatically",
              detail: timeState.ntp ? (timeState.synced ? "From the internet, in sync" : "From the internet, not in sync yet") : "Off: the time is set by hand",
              get: () => root.timeState.ntp,
              set: v => root.timedate(["set-ntp", v ? "true" : "false"]) },
            // Change: a search box with the zones that match, here in the page
            zonePicking
                ? { group: "Time zone and syncing", kind: "picker", id: "tz", title: "Time zone", detail: "Now " + (zone || "unknown"),
                    items: timezones, placeholder: "Search: a city, or a region like Europe",
                    pick: z => { root.zonePicking = false; root.timedate(["set-timezone", z]) }, cancel: () => { root.zonePicking = false } }
                : { group: "Time zone and syncing", kind: "buttons", id: "tz", title: "Time zone", detail: zone || "Unknown",
                    buttons: () => [{ label: "Change", run: () => { root.zonePicking = true; zoneList.running = true } }] },
        ]
    }

    // ---- Storage: disks, and what can be cleaned up (scripts/storage) ----
    property var storage: null
    property bool measuring: false
    Process {
        id: storageList
        command: [Quickshell.shellDir + "/scripts/storage", "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.storage = JSON.parse(text) } catch (e) {} root.measuring = false } }
    }
    function loadStorage() { if (!storageList.running) { measuring = true; storageList.running = true } }
    Process {
        id: storageClean
        onExited: root.loadStorage()
    }
    function cleanMine(what) { storageClean.command = [Quickshell.shellDir + "/scripts/storage", "clean", what]; storageClean.running = true }
    readonly property var storageRows: {
        const s = storage
        if (!s) return [{ group: "Disks", kind: "info", title: "Measuring…", value: () => "" }]
        const names = { "/": "System", "/home": "Home", "/boot": "Boot" }
        const rows = s.disks.map(d => ({ group: "Disks", kind: "meter", glyph: Theme.icons.storage, title: names[d.mount] ?? d.mount,
            detail: bytes(d.free) + " free of " + bytes(d.size),
            value: () => d.used / Math.max(1, d.used + d.free) }))
        const clean = (title, size, detail, buttons) => rows.push({ group: "Clean up", kind: "buttons", id: "clean:" + title, title,
            detail: detail, glyph: Theme.icons.delete ?? Theme.icons.close, dim: !size, size, buttons: () => size ? buttons : [] })
        clean("Package cache", s.pkgcache, bytes(s.pkgcache) + "  ·  old versions of packages; keeps the one before each, for going back",
            [{ label: "Clean", confirm: true, run: () => root.inTerminal("Clean the package cache", "sudo paccache -rk1 && sudo paccache -ruk0") }])
        clean("Unused packages", s.orphans.count, s.orphans.count ? s.orphans.count + " packages, " + bytes(s.orphans.size) + "  ·  installed for something since removed" : "None",
            [{ label: "Remove", confirm: true, run: () => root.inTerminal("Remove unused packages", "sudo pacman -Rns $(pacman -Qdtq)") }])
        clean("Trash", s.trash, s.trash ? bytes(s.trash) : "Empty",
            [{ label: "Empty", confirm: true, run: () => root.cleanMine("trash") }])
        clean("System logs", s.journal, bytes(s.journal) + "  ·  keeps the last 200 MB",
            [{ label: "Trim", confirm: true, run: () => root.inTerminal("Trim the system logs", "sudo journalctl --vacuum-size=200M") }])
        clean("Thumbnails", s.thumbs, bytes(s.thumbs) + "  ·  made again when needed",
            [{ label: "Clear", run: () => root.cleanMine("thumbs") }])
        if (s.clipboard >= 0)
            clean("Clipboard history", s.clipboard, s.clipboard + " items",
                [{ label: "Clear", confirm: true, run: () => root.cleanMine("clipboard") }])
        rows.push({ group: "Folders", kind: "buttons", id: "dl", title: "Downloads", glyph: Theme.icons.open, detail: bytes(s.downloads),
            buttons: () => [{ label: "Open", run: () => { Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/Downloads"]); root.close() } }] })
        rows.push({ group: "Folders", kind: "info", title: "App caches", glyph: Theme.icons.open, detail: "~/.cache: apps make these again; clear one by hand if it's big",
            value: () => root.bytes(s.cache) })
        rows.push({ group: "Folders", kind: "buttons", id: "measure", title: root.measuring ? "Measuring…" : "Measure again", glyph: Theme.icons.search, dim: true,
            buttons: () => [{ label: "Measure", run: () => root.loadStorage() }] })
        return rows
    }

    // ---- Keyboard & Touchpad: Config (system.json), written for Hyprland by scripts/input ----
    readonly property var keyboardLayouts: [["us", "English (US)"], ["gb", "English (UK)"], ["de", "German"], ["fr", "French"], ["es", "Spanish"], ["it", "Italian"], ["pt", "Portuguese"], ["br", "Portuguese (Brazil)"], ["nl", "Dutch"], ["se", "Swedish"], ["no", "Norwegian"], ["dk", "Danish"], ["fi", "Finnish"], ["pl", "Polish"], ["cz", "Czech"], ["tr", "Turkish"], ["ru", "Russian"], ["ua", "Ukrainian"], ["gr", "Greek"], ["ara", "Arabic"], ["il", "Hebrew"], ["in", "Hindi"], ["jp", "Japanese"], ["kr", "Korean"], ["cn", "Chinese"]]
    readonly property bool hasTrackpoint: true          // this ThinkPad; scripts/input checks before using it
    readonly property var inputRows: {
        const ms = v => ({ value: v, label: v + " ms" })
        const lays = keyboardLayouts.map(([value, label]) => ({ value, label }))
        // A speed from -1 to 1, as a slider's 0 to 1
        const speed = key => ({ kind: "slider", get: () => (Config[key] + 1) / 2, set: v => Config.set(key, Math.round((v * 2 - 1) * 20) / 20) })
        const rows = [
            { group: "Keyboard", key: "kbLayout", title: "Layout", cycle: true, options: lays },
            { group: "Keyboard", key: "kbLayout2", title: "Second layout", detail: Config.kbLayout2 ? "Switch with the keys below" : "One to switch to, for typing in another language",
              cycle: true, options: [{ value: "", label: "None" }].concat(lays.filter(l => l.value !== Config.kbLayout)) },
        ]
        if (Config.kbLayout2)
            rows.push({ group: "Keyboard", key: "kbSwitch", title: "Switch layouts with", options: [
                { value: "grp:alt_shift_toggle", label: "Alt+Shift" }, { value: "grp:win_space_toggle", label: "Super+Space" },
                { value: "grp:ctrl_shift_toggle", label: "Ctrl+Shift" }, { value: "grp:caps_toggle", label: "Caps Lock" }] })
        rows.push(
            { group: "Keyboard", key: "kbCaps", title: "Caps Lock", options: [
                { value: "", label: "Caps Lock" }, { value: "caps:escape", label: "Escape" }, { value: "ctrl:nocaps", label: "Ctrl" }] },
            { group: "Keyboard", key: "repeatDelay", title: "Repeat after", options: [200, 300, 450, 600].map(ms) },
            { group: "Keyboard", key: "repeatRate", title: "Repeat speed", options: [[20, "Slow"], [25, "Normal"], [35, "Fast"], [50, "Fastest"]].map(([value, label]) => ({ value, label })) },
            { group: "Keyboard", kind: "entry", id: "try", title: "Try it", detail: "Hold a key down here", submit: t => {}, cancel: () => {}, noFocus: true },
            { group: "Touchpad", key: "tapToClick", title: "Tap to click" },
            { group: "Touchpad", key: "naturalScroll", title: "Natural scrolling" },
            { group: "Touchpad", key: "typingDisablesTouchpad", title: "Ignore it while typing" },
            { group: "Touchpad", key: "tapAndDrag", title: "Tap and drag" },
            { group: "Touchpad", key: "clickFingers", title: "Right click", options: [{ value: false, label: "Bottom-right corner" }, { value: true, label: "Two fingers" }] },
            { group: "Touchpad", key: "touchpadScroll", title: "Scroll speed", options: [[0.5, "Slow"], [0.75, "Calm"], [1, "Normal"], [1.5, "Fast"]].map(([value, label]) => ({ value, label })) },
            Object.assign(speed("pointerSpeed"), { group: "Pointer", title: "Pointer speed", detail: "The touchpad and any mouse" }),
            { group: "Pointer", key: "pointerAccel", title: "Acceleration", detail: "Faster moves go further. Off: the same distance at any speed" },
        )
        if (hasTrackpoint) rows.push(Object.assign(speed("trackpointSpeed"), { group: "Pointer", title: "TrackPoint speed" }))
        rows.push({ group: "Pointer", kind: "buttons", id: "input-reset", title: "Back to the defaults", dim: true,
            buttons: () => [{ label: "Reset", confirm: true, run: () => root.resetInput() }] })
        return rows
    }
    function resetInput() {
        const d = { kbLayout: "us", kbLayout2: "", kbSwitch: "grp:alt_shift_toggle", kbCaps: "", repeatDelay: 600, repeatRate: 25,
                    tapToClick: true, naturalScroll: false, typingDisablesTouchpad: true, tapAndDrag: true, clickFingers: false,
                    touchpadScroll: 1, pointerSpeed: 0, pointerAccel: true, trackpointSpeed: 0 }
        for (const k in d) Config.set(k, d[k])
    }

    // ---- Languages: coding languages and toolchains, their versions (scripts/langs) ----
    property var langs: []
    Process {
        id: langList
        running: true                   // once at the start too, so search finds them
        command: [Quickshell.shellDir + "/scripts/langs"]
        stdout: StdioCollector { onStreamFinished: { try { root.langs = JSON.parse(text) } catch (e) {} } }
    }
    readonly property var langGlyphs: ({ python: "langPython", node: "langNode", typescript: "langTs", deno: "langTs", bun: "langNode",
        go: "langGo", rust: "langRust", c: "langC", clang: "langCpp", java: "langJava", kotlin: "langKotlin", lua: "langLua",
        luajit: "langLua", ruby: "langRuby", php: "langPhp", haskell: "langHaskell", dotnet: "langCsharp", r: "langR", bash: "langBash",
        git: "git", gh: "github", love: "heart", make: "hammer", cmake: "hammer", docker: "docker",
        claude: "sparkle", ollama: "robot", codex: "robot", gemini: "sparkle", aider: "robot", opencode: "robot", crush: "robot", llm: "robot", goose: "robot" })
    readonly property var langsRows: {
        const glyph = l => Theme.icons[langGlyphs[l.id]] ?? Theme.icons.code
        const groups = { lang: "Languages", tool: "Tools", ai: "AI" }
        const rows = []
        for (const kind of ["lang", "tool", "ai"])
            langs.filter(l => l.installed && (l.kind ?? "lang") === kind).forEach(l => rows.push({ group: groups[kind], kind: "info", title: l.name,
                glyph: glyph(l), detail: [l.manager, l.path].filter(x => x).join("  ·  "), value: () => l.version }))
        if (!langs.length) rows.push({ group: "Languages", kind: "info", title: "Looking…", value: () => "" })
        return rows
    }

    // ---- rows pages (Island, Display & Power, Sound, Apps, Languages): which row is picked, and the keys ----
    property int islandIndex: 0
    property int powerIndex: 0
    property int soundIndex: 0
    property int appsIndex: 0
    property int langsIndex: 0
    property int networkIndex: 0
    property int datetimeIndex: 0
    onDatetimeIndexChanged: { rowButton = 0; armed = "" }
    property int storageIndex: 0
    property int inputIndex: 0
    onInputIndexChanged: { rowButton = 0; armed = "" }
    onStorageIndexChanged: { rowButton = 0; armed = "" }
    property bool typing: false             // in a row's text field (a Wi-Fi password)
    onNetworkIndexChanged: { rowButton = 0; armed = "" }
    onNetworkRowsChanged: if (networkIndex >= networkRows.length) networkIndex = Math.max(0, networkRows.length - 1)
    onLangsIndexChanged: { rowButton = 0; armed = "" }
    onSoundRowsChanged: if (soundIndex >= soundRows.length) soundIndex = Math.max(0, soundRows.length - 1)
    function rowsPage(id) { return ["island", "power", "network", "sound", "input", "datetime", "storage", "apps", "langs"].includes(id) }
    function rowsOf(id) {
        return id === "island" ? islandRows : id === "power" ? powerRows : id === "network" ? networkRows : id === "sound" ? soundRows
             : id === "apps" ? appsRows : id === "langs" ? langsRows : id === "datetime" ? datetimeRows : id === "storage" ? storageRows : id === "input" ? inputRows : []
    }
    function rowIndex(id) {
        return id === "island" ? islandIndex : id === "power" ? powerIndex : id === "network" ? networkIndex : id === "sound" ? soundIndex
             : id === "apps" ? appsIndex : id === "langs" ? langsIndex : id === "datetime" ? datetimeIndex : id === "storage" ? storageIndex : id === "input" ? inputIndex : 0
    }
    function setRowIndex(id, i) {
        if (id === "island") islandIndex = i; else if (id === "power") powerIndex = i
        else if (id === "sound") soundIndex = i; else if (id === "apps") appsIndex = i; else if (id === "langs") langsIndex = i; else if (id === "network") networkIndex = i
        else if (id === "datetime") datetimeIndex = i; else if (id === "storage") storageIndex = i; else if (id === "input") inputIndex = i
    }
    function rowGet(row) { return row.get ? row.get() : Config[row.key] }
    function rowSet(row, v) { if (row.disabled) return; if (row.set) row.set(v); else Config.set(row.key, v) }
    // A switch flips; a choice steps by d (wrapping when Enter steps past the end); a slider moves 5%
    function stepRow(row, d, wrap) {
        if (!row || row.disabled || row.kind === "info") return
        if (row.kind === "buttons") { pressButton(row, rowButton); return }
        if (row.kind === "entry" || row.kind === "picker") { typing = true; return }
        if (row.kind === "pick") { rowSet(row, true); return }
        if (row.kind === "slider") { rowSet(row, Math.max(0, Math.min(1, rowGet(row) + d * 0.05))); return }
        if (!row.options) { rowSet(row, !rowGet(row)); return }
        const i = row.options.findIndex(o => o.value === rowGet(row))
        let n = i + d
        if (d > 0 && n >= row.options.length) n = wrap === false ? row.options.length - 1 : 0
        if (n < 0) n = 0
        rowSet(row, row.options[n].value)
    }
    function moveRows(id, dx, dy) {
        const rows = rowsOf(id), at = rowIndex(id), row = rows[at]
        if (dy) {
            const to = Math.max(0, Math.min(rows.length - 1, at + dy))
            if (to === at) pageEdge(dy); else setRowIndex(id, to)
            return
        }
        if (row?.kind === "buttons") {
            armed = ""
            const n = row.buttons().length
            if (dx < 0 && rowButton <= 0) inList = true
            else rowButton = Math.max(0, Math.min(n - 1, rowButton + dx))
            return
        }
        // h: the page list, unless there's further left to go (a choice's option, a slider above 0)
        const leftmost = !row || row.disabled || row.kind === "info" ? true
            : row.kind === "slider" ? rowGet(row) <= 0.011
            : row.options ? row.options.findIndex(o => o.value === rowGet(row)) <= 0 : true
        if (dx < 0 && leftmost) inList = true
        else if (row && (row.options || row.kind === "slider")) stepRow(row, dx, false)
    }

    // ---- About: the shell's version, and this computer (fastfetch's JSON) ----
    property string shellVersion: ""      // "f4b5190 · 6 Dec 2026"
    property string quickshellVersion: ""
    property var computer: []             // [{ label, value }]
    property var software: []
    property var times: []
    Process {
        id: aboutInfo
        command: ["fastfetch", "--format", "json", "-s",
                  "os:host:kernel:uptime:packages:cpu:gpu:memory:disk:display:wm"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d = []
                try { d = JSON.parse(text) } catch (e) { return }
                const by = {}
                for (const m of d) if (m.result) by[m.type] = m.result
                root.computer = root.computerRows(by)
                root.lastFetch = by
                root.software = root.softwareRows(by)
                root.times = root.timeRows(by)
            }
        }
        onRunningChanged: if (running) { shellRev.running = true; qsVersion.running = true; dmInfo.running = true; installedInfo.running = true }
    }
    Process {
        id: shellRev
        command: ["git", "-C", Quickshell.shellDir, "log", "-1", "--format=%h %cs"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [hash, date] = text.trim().split(" ")
                root.shellVersion = hash ? hash + " · " + new Date(date + "T12:00").toLocaleDateString(Qt.locale(), "d MMM yyyy") : ""
            }
        }
    }
    Process {
        id: qsVersion
        command: ["qs", "--version"]
        stdout: StdioCollector {
            onStreamFinished: { const m = /Quickshell\s+(\S+)/.exec(text); root.quickshellVersion = m ? m[1] : "" }
        }
    }
    // The display manager: the service systemd starts as display-manager (none: you log in at the
    // console). greetd names its greeter in its config
    property string displayManager: ""
    Process {
        id: dmInfo
        command: ["sh", "-c", "dm=$(readlink /etc/systemd/system/display-manager.service 2>/dev/null); dm=${dm##*/}; echo \"${dm%.service}\"; "
                  + "[ \"${dm%.service}\" = greetd ] && grep -oE '(tuigreet|regreet|gtkgreet|nwg-hello|qtgreet|wlgreet)' /etc/greetd/config.toml 2>/dev/null | head -n1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [dm, greeter] = text.trim().split("\n")
                const names = { sddm: "SDDM", gdm: "GDM", lightdm: "LightDM", ly: "Ly", greetd: "greetd", lxdm: "LXDM",
                                emptty: "emptty", xdm: "XDM", "plasmalogin": "Plasma Login" }
                root.displayManager = dm ? (names[dm] ?? dm) + (greeter ? " · " + greeter : "") : "None · console login"
                if (root.software.length) root.software = root.softwareRows(root.lastFetch)
            }
        }
    }
    property var lastFetch: ({})
    // When this system was installed: the root drive's birth, or else pacman's first log line
    property real installedAt: 0
    Process {
        id: installedInfo
        command: ["sh", "-c", "t=$(stat -c %W / 2>/dev/null); [ \"${t:-0}\" -gt 0 ] && echo \"$t\" || "
                  + "date -d \"$(head -n1 /var/log/pacman.log | cut -d'[' -f2 | cut -d']' -f1)\" +%s 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.installedAt = (parseInt(text) || 0) * 1000
                root.times = root.timeRows(root.lastFetch)
            }
        }
    }
    // "1 year, 2 months", "3 months, 5 days", "12 days"
    function age(from) {
        const a = new Date(from), b = new Date()
        let months = (b.getFullYear() - a.getFullYear()) * 12 + b.getMonth() - a.getMonth()
        if (b.getDate() < a.getDate()) months--
        const anchor = new Date(a); anchor.setMonth(a.getMonth() + months)
        const days = Math.floor((b - anchor) / 86400000)
        const y = Math.floor(months / 12), m = months % 12
        const part = (n, w) => n + " " + w + (n === 1 ? "" : "s")
        const bits = y ? [part(y, "year")].concat(m ? [part(m, "month")] : [])
                   : m ? [part(m, "month")].concat(days ? [part(days, "day")] : []) : [part(days, "day")]
        return bits.join(", ")
    }
    function gb(bytes) { return (bytes / 1073741824).toFixed(bytes < 10737418240 ? 1 : 0) + " GB" }
    function computerRows(by) {
        const rows = []
        const add = (label, value) => { if (value) rows.push({ label, value }) }
        const h = by.Host
        add("Device", h && (h.family || h.name))
        const c = by.CPU
        if (c) add("Processor", c.cpu.replace(/\((R|TM)\)/g, "").replace(/\s+/g, " ").trim()
                   + (c.cores?.logical ? " · " + c.cores.logical + " threads" : ""))
        const g = Array.isArray(by.GPU) ? by.GPU : []
        add("Graphics", g.map(x => [x.vendor, x.name].filter(v => v).join(" ")).join(", "))
        const m = by.Memory
        if (m) add("Memory", gb(m.total) + " · " + gb(m.used) + " in use")
        const root_ = (by.Disk || []).find(x => x.mountpoint === "/")
        if (root_) add("Storage", gb(root_.bytes.total) + " · " + gb(root_.bytes.free) + " free")
        const ds = Array.isArray(by.Display) ? by.Display : []
        add("Display", ds.map(x => {
            const o = x.output || {}
            const scale = x.scaled && x.scaled.width ? Math.round(o.width / x.scaled.width * 100) / 100 : 1
            return o.width + "×" + o.height + " · " + Math.round(o.refreshRate) + " Hz" + (scale !== 1 ? " · " + scale + "×" : "")
        }).join(", "))
        return rows
    }
    // Time: since you last started up, and since the system was installed
    function timeRows(by) {
        const rows = []
        const add = (label, value) => { if (value) rows.push({ label, value }) }
        if (by.Uptime) {
            const mins = Math.floor(by.Uptime.uptime / 60000)
            const d = Math.floor(mins / 1440), hh = Math.floor(mins % 1440 / 60), mm = mins % 60
            add("Uptime", (d ? d + " d " : "") + (d || hh ? hh + " h " : "") + mm + " min")
        }
        if (installedAt > 0) add("System age", age(installedAt) + " · since " + new Date(installedAt).toLocaleDateString(Qt.locale(), "d MMM yyyy"))
        return rows
    }
    function softwareRows(by) {
        const rows = []
        const add = (label, value) => { if (value) rows.push({ label, value }) }
        add("System", by.OS && (by.OS.prettyName || by.OS.name))
        add("Kernel", by.Kernel && by.Kernel.release)
        add("Compositor", by.WM && [by.WM.prettyName, by.WM.version].filter(v => v).join(" "))
        // Wayland or X11: what the session says (XDG_SESSION_TYPE), else whether WAYLAND_DISPLAY is set
        const session = Quickshell.env("XDG_SESSION_TYPE") || (Quickshell.env("WAYLAND_DISPLAY") ? "wayland" : Quickshell.env("DISPLAY") ? "x11" : "")
        add("Session", session === "wayland" ? "Wayland" : session === "x11" ? "X11" : session)
        add("Display manager", displayManager)
        add("Packages", by.Packages && by.Packages.all ? String(by.Packages.all) : "")
        return rows
    }

    // ---- Settings as an app: in the launcher's app grid, and any other launcher ----
    // Written at each start, so it always points at where the shell is (it opens Settings through
    // IPC; the launcher's search finds it by these keywords too: "wallpaper", "battery", …).
    readonly property string desktopEntry: [
        "[Desktop Entry]",
        "Type=Application",
        "Name=Settings",
        "GenericName=System Settings",
        "Comment=Profile, theme, wallpaper, Wi-Fi, sound, display and more",
        `Exec=qs ipc -p ${Quickshell.shellDir} call settings open`,
        "Icon=preferences-system",
        "Terminal=false",
        "Categories=Settings;",
        "Keywords=preferences;control;keyboard;touchpad;trackpad;mouse;layout;storage;disk;clean;date;time zone;languages;programming;coding;apps;default apps;uninstall;volume;display;power;brightness;scale;battery;sleep;lock;night light;island;popups;notifications;hot corner;shortcuts;keybindings;keys;profile;avatar;picture;name;account;about;system;info;version;appearance;theme;colours;colors;accent;wallpaper;background;cursor;pointer;wifi;bluetooth;sound;",
        "StartupNotify=false",
        ""
    ].join("\n")
    Process {
        running: true
        command: ["sh", "-c", 'f="$HOME/.local/share/applications/islet-settings.desktop"; ' +
                  '[ "$(cat "$f" 2>/dev/null)" = "$1" ] || { mkdir -p "${f%/*}" && printf "%s\n" "$1" > "$f"; }',
                  "sh", root.desktopEntry.replace(/\n$/, "")]
    }

    IpcHandler {
        target: "settings"
        function toggle(): void { root.toggle() }
        // Open (never closes it): what the Settings app in the launcher runs
        function open(): void { root.show() }
        // Open on the About page
        function about(): void { root.show(); root.goTo("about") }
        function shortcuts(): void { root.show(); root.goTo("shortcuts") }
        // Any page by its id: profile, appearance, island, shortcuts, about
        function page(id: string): void { root.show(); root.goTo(id) }
        function profile(): void { root.show(); root.page = 0 }
        // fastfetch's logo from a file (a picture or text), as dropping it on the preview does
        function logoFile(path: string): void { root.useLogoFile(path) }
        // Switch theme from a script: qs ipc -p … call settings setTheme rose
        function setTheme(id: string): void { root.refresh(); root.applyTheme(id) }
        // Code colours from a script: qs ipc -p … call settings setCode tokyo-night
        function setCode(id: string): void { root.refresh(); root.applyCode(id) }
        // Drive it as the keys do (scripts, testing): h, j, k, l, enter, c (the wallpaper folder)
        function key(name: string): void {
            if (root.cropping) {
                const c = ({ h: () => root.cropMove(-1, 0), l: () => root.cropMove(1, 0), k: () => root.cropMove(0, -1), j: () => root.cropMove(0, 1),
                             "+": () => root.cropZoom(0.9), "-": () => root.cropZoom(1 / 0.9), enter: () => root.cropUse(), esc: () => root.cropClose() })[name]
                if (c) c()
                return
            }
            const d = ({ h: [-1, 0], j: [0, 1], k: [0, -1], l: [1, 0] })[name]
            if (d) root.move(d[0], d[1])
            else if (name === "enter") root.activate()
            else if (name === "c" && root.section === 3) root.chooseWallpaperDir()
        }
        // Where the keyboard is on the Appearance page, for scripts and testing
        function where(): string { return JSON.stringify({ section: root.section, theme: root.themeIndex, code: root.codeIndex, wallpaper: root.wallIndex, wallpapers: root.wallpapers.length, folder: root.wallpaperDir, cropping: root.cropping, crop: [root.cropX, root.cropY, root.cropSize].map(v => +v.toFixed(3)), avatar: root.avatarSource }) }
    }
}

pragma Singleton
import Quickshell

// Which app a window belongs to: its desktop entry's name and icon, from its class. The shell's
// own Settings window has Quickshell's class (org.quickshell), which would show Quickshell's logo
// and name, so it gets its own. Used by the launcher's window list and the island.
Singleton {
    function find(cls, title) {
        if (cls === "org.quickshell" && title === "Settings") return { name: "Settings", icon: "preferences-system" }
        const e = cls ? DesktopEntries.heuristicLookup(cls) : null
        return { name: e?.name ?? "", icon: e?.icon ?? "" }
    }
}

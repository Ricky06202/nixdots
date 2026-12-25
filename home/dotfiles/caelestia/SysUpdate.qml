pragma Singleton

// Estado del update del sistema, compartido entre el ícono de la barra
// (UpdateButton.qml) y su popout (UpdatePopout.qml).
//
// El trabajo lo hace ~/.local/bin/sys-update (home/dotfiles/hypr/sys-update.sh)
// dentro de sys-update.service (systemd --user; también lo dispara un timer al
// iniciar sesión): si el shell se reinicia en pleno rebuild, el update sigue y
// aquí se relee el estado de disco. `changes` = novedades del último update OK.
// Lo instala el postInstall del shell (flake.nix) en services/.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/.cache/sys-update"

    property string status: "idle" // idle | running | ok | error | cancelled
    property real since: 0 // epoch (s) del último cambio de estado
    property int code: 0
    property string log: ""
    property var changes: [] // ["firefox: 140.0 → 141.0", ...]
    property real lastOk: 0 // epoch (s) del último update que salió bien
    property real now: Date.now() / 1000

    readonly property bool running: status === "running"

    function start(): void {
        if (running || launcher.running)
            return;
        status = "running";
        since = Date.now() / 1000;
        log = "";
        launcher.running = true;
    }

    // El trap de sys-update mata el rebuild (root) y escribe "cancelled".
    function stop(): void {
        if (!running || stopper.running)
            return;
        stopper.running = true;
    }

    function parseState(raw: string): void {
        const p = raw.trim().split(/\s+/);
        if (!p[0])
            return;
        status = p[0];
        since = Number(p[1]) || 0;
        code = Number(p[2]) || 0;
    }

    function parseLog(raw: string): void {
        log = raw.replace(/\x1b\[[0-9;]*[A-Za-z]/g, "").split(/\r?\n|\r/).filter(l => l.trim() !== "").slice(-14).map(l => l.length > 64 ? l.slice(0, 63) + "…" : l).join("\n");
    }

    Process {
        id: launcher

        // Misma unidad que usa el timer de arranque: si ya está corriendo,
        // start no lanza otra.
        command: ["systemctl", "--user", "start", "--no-block", "sys-update.service"]
        onExited: code => {
            if (code !== 0)
                stateFile.reload();
        }
    }

    Process {
        id: stopper

        command: ["systemctl", "--user", "stop", "--no-block", "sys-update.service"]
        onExited: stateFile.reload()
    }

    FileView {
        id: stateFile

        path: root.dir + "/state"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.parseState(text())
    }

    FileView {
        id: logFile

        path: root.dir + "/log"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.parseLog(text())
    }

    FileView {
        id: changesFile

        path: root.dir + "/changes"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const l = text().split("\n").filter(x => x.trim() !== "");
            root.lastOk = l[0]?.startsWith("@") ? Number(l[0].slice(1)) : 0;
            root.changes = l.filter(x => !x.startsWith("@"));
        }
    }

    // Respaldo del watcher (archivo recién creado, etc.) y reloj del popout.
    Timer {
        interval: 1500
        running: root.running
        repeat: true
        onTriggered: {
            stateFile.reload();
            logFile.reload();
            changesFile.reload();
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = Date.now() / 1000
    }
}

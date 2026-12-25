// Popout del botón de actualizar (UpdateButton.qml): estado, cuándo fue el
// último update que salió bien, qué paquetes cambiaron y, mientras corre o si
// falló, las últimas líneas del log de ~/.local/bin/sys-update. Registrado en
// modules/bar/popouts/Content.qml como Popout "update" por el postInstall
// del shell (flake.nix).
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

ColumnLayout {
    id: root

    readonly property int maxChanges: 12
    readonly property bool showLog: SysUpdate.log !== "" && (SysUpdate.running || SysUpdate.status === "error")

    function fmt(s: real): string {
        s = Math.max(0, Math.floor(s));
        const m = Math.floor(s / 60);
        return m > 0 ? `${m} min ${s % 60} s` : `${s} s`;
    }

    function ago(s: real): string {
        s = Math.max(0, Math.floor(s));
        if (s < 60)
            return "hace un momento";
        if (s < 3600)
            return `hace ${Math.floor(s / 60)} min`;
        if (s < 86400)
            return `hace ${Math.floor(s / 3600)} h`;
        return `hace ${Math.floor(s / 86400)} d`;
    }

    function when(epoch: real): string {
        return new Date(epoch * 1000).toLocaleString(Qt.locale(), "ddd d MMM, HH:mm");
    }

    readonly property string title: {
        switch (SysUpdate.status) {
        case "running":
            return `Actualizando… ${fmt(SysUpdate.now - SysUpdate.since)}`;
        case "ok":
            return "Sistema al día";
        case "error":
            return `Falló (código ${SysUpdate.code}) ${ago(SysUpdate.now - SysUpdate.since)}`;
        case "cancelled":
            return `Cancelado ${ago(SysUpdate.now - SysUpdate.since)}`;
        default:
            return "Sin actualizaciones registradas";
        }
    }

    spacing: Tokens.spacing.small

    StyledText {
        text: root.title
        font: Tokens.font.title.small
        color: SysUpdate.status === "error" ? Colours.palette.m3error : Colours.palette.m3onSurface
    }

    StyledText {
        visible: SysUpdate.lastOk > 0
        text: `Última actualización: ${root.when(SysUpdate.lastOk)} (${root.ago(SysUpdate.now - SysUpdate.lastOk)})`
        color: Colours.palette.m3onSurfaceVariant
    }

    // Log en vivo (corriendo) o del fallo.
    StyledText {
        visible: root.showLog
        Layout.topMargin: Tokens.spacing.small
        Layout.preferredWidth: 440
        Layout.maximumWidth: 440
        text: SysUpdate.log
        font: Tokens.font.mono.small
        color: Colours.palette.m3onSurfaceVariant
        clip: true
    }

    // Novedades del último update OK.
    StyledText {
        visible: !root.showLog && SysUpdate.lastOk > 0
        Layout.topMargin: Tokens.spacing.small
        text: SysUpdate.changes.length > 0 ? `Novedades · ${SysUpdate.changes.length} paquetes` : "No hubo cambios de versión"
        font: Tokens.font.label.medium
    }

    StyledText {
        visible: !root.showLog && SysUpdate.changes.length > 0
        Layout.preferredWidth: 440
        Layout.maximumWidth: 440
        text: SysUpdate.changes.slice(0, root.maxChanges).map(l => l.length > 60 ? l.slice(0, 59) + "…" : l).join("\n") + (SysUpdate.changes.length > root.maxChanges ? `\n… y ${SysUpdate.changes.length - root.maxChanges} más` : "")
        font: Tokens.font.mono.small
        color: Colours.palette.m3onSurfaceVariant
        clip: true
    }

    StyledText {
        Layout.topMargin: Tokens.spacing.small
        text: SysUpdate.running ? "Sigue en segundo plano aunque cierres esto" : "Se actualiza solo al prender la PC · clic para actualizar ya"
        font: Tokens.font.label.small
        color: Colours.palette.m3onSurfaceVariant
        opacity: 0.8
    }
}

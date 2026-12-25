// Botón "Actualizar sistema" para la zona de estado de la barra de Caelestia.
//
// Clic: corre ~/.local/bin/sys-update (flake update + ChatGPT + nixos-rebuild).
// Clic mientras gira: lo cancela (salvo si ya está aplicando el switch).
// Pasar el mouse: abre el popout "update" (UpdatePopout.qml) con el log en vivo.
//   - atenuado        -> sin actualizar recientemente
//   - girando         -> actualizando
//   - check (1 h)     -> terminó bien
//   - error en rojo   -> falló (queda así hasta el próximo intento)
//
// Lo instala el postInstall del shell (flake.nix) como elemento "update" de
// StatusIcons.qml; el estado vive en el singleton SysUpdate (qs.services).
import QtQuick
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    required property color colour

    readonly property bool recentOk: SysUpdate.status === "ok" && SysUpdate.now - SysUpdate.since < 3600
    readonly property bool failed: SysUpdate.status === "error"

    implicitWidth: icon.implicitWidth
    implicitHeight: icon.implicitHeight

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: SysUpdate.running ? SysUpdate.stop() : SysUpdate.start()
    }

    MaterialIcon {
        id: icon

        anchors.centerIn: parent

        text: SysUpdate.running ? "sync" : root.failed ? "error" : root.recentOk ? "check_circle" : "system_update_alt"
        color: root.failed ? Colours.palette.m3error : root.colour
        fontStyle: Tokens.font.icon.medium
        fill: SysUpdate.running || root.failed || root.recentOk ? 1 : 0
        opacity: SysUpdate.running || root.failed || root.recentOk ? 1 : 0.55

        RotationAnimation on rotation {
            running: SysUpdate.running
            from: 360
            to: 0
            duration: 1400
            loops: Animation.Infinite
            onRunningChanged: if (!running)
                icon.rotation = 0
        }
    }
}

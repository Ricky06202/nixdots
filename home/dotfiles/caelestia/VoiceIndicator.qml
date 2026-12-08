// Indicador de dictado (voxtype) para la zona de estado de la barra de Caelestia.
//
// Sigue `voxtype status --follow --format json` (una línea JSON por cambio):
//   - micrófono atenuado   -> listo (idle)
//   - micrófono rojo latiendo -> grabando (SUPER+D otra vez para transcribir)
//   - ícono girando        -> transcribiendo (whisper pensando)
//   - micrófono tachado    -> daemon voxtype caído
// Clic: `voxtype record toggle`, igual que SUPER+D.
//
// Lo instala el postInstall del shell (flake.nix) como elemento "voice" de
// StatusIcons.qml.
import QtQuick
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    required property color colour

    // idle | recording | transcribing | stopped
    property string state: "stopped"

    readonly property bool recording: state === "recording"
    readonly property bool transcribing: state === "transcribing"

    implicitWidth: icon.implicitWidth
    implicitHeight: icon.implicitHeight

    Process {
        id: follow

        running: true
        command: ["voxtype", "status", "--follow", "--format", "json"]
        stdout: SplitParser {
            onRead: data => {
                try {
                    root.state = JSON.parse(data).class || "idle";
                } catch (e) {}
            }
        }
        onExited: {
            root.state = "stopped";
            retry.start();
        }
    }

    // Si voxtype no está corriendo (o se reinicia), reintenta seguirlo.
    Timer {
        id: retry

        interval: 5000
        onTriggered: follow.running = true
    }

    Process {
        id: toggle

        command: ["voxtype", "record", "toggle"]
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (!toggle.running)
            toggle.running = true
    }

    MaterialIcon {
        id: icon

        anchors.centerIn: parent

        text: root.transcribing ? "progress_activity" : root.state === "stopped" ? "mic_off" : "mic"
        color: root.recording ? Colours.palette.m3error : root.colour
        fontStyle: Tokens.font.icon.medium
        fill: root.recording || root.transcribing ? 1 : 0
        opacity: root.recording || root.transcribing ? 1 : 0.55

        RotationAnimation on rotation {
            running: root.transcribing
            from: 0
            to: 360
            duration: 1000
            loops: Animation.Infinite
            onRunningChanged: if (!running)
                icon.rotation = 0
        }

        SequentialAnimation on scale {
            running: root.recording
            loops: Animation.Infinite
            NumberAnimation { to: 1.25; duration: 500; easing.type: Easing.InOutQuad }
            NumberAnimation { to: 1.0; duration: 500; easing.type: Easing.InOutQuad }
            onRunningChanged: if (!running)
                icon.scale = 1
        }
    }
}

// Popout del botón "IA local" (AiToggle.qml): estado del modelo y uso de la
// GPU (VRAM usada/total/libre, carga y temperatura). Registrado en
// modules/bar/popouts/Content.qml como Popout "ai" por el postInstall del
// shell (flake.nix).
//
// Lee sysfs de amdgpu (mem_info_vram_*, gpu_busy_percent, hwmon temp1) cada
// 2 s, solo mientras el popout está abierto (el Loader lo destruye al cerrar).
// En GPUs sin esos archivos (NVIDIA del laptop) muestra solo el estado.
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.services

ColumnLayout {
    id: root

    property bool aiOn: false
    property bool hasGpu: false
    property real total: 0
    property real used: 0
    property int busy: 0
    property real temp: 0

    readonly property real free: Math.max(0, total - used)

    function gb(b: real): string {
        return (b / 1073741824).toFixed(1);
    }

    spacing: Tokens.spacing.small

    Process {
        id: probe

        command: ["sh", "-c", "systemctl --user is-active llama-chat; for d in /sys/class/drm/card*/device; do [ -r \"$d/mem_info_vram_total\" ] || continue; cat \"$d/mem_info_vram_total\" \"$d/mem_info_vram_used\" \"$d/gpu_busy_percent\"; cat \"$d\"/hwmon/hwmon*/temp1_input 2>/dev/null | head -n1; break; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n");
                root.aiOn = l[0] === "active";
                root.hasGpu = l.length >= 4;
                if (root.hasGpu) {
                    root.total = Number(l[1]) || 0;
                    root.used = Number(l[2]) || 0;
                    root.busy = Number(l[3]) || 0;
                    root.temp = (Number(l[4]) || 0) / 1000;
                }
            }
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!probe.running)
            probe.running = true
    }

    StyledText {
        text: root.aiOn ? "IA local encendida" : "IA local apagada"
        font: Tokens.font.title.small
        color: root.aiOn ? Colours.palette.m3primary : Colours.palette.m3onSurface
    }

    StyledText {
        text: root.aiOn ? "Qwen 2B en la GPU · opencode, nini y el celular listos" : "GPU libre para juegos y streaming"
        color: Colours.palette.m3onSurfaceVariant
    }

    ColumnLayout {
        visible: root.hasGpu
        Layout.topMargin: Tokens.spacing.small
        spacing: Tokens.spacing.extraSmall

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                text: "VRAM"
                font: Tokens.font.label.medium
            }

            Item {
                Layout.fillWidth: true
            }

            StyledText {
                text: `${root.gb(root.used)} / ${root.gb(root.total)} GB`
                font: Tokens.font.label.medium
            }
        }

        StyledRect {
            Layout.preferredWidth: 280
            implicitHeight: 8
            radius: Tokens.rounding.full
            color: Colours.palette.m3secondaryContainer

            StyledRect {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * (root.total > 0 ? Math.min(1, root.used / root.total) : 0)
                radius: Tokens.rounding.full
                color: root.used / Math.max(1, root.total) > 0.9 ? Colours.palette.m3error : Colours.palette.m3primary

                Behavior on width {
                    Anim {}
                }
            }
        }

        StyledText {
            text: `${root.gb(root.free)} GB libres`
            color: Colours.palette.m3onSurfaceVariant
        }

        StyledText {
            Layout.topMargin: Tokens.spacing.small
            text: `GPU ${root.busy}%` + (root.temp > 0 ? ` · ${Math.round(root.temp)} °C` : "")
            color: Colours.palette.m3onSurfaceVariant
        }
    }

    StyledText {
        Layout.topMargin: Tokens.spacing.small
        text: root.aiOn ? "Clic en el ícono para apagarla" : "Clic en el ícono para prenderla"
        font: Tokens.font.label.small
        color: Colours.palette.m3onSurfaceVariant
        opacity: 0.8
    }
}

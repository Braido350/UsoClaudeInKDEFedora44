/*
    Uso da Claude: dois anéis no painel, sessão de 5 h à esquerda e semana à direita.
    Mesmo visual dos widgets do Monitor do Sistema (gráfico de pizza).
*/
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.plasmoid
import org.kde.quickcharts as Charts

PlasmoidItem {
    id: root

    // Percentuais de 0 a 100; -1 enquanto nenhum dado chegou.
    property real session: -1
    property real weekly: -1
    property double sessionReset: 0
    property double weeklyReset: 0
    property string error: ""
    property double updatedAt: 0
    property double now: Date.now()

    readonly property string script: decodeURIComponent(Qt.resolvedUrl("../code/usage.py").toString().replace("file://", ""))

    function refresh(force) {
        exec.connectSource("python3 '" + script + "'" + (force ? " --agora" : ""))
    }

    function apply(stdout) {
        now = Date.now()
        let r
        try {
            r = JSON.parse(stdout)
        } catch (e) {
            error = "O script de consulta não respondeu"
            return
        }
        if (r.error) {
            error = r.error // mantém os últimos valores, esmaecidos
            return
        }
        session = r.session.pct ?? 0
        weekly = r.weekly.pct ?? 0
        sessionReset = r.session.reset
        weeklyReset = r.weekly.reset
        error = ""
        updatedAt = now
    }

    function resetText(ms) {
        if (!ms) {
            return ""
        }
        const mins = Math.max(0, Math.round((ms - now) / 60000))
        if (mins < 60) {
            return " · reinicia em " + mins + " min"
        }
        if (mins < 24 * 60) {
            return " · reinicia em " + Math.floor(mins / 60) + " h " + String(mins % 60).padStart(2, "0") + " min"
        }
        return " · reinicia " + new Date(ms).toLocaleString(Qt.locale(), "ddd HH:mm")
    }

    function line(name, pct, reset) {
        return pct < 0 ? name + ": <b>–</b>" : name + ": <b>" + Math.round(pct) + "%</b>" + resetText(reset)
    }

    preferredRepresentation: compactRepresentation
    toolTipMainText: "Uso da Claude"
    toolTipTextFormat: Text.StyledText
    toolTipSubText: {
        const lines = [line("Sessão (5 h)", session, sessionReset), line("Semana", weekly, weeklyReset)]
        if (error) {
            lines.push("<i>" + error + (updatedAt ? " (valores de " + new Date(updatedAt).toLocaleTimeString(Qt.locale(), "HH:mm") + ")" : "") + "</i>")
        }
        lines.push("Clique para atualizar")
        return lines.join("<br>")
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source)
            root.apply(data.stdout)
        }
    }

    Timer {
        interval: 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh(false)
    }

    // O Plasma só cria a representação compacta se também houver uma "full";
    // as duas são os mesmos anéis (a full aparece quando o widget fica na área de trabalho).
    compactRepresentation: rings
    fullRepresentation: rings

    Component {
        id: rings

        MouseArea {
            id: area

            readonly property bool horizontal: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
            readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
            readonly property real gap: Kirigami.Units.smallSpacing
            readonly property real ring: horizontal ? height : vertical ? width : Math.min(height, (width - gap) / 2)

            Layout.minimumWidth: horizontal ? ring * 2 + gap : Kirigami.Units.gridUnit * 2
            Layout.maximumWidth: horizontal ? Layout.minimumWidth : -1
            Layout.minimumHeight: vertical ? ring * 2 + gap : Kirigami.Units.gridUnit
            Layout.maximumHeight: vertical ? Layout.minimumHeight : -1
            Layout.preferredWidth: Kirigami.Units.gridUnit * 8
            Layout.preferredHeight: Kirigami.Units.gridUnit * 4

            onClicked: root.refresh(true)

            Grid {
                anchors.centerIn: parent
                columns: area.vertical ? 1 : 2
                spacing: area.gap

                Ring {
                    width: area.ring
                    height: area.ring
                    percent: root.session
                }
                Ring {
                    width: area.ring
                    height: area.ring
                    percent: root.weekly
                }
            }
        }
    }

    component Ring: Charts.PieChart {
        id: pie

        property real percent: -1
        readonly property bool constrained: width < Kirigami.Units.gridUnit * 2

        opacity: root.error ? 0.5 : 1
        range {
            from: 0
            to: 100
            automatic: false
        }
        valueSources: Charts.SingleValueSource {
            value: Math.max(0, Math.min(100, pie.percent))
        }
        // Terracota da logo da Claude; vermelho quando o limite está quase no fim.
        colorSource: Charts.SingleValueSource {
            value: pie.percent >= 90 ? Kirigami.Theme.negativeTextColor : "#D97757"
        }
        backgroundColor: Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.1)
        thickness: Kirigami.Units.smallSpacing
        fromAngle: -180
        toAngle: 180
        smoothEnds: true

        PlasmaComponents.Label {
            anchors.centerIn: parent
            width: pie.constrained ? pie.width : pie.width - pie.thickness * 2
            height: pie.height
            text: pie.percent < 0 ? "…" : Math.round(pie.percent) + "%"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            fontSizeMode: Text.HorizontalFit
            minimumPointSize: Kirigami.Theme.smallFont.pointSize * 0.8
            maximumLineCount: 1

            // Em anéis pequenos o texto encosta no arco; o brilho mantém a leitura.
            layer.enabled: pie.constrained
            layer.effect: Glow {
                radius: 4
                spread: 0.75
                color: Kirigami.Theme.backgroundColor
            }
        }
    }
}

#!/usr/bin/env bash
# Instala (ou atualiza) o widget "Uso da Claude" no KDE Plasma 6 e o coloca
# em cada painel, logo antes do relógio. Pode rodar de novo para atualizar.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

ID=local.usoclaude
chmod +x package/contents/code/usage.py

if kpackagetool6 -t Plasma/Applet -s "$ID" >/dev/null 2>&1; then
    kpackagetool6 -t Plasma/Applet -u package
    UPDATED=1
else
    kpackagetool6 -t Plasma/Applet -i package
    UPDATED=0
fi

QDBUS=$(command -v qdbus6 || command -v qdbus-qt6 || command -v qdbus)
"$QDBUS" org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
panels().forEach(function (panel) {
    if (panel.widgets('$ID').length) return;
    var clock = panel.widgets('org.kde.plasma.digitalclock')[0];
    if (clock) panel.addWidget('$ID', clock.geometry.x + 1, clock.geometry.y + 1, -1, -1);
    else panel.addWidget('$ID');
});"

if [ "$UPDATED" = 1 ]; then
    echo "Widget atualizado. Para carregar o código novo: systemctl --user restart plasma-plasmashell"
else
    echo "Widget instalado no painel."
fi

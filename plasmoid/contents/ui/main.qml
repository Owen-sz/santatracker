import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.workspace.dbus as DBus
import "land.js" as Land

PlasmoidItem {
    id: root

    property var santa: null
    property bool failed: false
    property bool busy: false
    property int failures: 0
    property real received: 0
    property real nextRequest: 0
    property real wall: Date.now() / 1000

    readonly property real now: santa ? santa.clock.now + (wall - received) * santa.clock.speed : wall
    readonly property bool flying: !!santa && !!santa.positions && now >= santa.start && now < santa.end
    readonly property bool home: !!santa && !!santa.end && now >= santa.end
    readonly property var pos: flying ? positionAt(now) : null
    readonly property var leg: flying ? santa.legs.find(l => l.from <= now && now < l.to) ?? null : null
    readonly property int stopCount: flying ? santa.stops.filter(s => s[2] <= now).length : 0

    readonly property bool inPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
        || Plasmoid.formFactor === PlasmaCore.Types.Vertical

    readonly property string headline: {
        if (!santa) return failed ? i18n("Having trouble finding Santa. Hold on...") : "";
        if (home) return i18n("Santa is at the North Pole. Check back next year!");
        if (flying) return leg && leg.next ? i18n("Headed for %1", leg.next) : i18n("Santa's on his journey");
        return i18n("Santa's getting ready");
    }
    readonly property string subtitle: {
        if (!santa || home) return "";
        if (flying) return leg ? i18n("Last seen: %1", leg.last) : "";
        return i18n("Takes off in %1", longCountdown(santa.start - now));
    }

    Plasmoid.icon: "sh.jaiden.santatracker-symbolic"
    toolTipMainText: headline
    toolTipSubText: subtitle

    function positionAt(t) {
        const p = santa.positions;
        const i = Math.max(0, Math.min(p.length - 1, Math.floor((t - p[0][0]) / 5)));
        const a = p[i], b = p[Math.min(i + 1, p.length - 1)];
        const f = b[0] > a[0] ? Math.max(0, Math.min(1, (t - a[0]) / (b[0] - a[0]))) : 0;
        const lon = Math.abs(b[2] - a[2]) > 180 ? a[2] : a[2] + (b[2] - a[2]) * f;
        const dlon = ((b[2] - a[2] + 540) % 360) - 180;
        return { lat: a[1] + (b[1] - a[1]) * f, lon: lon, kmh: a[3], west: dlon < 0 };
    }
    function countdown(s) {
        s = Math.max(0, Math.floor(s));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }
    function longCountdown(s) {
        const minutes = Math.max(1, Math.ceil(s / 60));
        if (minutes < 60) return i18np("%1 minute", "%1 minutes", minutes);
        if (minutes < 48 * 60) return i18np("%1 hour", "%1 hours", Math.round(minutes / 60));
        return i18np("%1 day", "%1 days", Math.round(minutes / 1440));
    }
    function num(n) {
        return Math.floor(n).toLocaleString(Qt.locale(), "f", 0);
    }

    // this calls the service, i did this because i do not want plasmashell hitting the net

    function request() {
        if (busy) return;
        busy = true;
        const pending = DBus.SessionBus.asyncCall({
            service: "sh.jaiden.SantaTracker",
            path: "/sh/jaiden/SantaTracker",
            iface: "sh.jaiden.SantaTracker",
            member: "GetState",
            arguments: []
        });
        pending.finished.connect(() => {
            const error = pending.isError ? pending.error : null;
            const message = error ? error.message : "";
            const json = error ? "" : String(pending.value);
            pending.destroy();
            if (error) gotError(message);
            else gotState(json);
        });
    }
    function gotState(json) {
        let state;
        try {
            state = JSON.parse(json);
        } catch (e) {
            gotError("bad reply: " + e);
            return;
        }
        received = wall = Date.now() / 1000;
        santa = state;
        failed = busy = false;
        failures = 0;
        nextRequest = received + Math.max(5, (state.expires - state.clock.now) / state.clock.speed + Math.random() * 45 / state.clock.speed);
    }
    function gotError(message) {
        console.warn("santatracker:", message);
        failed = true;
        busy = false;
        failures++;
        nextRequest = Date.now() / 1000 + Math.min(900, 30 * Math.pow(2, failures - 1)) * (1 + Math.random() / 2);
    }

    Timer {
        interval: root.flying ? 1000 : (root.santa && root.santa.start - root.now < 120 && !root.home ? 5000 : 30000)
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.wall = Date.now() / 1000;
            if (root.wall >= root.nextRequest) root.request();
        }
    }

    preferredRepresentation: inPanel ? compactRepresentation : fullRepresentation

    compactRepresentation: MouseArea {
        id: compact
        readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical

        Layout.minimumWidth: vertical ? 0 : row.implicitWidth + Kirigami.Units.smallSpacing * 2
        Layout.preferredWidth: Layout.minimumWidth
        Layout.minimumHeight: vertical ? width : 0
        hoverEnabled: true
        property bool wasExpanded: false
        onPressed: wasExpanded = root.expanded
        onClicked: root.expanded = !wasExpanded

        Accessible.role: Accessible.Button
        Accessible.name: root.headline

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                readonly property real size: Math.max(16, Math.min(compact.vertical ? compact.width : compact.height, Kirigami.Units.gridUnit * 2) * 0.7)
                Layout.preferredWidth: size
                Layout.preferredHeight: size
                source: "sh.jaiden.santatracker-symbolic"
                isMask: true
                color: Kirigami.Theme.textColor
            }
            PlasmaComponents.Label {
                visible: !compact.vertical && text.length > 0
                text: root.leg && root.leg.next ? root.leg.next.split(",")[0] + " " + root.countdown(root.leg.to - root.now) : ""
                textFormat: Text.PlainText
                font.features: { "tnum": 1 }
            }
        }
    }

    fullRepresentation: ColumnLayout {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        Layout.minimumHeight: Kirigami.Units.gridUnit * 14
        Layout.preferredWidth: Kirigami.Units.gridUnit * 28
        Layout.preferredHeight: Kirigami.Units.gridUnit * 20
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                spacing: 0
                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 3
                    text: root.headline
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: root.subtitle
                    textFormat: Text.PlainText
                    opacity: 0.7
                    elide: Text.ElideRight
                }
            }
            Kirigami.Heading {
                visible: root.leg !== null && root.leg.next !== null
                level: 1
                text: root.leg ? root.countdown(root.leg.to - root.now) : ""
                font.features: { "tnum": 1 }
            }
        }

        Item {
            id: map
            Layout.fillWidth: true
            Layout.fillHeight: true

            readonly property real w: Math.min(width, height * 360 / 170)
            readonly property real h: w * 170 / 360
            readonly property real ox: (width - w) / 2
            readonly property real oy: (height - h) / 2
            function px(lon) { return ox + (lon + 180) / 360 * w; }
            function py(lat) { return oy + (90 - Math.max(-78, Math.min(88, lat))) / 170 * h; }

            Rectangle {
                x: map.ox; y: map.oy; width: map.w; height: map.h
                radius: Kirigami.Units.cornerRadius
                color: "#10243f"
            }
            Canvas {
                anchors.fill: parent
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d");
                    c.reset();
                    c.beginPath();
                    c.rect(map.ox, map.oy, map.w, map.h);
                    c.clip();
                    c.fillStyle = "#e8eef5";
                    for (const ring of Land.rings) {
                        c.beginPath();
                        ring.forEach((p, i) => {
                            const y = map.oy + (90 - p[1]) / 170 * map.h;
                            i ? c.lineTo(map.px(p[0]), y) : c.moveTo(map.px(p[0]), y);
                        });
                        c.fill();
                    }
                }
            }
            Repeater {
                model: root.santa && root.santa.stops ? root.santa.stops : []
                Rectangle {
                    required property var modelData
                    required property int index
                    visible: index < root.stopCount
                    width: 5; height: 5; radius: 2.5
                    color: "#c8102e"
                    x: map.px(modelData[1]) - 2.5
                    y: map.py(modelData[0]) - 2.5
                }
            }
            Rectangle {
                readonly property real lat: root.pos ? root.pos.lat : 84
                readonly property real lon: root.pos ? root.pos.lon : 0
                visible: root.santa !== null
                width: Math.round(Kirigami.Units.gridUnit * 1.6)
                height: width
                radius: width / 2
                color: "#c8102e"
                border { width: 2; color: "white" }
                x: map.px(lon) - width / 2
                y: Math.max(map.oy, map.py(lat) - height / 2)

                Kirigami.Icon {
                    id: sleigh
                    anchors.centerIn: parent
                    width: Math.round(parent.width * 0.66)
                    height: width
                    source: "sh.jaiden.santatracker-symbolic"
                    isMask: true
                    color: "white"
                    transform: Scale { // the sleigh faces east by default
                        origin.x: sleigh.width / 2
                        xScale: root.pos && root.pos.west ? -1 : 1
                    }
                }
            }
        }

        PlasmaComponents.Label {
            Layout.alignment: Qt.AlignHCenter
            visible: root.flying
            font.bold: true
            text: root.flying ? i18n("🎁 %1 gifts delivered", root.num(root.santa.gifts.n + (root.now - root.santa.gifts.t) * root.santa.gifts.rate)) : ""
        }
        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents.ToolButton {
                text: i18n("Santa Data: NORAD Tracks Santa")
                onClicked: Qt.openUrlExternally("https://www.noradsanta.org/")
            }
            Item { Layout.fillWidth: true }
            PlasmaComponents.Label {
                visible: root.pos !== null
                text: root.pos ? i18n("%1 km/h", root.num(root.pos.kmh)) : ""
            }
        }
    }
}

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Widgets
import qs
import "../parts"
import "../catalog.js" as Catalog
Column {
    id: page
    width: parent?.width ?? 0
    spacing: 18
    readonly property var c: App.computer
    Component.onCompleted: App.ask("computer", true)
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: !!c?.battery && !!battery?.isPresent
    function size(b) { b /= 1073741824; return b >= 1024 ? (b / 1024).toFixed(1) + " TB" : Math.round(b) + " GB"; }
    function long(s) { let h = Math.floor(s / 3600), d = Math.floor(h / 24); return d ? d + (d === 1 ? " day" : " days") : h ? h + (h === 1 ? " hour" : " hours") : Math.max(1, Math.round(s / 60)) + " min"; }

    ClippingRectangle {
        width: parent.width; height: 168; radius: 16
        color: App.bg
        Image { anchors.fill: parent; source: App.wallpaper ? "file://" + App.wallpaper : ""; sourceSize.width: 1100; fillMode: Image.PreserveAspectCrop; asynchronous: true }
        Rectangle { anchors.fill: parent; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.alpha(App.bg, 0.94) } GradientStop { position: 0.55; color: Qt.alpha(App.bg, 0.72) } GradientStop { position: 1; color: Qt.alpha(App.bg, 0.15) } } }
        Column {
            anchors { left: parent.left; leftMargin: 24; verticalCenter: parent.verticalCenter }
            spacing: 5
            Label { text: page.c?.name ?? ""; color: App.strong; font { pixelSize: 22; weight: Font.DemiBold } }
            Label { text: page.c ? page.c.chip + "  ·  " + page.c.memory + " GB memory" : "" }
            Label { text: page.c?.graphics.join("  ·  ") ?? ""; color: App.muted; font.pixelSize: 12 }
            Item { width: 1; height: 4 }
            Label { text: page.c ? page.c.system + "  ·  Hyprland " + page.c.hyprland + "  ·  Linux " + page.c.kernel : ""; color: App.muted; font.pixelSize: 12 }
        }
    }

    Group {
        title: "Power"
        Line {
            first: true
            title: "Power mode"
            detail: "Saver makes the battery last; Performance is for games and heavy work"
            Choice {
                options: [[PowerProfile.PowerSaver, "Saver"], [PowerProfile.Balanced, "Balanced"]].concat(PowerProfiles.hasPerformanceProfile ? [[PowerProfile.Performance, "Performance"]] : [])
                value: PowerProfiles.profile
                onPicked: v => PowerProfiles.profile = v
            }
        }
        Line {
            visible: page.hasBattery
            title: "Battery"
            detail: !page.battery ? "" : page.battery.state === UPowerDeviceState.FullyCharged ? "Fully charged" : page.battery.state === UPowerDeviceState.Charging ? (page.battery.timeToFull > 0 ? page.long(page.battery.timeToFull) + " until full" : "Charging") : page.battery.timeToEmpty > 0 && UPower.onBattery ? "About " + page.long(page.battery.timeToEmpty) + " left" : "Plugged in"
            Label { text: Math.round((page.battery?.percentage ?? 0) * 100) + "%"; font { weight: Font.DemiBold; features: { "tnum": 1 } } }
        }
        Line {
            visible: !!page.c?.battery
            title: "Battery health"
            detail: !page.c?.battery ? "" : (page.c.battery.health >= 80 ? "Good: it still holds most of what it did when new" : page.c.battery.health >= 55 ? "Worn: it holds less than when it was new" : "Very worn: a new battery would make a big difference") + (page.c.battery.cycles ? ". Charged about " + page.c.battery.cycles + " times" : "")
            Rectangle { width: 120; height: 6; radius: 3; color: Qt.alpha(App.ink, 0.13); anchors.verticalCenter: parent.verticalCenter; Rectangle { width: parent.width * (page.c?.battery?.health ?? 0) / 100; height: 6; radius: 3; color: (page.c?.battery?.health ?? 100) >= 55 ? App.accent : App.red } }
            Label { width: 38; horizontalAlignment: Text.AlignRight; text: (page.c?.battery?.health ?? 0) + "%"; font { weight: Font.DemiBold; features: { "tnum": 1 } } anchors.verticalCenter: parent.verticalCenter }
        }
        Line { visible: !!page.c; title: "Running for"; Label { text: page.c ? page.long(Date.now() / 1000 - page.c.since) : ""; color: App.muted } }
    }
    Group {
        title: "Disk space"
        Repeater {
            model: page.c?.disks ?? []
            Line {
                id: disk
                required property var modelData
                required property int index
                readonly property real part: modelData.used / modelData.total
                first: index === 0
                title: modelData.name
                detail: page.size(modelData.free) + " free of " + page.size(modelData.total)
                Rectangle { width: 220; height: 6; radius: 3; color: Qt.alpha(App.ink, 0.13); anchors.verticalCenter: parent.verticalCenter; Rectangle { width: Math.max(6, parent.width * disk.part); height: 6; radius: 3; color: disk.part > 0.9 ? App.red : App.accent } }
                Label { width: 38; horizontalAlignment: Text.AlignRight; text: Math.round(disk.part * 100) + "%"; color: App.muted; font.features: { "tnum": 1 } anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }

    // ---- Everything you changed, with the way back ----
    readonly property var changes: App.differ.filter(k => Catalog.byKey[k] && Catalog.byKey[k].kind !== "app")
    Group {
        title: "Your changes"
        Line {
            first: true
            title: page.changes.length ? page.changes.length + (page.changes.length === 1 ? " setting is" : " settings are") + " different from how this desktop came" : "Everything is as it came"
            detail: page.changes.length ? "Screens and apps are not counted" : "What you change shows up here, with a way back"
            Pill { visible: page.changes.length > 0; text: "Put all back"; onClicked: { App.reset(page.changes); App.say("Everything is as it came. Ctrl Z brings your changes back"); } }
        }
        Repeater {
            model: page.changes
            Line {
                id: change
                required property string modelData
                readonly property var it: Catalog.byKey[modelData]
                function words(v) {
                    if (it.say) return String(it.say(v));
                    if (typeof v === "boolean" || it.on) return (it.on ? it.on.includes(v) : v) ? "On" : "Off";
                    let o = (it.options ?? []).find(o => (Array.isArray(o) ? o[0] : o) === v);
                    return o ? (Array.isArray(o) ? o[1] : o) : v === "" ? "None" : App.pretty(String(v));
                }
                title: it.title
                detail: Catalog.find(it.page).name
                Label { text: change.words(App.first(change.modelData)); color: App.muted; font { pixelSize: 12; strikeout: true } anchors.verticalCenter: parent.verticalCenter }
                Label { text: change.words(App.value(change.modelData)); font { pixelSize: 12; weight: Font.DemiBold } anchors.verticalCenter: parent.verticalCenter }
                Pill { quiet: true; icon: 0xf054d; onClicked: App.reset(change.modelData) }
            }
        }
    }
}

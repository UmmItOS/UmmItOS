import Quickshell
import Quickshell.Bluetooth as Bluez
import Quickshell.Networking
import QtQuick
import ".."

Scope {
    id: root

    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property string network: root.wifi?.networks.values.find(n => n.connected)?.name ?? ""
    readonly property string devices: Bluez.Bluetooth.devices.values.filter(d => d.connected).map(d => d.address).sort().join("\n")

    property string lastNetwork: ""
    property string lastDevices: ""
    property bool primed: false

    function nameOf(address: string): string {
        const d = Bluez.Bluetooth.devices.values.find(d => d.address === address);
        return d?.name || address;
    }

    function settleNow(): void {
        const late = Date.now() - settle.since > settle.interval * 3;
        if (quiet.running || Wake.dark > 0 || late) {
            root.lastNetwork = root.network;
            root.lastDevices = root.devices;
            return;
        }
        if (root.network !== root.lastNetwork) {
            if (root.network !== "")
                Notifs.say("Wi-Fi", I18n.t("Wi-Fi connected"), Settings.veil(root.network));
            else
                Notifs.say("Wi-Fi", I18n.t("Wi-Fi disconnected"), Settings.veil(root.lastNetwork));
            root.lastNetwork = root.network;
        }
        const now = root.devices ? root.devices.split("\n") : [];
        const before = root.lastDevices ? root.lastDevices.split("\n") : [];
        for (const address of now)
            if (!before.includes(address))
                Notifs.say("Bluetooth", I18n.t("Connected"), root.nameOf(address));
        for (const address of before)
            if (!now.includes(address))
                Notifs.say("Bluetooth", I18n.t("Disconnected"), root.nameOf(address));
        root.lastDevices = root.devices;
    }

    onNetworkChanged: if (primed) settle.start_()
    onDevicesChanged: if (primed) settle.start_()

    Connections {
        function onWoke(): void {
            quiet.restart();
        }

        target: Wake
    }

    Timer {
        id: quiet

        interval: 15000
    }

    Timer {
        id: settle

        property real since: 0

        function start_(): void {
            since = Date.now();
            restart();
        }

        onTriggered: root.settleNow()

        interval: 1500
    }

    Timer {
        onTriggered: {
            root.lastNetwork = root.network;
            root.lastDevices = root.devices;
            root.primed = true;
        }

        running: true
        interval: 3000
    }
}

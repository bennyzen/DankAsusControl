import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins
import qs.Modals.Common

PluginComponent {
    id: root

    property string activeProfile: "Balanced"
    property string asusCtlInfo: ""
    property string supergfxCtlInfo: ""
    property string activeGpuMode: "Unknown"
    property var supportedGpuModes: []
    property var supportedPowerProfiles: []
    property int batteryLevel: 0
    property int batteryLimit: 100
    property string batteryStatus: "Unknown"
    property bool showBatteryIconStash: pluginData.showBatteryIcon || false
    property string upowerInfo: ""
    readonly property bool showBatteryIcon: showBatteryIconStash && !upowerInfo.includes("MISSING") && upowerInfo.length > 0

    property real batteryEnergy: 0
    property real batteryEnergyFull: 0
    property real batteryEnergyDesign: 0
    property real batteryVoltage: 0
    property real batteryCapacity: 0
    property bool panelOverdriveStash: pluginData.panelOverdrive || false
    property bool screenAutoBrightnessStash: pluginData.screenAutoBrightness || false
    property bool panelOverdriveAvailable: false
    property bool screenAutoBrightnessAvailable: false
    property bool panelOverdriveMatched: false
    property bool screenAutoBrightnessMatched: false
    // Debug flags to force missing detection
    property bool debugForceAsusMissing: false
    property bool debugForceSupergfxMissing: false
    property bool debugForceUpowerMissing: false

    readonly property color colorPerf: pluginData.useThemeColors !== false ? Theme[pluginData.colorPerfRole || "primary"] : (pluginData.colorPerf || "#F38BA8")
    readonly property color colorBal: pluginData.useThemeColors !== false ? Theme[pluginData.colorBalRole || "primary"] : (pluginData.colorBal || "#CBA6F7")
    readonly property color colorQuiet: pluginData.useThemeColors !== false ? Theme[pluginData.colorQuietRole || "primary"] : (pluginData.colorQuiet || "#94E2D5")
    readonly property color colorGpu: pluginData.useThemeColors !== false ? Theme[pluginData.colorGpuRole || "primary"] : (pluginData.colorGpu || "#89B4FA")

    Process {
        id: procPowerGet
        command: ["asusctl", "profile", "get"]
        stdout: SplitParser {
            onRead: line => {
                var match = line.trim().match(/Active profile:\s*(\w+)/);
                if (match) {
                    root.activeProfile = match[1];
                }
            }
        }
    }

    Process {
        id: procGpuGet
        command: ["supergfxctl", "-g"]
        stdout: SplitParser {
            onRead: line => {
                root.activeGpuMode = line.trim();
            }
        }
    }

    Process {
        id: procGpuList
        command: ["supergfxctl", "-s"]
        onRunningChanged: {
            if (!running) {
                root.supportedGpuModes = root.supportedGpuModes.filter(p => p.length > 0);
            }
        }
        stdout: SplitParser {
            onRead: line => {
                var clean = line.replace(/[\[\]']/g, "").trim();
                if (clean.length > 0) {
                    root.supportedGpuModes = clean.split(/,\s*/);
                }
            }
        }
    }

    Process {
        id: procProfileList
        command: ["asusctl", "profile", "list"]
        onRunningChanged: {
            if (!running) {
                root.supportedPowerProfiles = root.supportedPowerProfiles.filter(p => p.length > 0);
            }
        }
        stdout: SplitParser {
            onRead: line => {
                var clean = line.trim();
                if (clean.length > 0 && !root.supportedPowerProfiles.includes(clean)) {
                    root.supportedPowerProfiles = root.supportedPowerProfiles.concat([clean]);
                }
            }
        }
    }

    Process {
        id: procBatteryGet
        command: ["upower", "-b"]
        stdout: SplitParser {
            onRead: line => {
                var trimmed = line.trim();

                var match = trimmed.match(/percentage:\s*(\d+)%/);
                if (match) {
                    root.batteryLevel = parseInt(match[1]);
                }

                match = trimmed.match(/state:\s*(\w+(?:-\w+)?)/);
                if (match) {
                    root.batteryStatus = match[1];
                }

                match = trimmed.match(/energy:\s*([\d,]+)\s*Wh/);
                if (match) {
                    root.batteryEnergy = parseFloat(match[1].replace(",", "."));
                }

                match = trimmed.match(/energy-full:\s*([\d,]+)\s*Wh/);
                if (match) {
                    root.batteryEnergyFull = parseFloat(match[1].replace(",", "."));
                }

                match = trimmed.match(/energy-full-design:\s*([\d,]+)\s*Wh/);
                if (match) {
                    root.batteryEnergyDesign = parseFloat(match[1].replace(",", "."));
                }

                match = trimmed.match(/voltage:\s*([\d,]+)\s*V/);
                if (match) {
                    root.batteryVoltage = parseFloat(match[1].replace(",", "."));
                }

                match = trimmed.match(/capacity:\s*([\d,]+)%/);
                if (match) {
                    root.batteryCapacity = parseFloat(match[1].replace(",", "."));
                }
            }
        }
    }

    // Check if upower is installed and get version
    Process {
        id: procUpowerInfo
        command: ["sh", "-c", "upower -v 2>&1 | head -1 || echo MISSING"]
        stdout: SplitParser {
            onRead: line => {
                if (root.debugForceUpowerMissing) {
                    root.upowerInfo = "MISSING";
                    return;
                }
                var trimmed = line.trim();
                if (trimmed === "MISSING") {
                    root.upowerInfo = "MISSING";
                } else {
                    var match = trimmed.match(/^UPower client version\s*([\d.]+)/);
                    root.upowerInfo = match ? match[1] : trimmed;
                }
            }
        }
    }

    Process {
        id: procBatteryLimitGet
        command: ["asusctl", "battery", "info"]
        stdout: SplitParser {
            onRead: line => {
                var match = line.trim().match(/Current battery charge limit:\s*(\d+)%/);
                if (match) {
                    root.batteryLimit = parseInt(match[1]);
                }
            }
        }
    }

    Process {
        id: procBatteryLimitSet
        command: ["asusctl", "battery", "limit", "80"]
        stderr: SplitParser {
            onRead: line => ToastService.showError("Battery Limit Error", line)
        }
        onExited: code => {
            if (code === 0) {
                ToastService.showInfo("Battery", "Charge limit set to " + procBatteryLimitSet.command[3] + "%");
                procBatteryLimitGet.running = true;
            }
        }
    }

    Process {
        id: procBatteryOneShot
        command: ["asusctl", "battery", "oneshot"]
        stderr: SplitParser {
            onRead: line => ToastService.showError("Battery One Shot Error", line)
        }
        onExited: code => {
            if (code === 0) {
                ToastService.showInfo("Battery One Shot", "Temporarily removing charge limit until battery reaches 100%");
            }
        }
    }

    Process {
        id: procPowerSet
        command: ["asusctl", "profile", "set", "Balanced"]
        stderr: SplitParser {
            onRead: line => ToastService.showError("ASUS Error", line)
        }
        onExited: code => {
            if (code === 0) {
                ToastService.showInfo("Power", "Profile switched");
                procPowerGet.running = true;
            }
        }
    }

    // --- GPU mode switching ---
    // supergfxd SIGKILLs every process holding /dev/nvidia* when it switches,
    // and silently rolls back if something still holds the dGPU's DRM nodes.
    // So a switch is: scan holders -> confirm -> supergfxctl -m -> verify -g.
    property string gpuPendingMode: ""
    property var gpuNvidiaUsers: []   // [{ pid, name }] holders of /dev/nvidia*
    property var gpuDrmUsers: []      // [{ pid, name, nodes }] holders of the NVIDIA card/render node
    property string gpuSetErrors: ""
    property int gpuVerifyAttempts: 0
    readonly property int gpuVerifyMaxAttempts: 5
    readonly property bool gpuBusy: procGpuScan.running || procGpuSet.running || procGpuVerify.running || gpuVerifyTimer.running

    signal gpuSwitchConfirmRequested(string mode, string title, string message, bool risky)

    // Lists processes using the NVIDIA GPU, one per line:
    //   N <pid> <comm>          holds a /dev/nvidia* device (will be killed)
    //   D <pid> <node> <comm>   holds the NVIDIA DRM card/render node (switch will likely fail)
    // fuser prints PIDs on stdout and file names on stderr. Only processes this
    // user can inspect are found, which covers the user's own apps.
    Process {
        id: procGpuScan
        command: ["sh", "-c", "for p in $(fuser /dev/nvidia* 2>/dev/null); do printf 'N %s %s\\n' \"$p\" \"$(ps -o comm= -p \"$p\")\"; done; " + "for c in /sys/class/drm/card*; do case ${c##*/} in *-*) continue ;; esac; " + "[ \"$(cat \"$c/device/vendor\" 2>/dev/null)\" = 0x10de ] || continue; " + "for n in \"$c\" \"$c\"/device/drm/renderD*; do [ -e \"$n\" ] || continue; " + "for p in $(fuser \"/dev/dri/${n##*/}\" 2>/dev/null); do printf 'D %s %s %s\\n' \"$p\" \"${n##*/}\" \"$(ps -o comm= -p \"$p\")\"; done; done; done; true"]
        stdout: SplitParser {
            onRead: line => root.addGpuUser(line.trim())
        }
        onExited: code => root.requestGpuConfirm()
    }

    Process {
        id: procGpuSet
        command: ["supergfxctl", "-m", "Hybrid"]
        stderr: SplitParser {
            onRead: line => {
                var trimmed = line.trim();
                if (trimmed.length > 0)
                    root.gpuSetErrors += (root.gpuSetErrors.length > 0 ? "\n" : "") + trimmed;
            }
        }
        onExited: code => {
            if (code !== 0) {
                ToastService.showError("GPU switch to " + root.gpuPendingMode + " failed", root.gpuSetErrors.length > 0 ? root.gpuSetErrors : "supergfxctl exited with code " + code + ", see journalctl -u supergfxd");
                procGpuGet.running = true;
                root.gpuPendingMode = "";
                return;
            }
            root.gpuVerifyAttempts = 0;
            procGpuVerify.running = true;
        }
    }

    // Re-reads the mode after a switch. supergfxd may still be settling (or
    // rolling back), so a mismatch is retried a few times before it counts.
    Process {
        id: procGpuVerify
        property string mode: ""
        command: ["supergfxctl", "-g"]
        stdout: SplitParser {
            onRead: line => {
                var trimmed = line.trim();
                if (trimmed.length > 0)
                    procGpuVerify.mode = trimmed;
            }
        }
        onStarted: procGpuVerify.mode = ""
        onExited: code => root.checkGpuVerify(procGpuVerify.mode)
    }

    Timer {
        id: gpuVerifyTimer
        interval: 1000
        repeat: false
        onTriggered: procGpuVerify.running = true
    }

    Process {
        id: procPanelOverdriveGet
        command: ["asusctl", "armoury", "get", "panel_overdrive"]
        stdout: SplitParser {
            onRead: line => {
                var match = line.trim().match(/current:.*\(\s*(\d+)\s*\)/);
                if (match) {
                    root.panelOverdriveStash = parseInt(match[1]) === 1;
                    if (pluginService) {
                        pluginService.savePluginData(pluginId, "panelOverdrive", root.panelOverdriveStash);
                    }
                }
            }
        }
    }

    Process {
        id: procPanelOverdriveSet
        command: ["asusctl", "armoury", "set", "panel_overdrive", "0"]
        stderr: SplitParser {
            onRead: line => ToastService.showError("Panel Overdrive Error", line)
        }
        onExited: code => {
            if (code === 0) {
                ToastService.showInfo("Display", "Panel overdrive " + (root.panelOverdriveStash ? "enabled" : "disabled"));
                procPanelOverdriveGet.running = true;
            }
        }
    }

    Process {
        id: procScreenAutoBrightnessGet
        command: ["asusctl", "armoury", "get", "screen_auto_brightness"]
        stdout: SplitParser {
            onRead: line => {
                var match = line.trim().match(/current:.*\(\s*(\d+)\s*\)/);
                if (match) {
                    root.screenAutoBrightnessStash = parseInt(match[1]) === 1;
                    if (pluginService) {
                        pluginService.savePluginData(pluginId, "screenAutoBrightness", root.screenAutoBrightnessStash);
                    }
                }
            }
        }
    }

    Process {
        id: procScreenAutoBrightnessSet
        command: ["asusctl", "armoury", "set", "screen_auto_brightness", "0"]
        stderr: SplitParser {
            onRead: line => ToastService.showError("Screen Auto Brightness Error", line)
        }
        onExited: code => {
            if (code === 0) {
                ToastService.showInfo("Display", "Screen auto brightness " + (root.screenAutoBrightnessStash ? "enabled" : "disabled"));
                procScreenAutoBrightnessGet.running = true;
            }
        }
    }

    // Check if asusctl is installed and get version
    Process {
        id: procAsusCtlInfo
        command: ["sh", "-c", "asusctl info || echo MISSING"]
        stdout: SplitParser {
            onRead: line => {
                if (root.debugForceAsusMissing) {
                    root.asusCtlInfo = "MISSING";
                    return;
                }
                var trimmed = line.trim();
                // Look for the line containing the software version
                var match = trimmed.match(/Software version:\s*([\d\.]+)/);
                if (match) {
                    root.asusCtlInfo = match[1];
                } else if (trimmed === "MISSING") {
                    root.asusCtlInfo = "MISSING";
                }
            }
        }
    }

    // Check if supergfxctl is installed and get version
    Process {
        id: procSupergfxCtlInfo
        command: ["sh", "-c", "supergfxctl -v || echo MISSING"]
        stdout: SplitParser {
            onRead: line => {
                if (root.debugForceSupergfxMissing) {
                    root.supergfxCtlInfo = "MISSING";
                    return;
                }
                var trimmed = line.trim();
                if (trimmed === "MISSING") {
                    root.supergfxCtlInfo = "MISSING";
                } else {
                    // Expected format: "supergfxctl X.Y.Z"
                    var match = trimmed.match(/([\d]+(?:\.[\d]+)*)/);
                    root.supergfxCtlInfo = match ? match[1] : trimmed;
                }
            }
        }
    }

    Process {
        id: procArmouryList
        command: ["asusctl", "armoury", "list"]
        onRunningChanged: {
            if (!running) {
                root.panelOverdriveAvailable = root.panelOverdriveMatched;
                root.screenAutoBrightnessAvailable = root.screenAutoBrightnessMatched;
            }
        }
        stdout: SplitParser {
            onRead: line => {
                var trimmed = line.trim();
                var name = trimmed.split(':')[0].trim();
                if (name === "panel_overdrive") {
                    root.panelOverdriveMatched = true;
                }
                if (name === "screen_auto_brightness") {
                    root.screenAutoBrightnessMatched = true;
                }
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            procPowerGet.running = true;
            procGpuGet.running = true;
            procBatteryGet.running = true;
            procBatteryLimitGet.running = true;
            procPanelOverdriveGet.running = true;
            procScreenAutoBrightnessGet.running = true;
        }
    }

    Component.onCompleted: {
        procGpuList.running = true;
        procProfileList.running = true;
        procBatteryGet.running = true;
        procBatteryLimitGet.running = true;
        procAsusCtlInfo.running = true;
        procSupergfxCtlInfo.running = true;
        procUpowerInfo.running = true;
        procPanelOverdriveGet.running = true;
        procScreenAutoBrightnessGet.running = true;
        procArmouryList.running = true;
    }

    function setPowerProfile(name) {
        procPowerSet.command = ["asusctl", "profile", "set", name];
        procPowerSet.running = true;
        root.activeProfile = name;
    }

    // Click on a GPU mode: scan for NVIDIA users first, then ask for confirmation.
    function setGpuMode(mode) {
        if (mode === root.activeGpuMode || root.gpuBusy)
            return;
        root.gpuPendingMode = mode;
        root.gpuNvidiaUsers = [];
        root.gpuDrmUsers = [];
        procGpuScan.running = true;
    }

    function addGpuUser(line) {
        var parts = line.split(" ");
        var pid = parseInt(parts[1]);
        if (isNaN(pid))
            return;
        if (parts[0] === "N" && parts.length >= 3) {
            if (root.gpuNvidiaUsers.some(u => u.pid === pid))
                return;
            root.gpuNvidiaUsers = root.gpuNvidiaUsers.concat([{ "pid": pid, "name": parts.slice(2).join(" ") || "?" }]);
        } else if (parts[0] === "D" && parts.length >= 4) {
            const node = parts[2];
            const users = root.gpuDrmUsers.slice();
            const existing = users.find(u => u.pid === pid);
            if (existing) {
                if (!existing.nodes.includes(node))
                    existing.nodes.push(node);
            } else {
                users.push({ "pid": pid, "name": parts.slice(3).join(" ") || "?", "nodes": [node] });
            }
            root.gpuDrmUsers = users;
        }
    }

    function formatGpuUsers(users, withNodes) {
        var maxShown = 10;
        var lines = users.slice(0, maxShown).map(u => "  \u2022 " + u.name + " (PID " + u.pid + (withNodes ? ", " + u.nodes.join(", ") : "") + ")");
        if (users.length > maxShown)
            lines.push("  \u2026 and " + (users.length - maxShown) + " more");
        return lines.join("\n");
    }

    function requestGpuConfirm() {
        var mode = root.gpuPendingMode;
        if (mode.length === 0)
            return;
        var message = "supergfxd will switch the GPU from " + root.activeGpuMode + " to " + mode + ". You stay logged in.\n\n";
        if (root.gpuNvidiaUsers.length > 0)
            message += "These apps are using the NVIDIA GPU and will be closed without saving:\n" + root.formatGpuUsers(root.gpuNvidiaUsers, false);
        else
            message += "No apps are using the NVIDIA GPU.";
        var risky = root.gpuDrmUsers.length > 0;
        if (risky)
            message += "\n\nWarning: these processes hold the NVIDIA display device, so the switch will probably fail and supergfxd will stay in " + root.activeGpuMode + ":\n" + root.formatGpuUsers(root.gpuDrmUsers, true);
        root.gpuSwitchConfirmRequested(mode, "Switch GPU to " + mode + "?", message, risky || root.gpuNvidiaUsers.length > 0);
    }

    function confirmGpuMode(mode) {
        if (root.gpuBusy || mode !== root.gpuPendingMode || mode === root.activeGpuMode) {
            root.gpuPendingMode = "";
            return;
        }
        root.gpuSetErrors = "";
        procGpuSet.command = ["supergfxctl", "-m", mode];
        procGpuSet.running = true;
    }

    function cancelGpuMode() {
        root.gpuPendingMode = "";
    }

    function checkGpuVerify(current) {
        var mode = root.gpuPendingMode;
        if (current.length > 0)
            root.activeGpuMode = current;
        if (current === mode) {
            ToastService.showInfo("GPU mode switched to " + mode);
            root.gpuPendingMode = "";
            procGpuList.running = true;
            return;
        }
        root.gpuVerifyAttempts += 1;
        if (root.gpuVerifyAttempts < root.gpuVerifyMaxAttempts) {
            gpuVerifyTimer.start();
            return;
        }
        ToastService.showError("GPU switch to " + mode + " failed", "Still in " + (current || "an unknown mode") + ", see journalctl -u supergfxd");
        root.gpuPendingMode = "";
    }

    function setBatteryLimit(limit) {
        if (limit < 20 || limit > 100)
            return;
        if (procBatteryLimitSet.running)
            return;
        procBatteryLimitSet.command = ["asusctl", "battery", "limit", limit.toString()];
        procBatteryLimitSet.running = true;
        root.batteryLimit = limit;
    }

    function triggerOneShot() {
        if (procBatteryOneShot.running)
            return;
        procBatteryOneShot.running = true;
    }

    function togglePanelOverdrive() {
        if (procPanelOverdriveSet.running)
            return;
        root.panelOverdriveStash = !root.panelOverdriveStash;
        procPanelOverdriveSet.command = ["asusctl", "armoury", "set", "panel_overdrive", root.panelOverdriveStash ? "1" : "0"];
        procPanelOverdriveSet.running = true;
    }

    function toggleScreenAutoBrightness() {
        if (procScreenAutoBrightnessSet.running)
            return;
        root.screenAutoBrightnessStash = !root.screenAutoBrightnessStash;
        procScreenAutoBrightnessSet.command = ["asusctl", "armoury", "set", "screen_auto_brightness", root.screenAutoBrightnessStash ? "1" : "0"];
        procScreenAutoBrightnessSet.running = true;
    }

    function getModeColor(modeName) {
        if (modeName === "Performance")
            return root.colorPerf;
        if (modeName === "Quiet")
            return root.colorQuiet;
        return root.colorBal;
    }

    function getModeIcon(modeName) {
        if (modeName === "Performance")
            return "rocket_launch";
        if (modeName === "Quiet")
            return "bedtime";
        return "balance";
    }

    function getBatteryStatusFormatted(status) {
        if (status === "Unknown")
            return status;
        return status.charAt(0).toUpperCase() + status.slice(1).replace(/-/g, " ");
    }

    function getBatteryIcon(status) {
        if (status === "charging" || status === "pending-charge")
            return "battery_charging_full";
        if (status === "fully-charged")
            return "battery_full";
        if (status === "discharging" || status === "pending-discharge")
            return "battery_std";
        if (status === "empty")
            return "battery_alert";
        return "battery_std";
    }

    horizontalBarPill: Component {
        Item {
            implicitWidth: root.showBatteryIcon ? 70 : Theme.iconSize
            implicitHeight: Theme.iconSize
            Row {
                anchors.centerIn: parent
                spacing: 4
                DankIcon {
                    name: root.showBatteryIcon ? root.getBatteryIcon(root.batteryStatus) : root.getModeIcon(root.activeProfile)
                    size: root.showBatteryIcon ? 18 : Theme.iconSize * 0.85
                    color: root.showBatteryIcon ? Theme.surfaceText : root.getModeColor(root.activeProfile)
                }
                StyledText {
                    text: root.batteryLevel + "%"
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceText
                    visible: root.showBatteryIcon
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    // Last measured popout content height. contentWrapper lives inside the popoutContent
    // Component, so it is out of scope here; the content reports its height instead.
    property real popoutContentHeight: 0

    popoutWidth: 400
    popoutHeight: Math.max(200, popoutContentHeight + PopoutMetrics.contentPadding * 2)

    popoutContent: Component {
        PopoutComponent {
            id: popup
            headerText: "Dank ASUS Control"

            onImplicitHeightChanged: root.popoutContentHeight = implicitHeight
            Component.onCompleted: root.popoutContentHeight = implicitHeight

            function onOpened() {
                procPowerGet.running = true;
                procGpuGet.running = true;
                procGpuList.running = true;
                procProfileList.running = true;
                procBatteryGet.running = true;
                procBatteryLimitGet.running = true;
                procAsusCtlInfo.running = true;
                procSupergfxCtlInfo.running = true;
                procUpowerInfo.running = true;
                procPanelOverdriveGet.running = true;
                procScreenAutoBrightnessGet.running = true;
                procArmouryList.running = true;
            }

            Item {
                id: contentWrapper
                width: parent.width
                implicitHeight: mainCol.implicitHeight

                Column {
                    id: mainCol
                    width: parent.width
                    spacing: Theme.spacingM

                    // Information section
                    StyledText {
                        text: "Information"
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.Bold
                        color: Theme.surfaceVariantText
                        visible: !root.upowerInfo.includes("MISSING")
                    }
                    Row {
                        width: parent.width
                        spacing: Theme.spacingS
                        visible: !root.upowerInfo.includes("MISSING")

                        DankIcon {
                            name: "info"
                            size: 20
                            color: Theme.surfaceText
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        StyledText {
                            text: "Status: " + root.getBatteryStatusFormatted(root.batteryStatus)
                            font.pixelSize: Theme.fontSizeMedium
                            color: Theme.surfaceText
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    Row {
                        width: parent.width
                        spacing: Theme.spacingM
                        visible: !root.upowerInfo.includes("MISSING")

                        Column {
                            spacing: 2
                            StyledText {
                                text: "Percentage"
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                            }
                            StyledText {
                                text: root.batteryLevel + "%"
                                font.pixelSize: Theme.fontSizeMedium
                                color: Theme.surfaceText
                            }
                        }
                        Column {
                            spacing: 2
                            StyledText {
                                text: "Capacity"
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                            }
                            StyledText {
                                text: Math.round(root.batteryCapacity) + "%"
                                font.pixelSize: Theme.fontSizeMedium
                                color: Theme.surfaceText
                            }
                        }
                        Column {
                            spacing: 2
                            StyledText {
                                text: "Voltage"
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                            }
                            StyledText {
                                text: root.batteryVoltage.toFixed(2) + " V"
                                font.pixelSize: Theme.fontSizeMedium
                                color: Theme.surfaceText
                            }
                        }
                    }
                    Row {
                        width: parent.width
                        spacing: Theme.spacingM
                        visible: !root.upowerInfo.includes("MISSING") && root.batteryEnergy > 0

                        Column {
                            spacing: 2
                            StyledText {
                                text: "Current"
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                            }
                            StyledText {
                                text: root.batteryEnergy.toFixed(1) + " Wh"
                                font.pixelSize: Theme.fontSizeMedium
                                color: Theme.surfaceText
                            }
                        }
                        Column {
                            spacing: 2
                            StyledText {
                                text: "Full"
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                            }
                            StyledText {
                                text: root.batteryEnergyFull.toFixed(1) + " Wh"
                                font.pixelSize: Theme.fontSizeMedium
                                color: Theme.surfaceText
                            }
                        }
                        Column {
                            spacing: 2
                            StyledText {
                                text: "Design"
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                            }
                            StyledText {
                                text: root.batteryEnergyDesign.toFixed(1) + " Wh"
                                font.pixelSize: Theme.fontSizeMedium
                                color: Theme.surfaceText
                            }
                        }
                    }

                    // Separator
                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.outlineVariant
                        opacity: 0.5
                        visible: !root.upowerInfo.includes("MISSING") || !root.supergfxCtlInfo.includes("MISSING")
                    }


                    StyledText {
                        text: "Power Profile"
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.Bold
                        color: Theme.surfaceVariantText
                        visible: !root.asusCtlInfo.includes("MISSING")
                    }
                    Row {
                        spacing: Theme.spacingS
                        width: parent.width
                        visible: !root.asusCtlInfo.includes("MISSING")

                        Repeater {
                            id: profileRepeater
                            model: root.supportedPowerProfiles.length > 0 ? root.supportedPowerProfiles : ["Quiet", "Balanced", "Performance"]

                            StyledRect {
                                width: (parent.width - (Theme.spacingS * (profileRepeater.count - 1))) / profileRepeater.count
                                height: 70
                                radius: Theme.cornerRadius

                                color: root.activeProfile === modelData ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow
                                border.width: root.activeProfile === modelData ? 2 : 0
                                border.color: root.getModeColor(modelData)

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 4

                                    DankIcon {
                                        name: root.getModeIcon(modelData)
                                        size: 20
                                        color: root.getModeColor(modelData)
                                        anchors.horizontalCenter: parent.horizontalCenter
                                    }

                                    StyledText {
                                        text: modelData
                                        font.pixelSize: Theme.fontSizeSmall
                                        anchors.horizontalCenter: parent.horizontalCenter
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setPowerProfile(modelData)
                                }
                            }
                        }
                    }

                    StyledText {
                        text: "Battery Charge Limit"
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.Bold
                        color: Theme.surfaceVariantText
                        visible: !root.asusCtlInfo.includes("MISSING")
                    }
                    Row {
                        width: parent.width
                        spacing: Theme.spacingS
                        visible: !root.asusCtlInfo.includes("MISSING")

                        DankSlider {
                            width: parent.width - 80
                            value: root.batteryLimit
                            minimum: 20
                            maximum: 100
                            step: 5
                            unit: "%"
                            leftIcon: "battery_std"
                            rightIcon: "battery_charging_full"
                            onSliderDragFinished: finalValue => root.setBatteryLimit(finalValue)
                        }
                        StyledText {
                            text: root.batteryLimit + "%"
                            font.pixelSize: Theme.fontSizeMedium
                            color: Theme.surfaceText
                            anchors.verticalCenter: parent.verticalCenter
                            width: 50
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                    Row {
                        width: parent.width
                        spacing: Theme.spacingS
                        visible: !root.asusCtlInfo.includes("MISSING")

                        StyledRect {
                            width: parent.width
                            height: 36
                            radius: Theme.cornerRadius
                            color: Theme.surfaceContainerLow

                            Row {
                                anchors.centerIn: parent
                                spacing: Theme.spacingS

                                DankIcon {
                                    name: "bolt"
                                    size: 18
                                    color: Theme.primary
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                StyledText {
                                    text: "One Shot"
                                    font.pixelSize: Theme.fontSizeMedium
                                    color: Theme.surfaceText
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.triggerOneShot()
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.outlineVariant
                        opacity: 0.5
                        visible: !root.supergfxCtlInfo.includes("MISSING") || (!root.asusCtlInfo.includes("MISSING") && (root.panelOverdriveAvailable || root.screenAutoBrightnessAvailable))
                    }

                    StyledText {
                        text: "Display"
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.Bold
                        color: Theme.surfaceVariantText
                        visible: !root.asusCtlInfo.includes("MISSING") && (root.panelOverdriveAvailable || root.screenAutoBrightnessAvailable)
                    }
                    Row {
                        width: parent.width
                        spacing: Theme.spacingS
                        visible: !root.asusCtlInfo.includes("MISSING") && root.panelOverdriveAvailable

                        StyledText {
                            text: "Panel Overdrive"
                            font.pixelSize: Theme.fontSizeMedium
                            color: Theme.surfaceText
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Item {
                            width: 1
                            height: 1
                        }
                        DankIcon {
                            name: root.panelOverdriveStash ? "toggle_on" : "toggle_off"
                            size: 24
                            color: Theme.primary
                            anchors.verticalCenter: parent.verticalCenter
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.togglePanelOverdrive()
                            }
                        }
                    }
                    Row {
                        width: parent.width
                        spacing: Theme.spacingS
                        visible: !root.asusCtlInfo.includes("MISSING") && root.screenAutoBrightnessAvailable

                        StyledText {
                            text: "Screen Auto Brightness"
                            font.pixelSize: Theme.fontSizeMedium
                            color: Theme.surfaceText
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Item {
                            width: 1
                            height: 1
                        }
                        DankIcon {
                            name: root.screenAutoBrightnessStash ? "toggle_on" : "toggle_off"
                            size: 24
                            color: Theme.primary
                            anchors.verticalCenter: parent.verticalCenter
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleScreenAutoBrightness()
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.outlineVariant
                        opacity: 0.5
                        visible: !root.supergfxCtlInfo.includes("MISSING")
                    }
                    StyledText {
                        text: "GPU Mode"
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.Bold
                        color: Theme.surfaceVariantText
                        visible: !root.supergfxCtlInfo.includes("MISSING")
                    }
                    // GPU Mode note
                    StyledText {
                        width: parent.width
                        text: root.gpuBusy && root.gpuPendingMode.length > 0 && !procGpuScan.running ? "Switching to " + root.gpuPendingMode + "\u2026" : "Switching closes apps using the NVIDIA GPU; you stay logged in."
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                        wrapMode: Text.WordWrap
                        horizontalAlignment: Text.AlignHCenter
                        visible: !root.supergfxCtlInfo.includes("MISSING")
                    }
                    Flow {
                        width: parent.width
                        spacing: Theme.spacingS
                        visible: !root.supergfxCtlInfo.includes("MISSING")

                        Repeater {
                            model: root.supportedGpuModes

                            StyledRect {
                                width: (mainCol.width / 2) - Theme.spacingS
                                height: 45
                                radius: Theme.cornerRadius

                                color: root.activeGpuMode === modelData ? root.colorGpu : Theme.surfaceContainerLow

                                Row {
                                    anchors.centerIn: parent
                                    spacing: Theme.spacingS

                                    DankIcon {
                                        name: "memory"
                                        size: 18
                                        color: root.activeGpuMode === modelData ? Theme.onPrimary : Theme.surfaceText
                                    }

                                    StyledText {
                                        text: modelData
                                        color: root.activeGpuMode === modelData ? Theme.onPrimary : Theme.surfaceText
                                        font.weight: root.activeGpuMode === modelData ? Font.Bold : Font.Normal
                                    }
                                }

                                opacity: root.gpuBusy && root.activeGpuMode !== modelData ? 0.5 : 1

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !root.gpuBusy
                                    cursorShape: root.activeGpuMode === modelData ? Qt.ArrowCursor : Qt.PointingHandCursor
                                    onClicked: root.setGpuMode(modelData)
                                }
                            }
                        }
                    }
                }

                // GPU switch confirmation, drawn over the popout content.
                ConfirmDialogOverlay {
                    id: gpuConfirm
                    anchors.fill: parent
                }
            }

            Connections {
                target: root
                function onGpuSwitchConfirmRequested(mode, title, message, risky) {
                    gpuConfirm.showWithOptions({
                        "title": title,
                        "message": message,
                        "confirmText": "Switch",
                        "cancelText": "Cancel",
                        "danger": risky,
                        "onConfirm": function () { root.confirmGpuMode(mode); },
                        "onCancel": function () { root.cancelGpuMode(); }
                    });
                }
            }
            // Version and installation status
            Rectangle {
                width: parent.width
                height: 1
                color: Theme.outlineVariant
                opacity: 0.5
            }
            // Spacing before version info
            Rectangle {
                width: parent.width
                height: Theme.spacingM
                color: "transparent"
            }
            StyledText {
                width: parent.width
                // Show each tool version on its own line with a label
                text: "asusctl: " + root.asusCtlInfo + "\n" + "supergfxctl: " + root.supergfxCtlInfo + "\n" + "upower: " + root.upowerInfo
                font.pixelSize: Theme.fontSizeSmall
                // If any tool is missing, show error color
                color: (root.asusCtlInfo.includes("MISSING") && root.supergfxCtlInfo.includes("MISSING") && root.upowerInfo.includes("MISSING")) ? Theme.error : Theme.surfaceText
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignRight
                visible: true
            }
        }
    }
}

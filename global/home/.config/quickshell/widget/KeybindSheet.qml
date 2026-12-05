pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls
import "../asset" as Asset

// Keybind cheat sheet over the focused monitor (Fn + ? or Super + ?).
// Typing filters it; Escape or a click outside closes it.
LazyLoader {
    active: Asset.Keybinds.open

    PanelWindow {
        id: root

        // Sections go to the shorter of two columns.
        readonly property var columns: {
            const columns = [[], []];
            const heights = [0, 0];
            Asset.Keybinds.filtered.forEach(section => {
                const index = heights[0] <= heights[1] ? 0 : 1;
                columns[index].push(section);
                heights[index] += section.rows.length + 2;
            });
            return columns;
        }

        screen: Quickshell.screens.find(screen => screen.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        color: Asset.Theme.alpha(Asset.Theme.shadow, 0.35)
        exclusiveZone: 0
        exclusionMode: ExclusionMode.Ignore

        anchors {
            top: true
            right: true
            bottom: true
            left: true
        }

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-keybinds"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        MouseArea {
            anchors.fill: parent
            onClicked: Asset.Keybinds.close()
        }

        Rectangle {
            id: card

            readonly property int padding: 20

            anchors.centerIn: parent
            width: Math.min(980, parent.width - 160)
            height: Math.min(header.height + body.implicitHeight + padding * 3 + Asset.Theme.frameWidth * 2, parent.height - 160)
            radius: Asset.Theme.innerRadius + Asset.Theme.frameWidth
            color: Asset.Theme.frame

            // Swallows clicks on the card.
            MouseArea {
                anchors.fill: parent
            }

            Rectangle {
                id: inner

                anchors.fill: parent
                anchors.margins: Asset.Theme.frameWidth
                radius: Asset.Theme.innerRadius
                color: Asset.Theme.panel
            }

            Item {
                id: header

                anchors.left: inner.left
                anchors.right: inner.right
                anchors.top: inner.top
                anchors.margins: card.padding
                height: 30

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Keybinds"
                    color: Asset.Theme.text
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                }

                TextField {
                    id: search

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 260
                    topPadding: 6
                    bottomPadding: 6
                    leftPadding: 10
                    rightPadding: 10
                    placeholderText: "Filter"
                    placeholderTextColor: Asset.Theme.alpha(Asset.Theme.muted, 0.7)
                    color: Asset.Theme.text
                    selectionColor: Asset.Theme.selection
                    selectedTextColor: Asset.Theme.selectionText
                    font.pixelSize: Asset.Theme.fontBody
                    focus: true
                    onTextChanged: Asset.Keybinds.query = text
                    Keys.onEscapePressed: Asset.Keybinds.close()

                    background: Rectangle {
                        radius: Asset.Theme.radiusSmall
                        color: Asset.Theme.input
                        border.width: 1
                        border.color: search.activeFocus ? Asset.Theme.focus : Asset.Theme.border
                    }

                    Component.onCompleted: forceActiveFocus()
                }
            }

            Flickable {
                anchors.left: inner.left
                anchors.right: inner.right
                anchors.top: header.bottom
                anchors.bottom: inner.bottom
                anchors.margins: card.padding
                contentHeight: body.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: body

                    width: parent.width
                    spacing: 28

                    Repeater {
                        model: root.columns

                        delegate: Column {
                            id: column

                            required property var modelData

                            width: (body.width - body.spacing) / 2
                            spacing: 18

                            Repeater {
                                model: column.modelData

                                delegate: Column {
                                    id: section

                                    required property var modelData

                                    width: column.width
                                    spacing: 2

                                    Text {
                                        bottomPadding: 4
                                        text: section.modelData.section.toUpperCase()
                                        color: Asset.Theme.accent
                                        font.pixelSize: Asset.Theme.fontSmall
                                        font.weight: Font.DemiBold
                                        font.letterSpacing: 1
                                    }

                                    Repeater {
                                        model: section.modelData.rows

                                        delegate: Item {
                                            id: row

                                            required property var modelData

                                            width: section.width
                                            height: 26

                                            Text {
                                                anchors.left: parent.left
                                                anchors.right: combos.left
                                                anchors.rightMargin: 12
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: row.modelData.text
                                                color: Asset.Theme.text
                                                font.pixelSize: Asset.Theme.fontBody
                                                elide: Text.ElideRight
                                            }

                                            Row {
                                                id: combos

                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6

                                                Repeater {
                                                    model: row.modelData.combos

                                                    delegate: KeyCombo {
                                                        required property var modelData
                                                        required property int index

                                                        anchors.verticalCenter: parent.verticalCenter
                                                        combo: modelData
                                                        alternative: index > 0
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

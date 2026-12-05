pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import "../asset" as Asset

// Scratch note in a floating window, opened by the bottom-right dot. It is
// saved to ~/.local/state/quickshell/note.md on Ctrl+S and when the window
// closes. Ctrl+= and Ctrl+- change the font size; the label in the corner
// toggles Markdown rendering.
Item {
    id: root

    property bool active: false

    function toggle() {
        if (root.active)
            loader.item.save();
        root.active = !root.active;
    }

    Loader {
        id: loader

        active: root.active

        sourceComponent: FloatingWindow {
            id: popup

            property int fontSize: 12
            property bool markdown: false

            function save() {
                file.setText(noteArea.text);
            }

            title: "Notes"
            implicitWidth: 320
            implicitHeight: 400
            color: Asset.Theme.raised
            visible: true

            onVisibleChanged: {
                if (!visible) {
                    popup.save();
                    root.active = false;
                }
            }

            Asset.StateFile {
                id: file
                name: "note.md"
            }

            Component.onCompleted: {
                noteArea.text = file.text();
                noteArea.cursorPosition = noteArea.length;
                noteArea.forceActiveFocus();
            }

            Shortcut {
                sequence: "Ctrl+S"
                onActivated: popup.save()
            }

            Shortcut {
                sequence: "Ctrl+="
                onActivated: popup.fontSize = Math.min(popup.fontSize + 2, 128)
            }

            Shortcut {
                sequence: "Ctrl+-"
                onActivated: popup.fontSize = Math.max(popup.fontSize - 2, 8)
            }

            Column {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6

                Item {
                    width: parent.width
                    height: 16

                    Text {
                        text: "Notes"
                        color: Asset.Theme.accent
                        font.pixelSize: Asset.Theme.fontHeading
                        font.weight: Font.Bold
                    }

                    Text {
                        anchors.right: parent.right
                        text: popup.markdown ? "md" : "txt"
                        color: Asset.Theme.muted
                        font.pixelSize: Asset.Theme.fontBody

                        TapHandler {
                            onTapped: popup.markdown = !popup.markdown
                        }
                    }
                }

                Flickable {
                    width: parent.width
                    height: parent.height - 22
                    contentHeight: noteArea.implicitHeight
                    clip: true
                    flickableDirection: Flickable.VerticalFlick

                    ScrollBar.vertical: ScrollBar {
                        id: scrollBar

                        contentItem: Rectangle {
                            implicitWidth: 5
                            radius: 3
                            color: scrollBar.hovered || scrollBar.pressed ? Asset.Theme.accent : Asset.Theme.border
                        }
                    }

                    TextEdit {
                        id: noteArea

                        width: parent.width
                        color: Asset.Theme.text
                        selectedTextColor: Asset.Theme.selectionText
                        selectionColor: Asset.Theme.selection
                        font.pixelSize: popup.fontSize
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                        focus: true
                        textFormat: popup.markdown ? TextEdit.MarkdownText : TextEdit.PlainText
                    }
                }
            }
        }
    }
}

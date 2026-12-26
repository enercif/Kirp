//
//  KirpApp.swift
//  kirp
//
//  Created by Enis Erdem Ciftci on 15.09.26.
//

import AppKit
import SwiftUI

@main
struct KirpApp: App {
    @State private var streamController = StreamController()

    var body: some Scene {
        MenuBarExtra("Kirp", image: streamController.isStreaming ? "MenuBarIconOn" : "MenuBarIconOff") {
            MenuContent(streamController: streamController)
        }

        Settings {
            SettingsView()
        }
        .windowLevel(.floating)
    }
}

private struct MenuContent: View {
    @Bindable var streamController: StreamController
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Bereich auswählen") {
            streamController.startSectionSelector()
        }

        Button(streamController.isStreaming ? "Bereich anpassen" : "Letzten Bereich verwenden") {
            streamController.editLastSection()
        }
        .disabled(!streamController.hasLastSection)

        if streamController.isStreaming {
            Toggle("Zeichnen", isOn: $streamController.isDrawing)

            Toggle("Lupe", isOn: $streamController.isZooming)

            Toggle("Stream unscharf", isOn: $streamController.isBlurred)

            Toggle("Stream-Fenster anpinnen", isOn: $streamController.isPinned)

            Button("Stream beenden") {
                streamController.stopStream()
            }
        }

        Divider()

        Button("Einstellungen…") {
            // Menu bar apps are not active by default, so the window would open behind others.
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")

        Divider()

        Button("Beenden") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

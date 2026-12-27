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
        Button("Select Region") {
            streamController.startSectionSelector()
        }

        Button(streamController.isStreaming ? "Adjust Region" : "Use Last Region") {
            streamController.editLastSection()
        }
        .disabled(!streamController.hasLastSection)

        if streamController.isStreaming {
            Toggle("Draw", isOn: $streamController.isDrawing)

            Toggle("Magnify", isOn: $streamController.isZooming)

            Toggle("Blur Stream", isOn: $streamController.isBlurred)

            Toggle("Pin Stream Window", isOn: $streamController.isPinned)

            Button("Stop Stream") {
                streamController.stopStream()
            }
        }

        Divider()

        Button("Settings…") {
            // Menu bar apps are not active by default, so the window would open behind others.
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")

        Divider()

        Button("Quit") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

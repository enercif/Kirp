//
//  SettingsView.swift
//  kirp
//

import SwiftUI
import KeyboardShortcuts

struct SettingsView: View {
    /// macOS keeps the closed window, and with it a row for every installed app. So the panes only exist while it is open.
    @State private var isOpen = false

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { if isOpen { GeneralPane() } }
            Tab("Show in Stream", systemImage: "eye") { if isOpen { ShownAppsPane() } }
            Tab("Shortcuts", systemImage: "keyboard") { if isOpen { ShortcutsPane() } }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 420)
        .onAppear { isOpen = true }
        .onDisappear { isOpen = false }
    }
}

private struct GeneralPane: View {
    @AppStorage(AppSettings.showsCursorKey) private var showsCursor = AppSettings.showsCursorDefault
    @AppStorage(AppSettings.pinsWindowKey) private var pinsWindow = AppSettings.pinsWindowDefault
    @AppStorage(AppSettings.showsBorderKey) private var showsBorder = AppSettings.showsBorderDefault
    @AppStorage(AppSettings.borderColorKey) private var borderColor = AppSettings.borderColorDefault

    var body: some View {
        Form {
            Section("Capture") {
                Toggle("Show mouse pointer in stream", isOn: $showsCursor)
            }

            Section {
                Toggle("Pin Stream Window", isOn: $pinsWindow)
            } header: {
                Text("Stream Window")
            } footer: {
                Text("New streams then start with the window in front. For the current stream, use the pin in the bar.")
                    .foregroundStyle(.secondary)
            }

            Section("Border") {
                Toggle("Show dashed border around the region", isOn: $showsBorder)
                ColorPicker("Border color", selection: $borderColor, supportsOpacity: false)
                    .disabled(!showsBorder)
            }
        }
        // The settings window floats at level 19, above the color panel's own level.
        // Set once the panel shows up: the color picker resets it on opening, and asking for it earlier would already load it.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didUpdateNotification)) {
            guard let panel = $0.object as? NSColorPanel, panel.level != .mainMenu else { return }
            panel.level = .mainMenu
        }
    }
}

private struct ShownAppsPane: View {
    @AppStorage(AppSettings.hiddenAppsKey) private var hiddenApps = ""
    @AppStorage(AppSettings.showsNotificationsKey) private var showsNotifications = AppSettings.showsNotificationsDefault
    @State private var installedApps: [InstalledApp] = []
    @State private var search = ""

    private var foundApps: [InstalledApp] {
        search.isEmpty ? installedApps : installedApps.filter { $0.name.localizedStandardContains(search) }
    }

    var body: some View {
        // Unlike a form, a list only builds the rows in sight.
        List {
            Section {
                row(Text("Notifications"), isOn: $showsNotifications) { Text("Notifications") }
                footnote(Text("When off, notifications are only visible to you, not in the stream."))
            }

            Section {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search apps", text: $search, prompt: Text("Search apps"))
                        .labelsHidden()
                        .textFieldStyle(.plain)
                }
                if foundApps.isEmpty, !installedApps.isEmpty {
                    Text("No apps found")
                        .foregroundStyle(.secondary)
                }
                ForEach(foundApps) { app in
                    row(Text(verbatim: app.name), isOn: isShown(app)) {
                        Label {
                            Text(app.name)
                        } icon: {
                            Image(nsImage: app.icon)
                        }
                    }
                }
                footnote(Text("Windows of apps that are turned off are not visible in the stream. Newly opened apps appear there after a short delay."))
            }
        }
        .listStyle(.inset)
        .environment(\.defaultMinListRowHeight, 32)
        .task { installedApps = await InstalledApp.all() }
    }

    /// A row, because a list cuts off its footers after one line.
    private func footnote(_ text: Text) -> some View {
        text
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .listRowSeparator(.hidden)
    }

    /// In a list, a toggle would neither be a switch nor reach the trailing edge by itself.
    private func row(_ name: Text, isOn: Binding<Bool>, @ViewBuilder label: () -> some View) -> some View {
        HStack {
            label()
                .accessibilityHidden(true)
            Spacer()
            Toggle(isOn: isOn) { name }
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
    }

    private func isShown(_ app: InstalledApp) -> Binding<Bool> {
        Binding {
            !AppSettings.ids(from: hiddenApps).contains(app.id)
        } set: { shown in
            var ids = AppSettings.ids(from: hiddenApps)
            if shown { ids.remove(app.id) } else { ids.insert(app.id) }
            hiddenApps = ids.sorted().joined(separator: ",")
        }
    }
}

private struct ShortcutsPane: View {
    var body: some View {
        Form {
            Section {
                LabeledContent("Select Region") {
                    KeyboardShortcuts.Recorder(for: .sectionSelector)
                }
                LabeledContent("Use or Adjust Last Region") {
                    KeyboardShortcuts.Recorder(for: .lastSection)
                }
                LabeledContent("Draw") {
                    KeyboardShortcuts.Recorder(for: .toggleDrawing)
                }
                LabeledContent("Magnify") {
                    KeyboardShortcuts.Recorder(for: .toggleZoom)
                }
                LabeledContent("Blur Stream") {
                    KeyboardShortcuts.Recorder(for: .toggleBlur)
                }
                LabeledContent("Pin Stream Window") {
                    KeyboardShortcuts.Recorder(for: .togglePin)
                }
                LabeledContent("Stop Stream") {
                    KeyboardShortcuts.Recorder(for: .stopStream)
                }
            } footer: {
                Text("While magnifying, hold ⌃⌥: scrolling changes the magnification, moving the mouse shifts the visible part.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private nonisolated struct InstalledApp: Identifiable {
    let id: String // bundle identifier
    let name: String
    let icon: NSImage

    /// Apps in /Applications, /System/Applications and ~/Applications, without Kirp itself (always hidden).
    /// Runs off the main actor, since loading every bundle and icon takes a moment.
    @concurrent static func all() async -> [InstalledApp] {
        // NSHomeDirectory() would be the sandbox container.
        let userHome = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        var apps: [String: InstalledApp] = [:]
        // Safari lives in a cryptex, /Applications only has a hidden link to it.
        let safari = "/System/Cryptexes/App/System/Applications"
        for directory in ["/Applications", "/System/Applications", safari, userHome + "/Applications"] {
            let enumerator = FileManager.default.enumerator(
                at: URL(filePath: directory),
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            )
            while let url = enumerator?.nextObject() as? URL {
                guard url.pathExtension == "app",
                      let id = Bundle(url: url)?.bundleIdentifier,
                      id != Bundle.main.bundleIdentifier else { continue }
                let icon = NSWorkspace.shared.icon(forFile: url.path)
                icon.size = NSSize(width: 16, height: 16)
                // The Finder can be set to show all file extensions.
                let name = FileManager.default.displayName(atPath: url.path).replacing(/\.app$/, with: "")
                apps[id] = InstalledApp(id: id, name: name, icon: icon)
            }
        }
        return apps.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

#Preview {
    SettingsView()
}

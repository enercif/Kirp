//
//  SettingsView.swift
//  paylas
//

import SwiftUI
import KeyboardShortcuts

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("Allgemein", systemImage: "gearshape") { GeneralPane() }
            Tab("Im Stream ausblenden", systemImage: "eye.slash") { HiddenAppsPane() }
            Tab("Tastenkürzel", systemImage: "keyboard") { ShortcutsPane() }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 420)
    }
}

private struct GeneralPane: View {
    @AppStorage(AppSettings.showsCursorKey) private var showsCursor = AppSettings.showsCursorDefault
    @AppStorage(AppSettings.showsBorderKey) private var showsBorder = AppSettings.showsBorderDefault
    @AppStorage(AppSettings.borderColorKey) private var borderColor = AppSettings.borderColorDefault

    var body: some View {
        Form {
            Section("Aufnahme") {
                Toggle("Mauszeiger im Stream anzeigen", isOn: $showsCursor)
            }

            Section("Markierung") {
                Toggle("Stream-Bereich gestrichelt umranden", isOn: $showsBorder)
                ColorPicker("Farbe der Umrandung", selection: $borderColor, supportsOpacity: false)
                    .disabled(!showsBorder)
            }
        }
    }
}

private struct HiddenAppsPane: View {
    @AppStorage(AppSettings.excludedAppsKey) private var excludedApps = ""
    @State private var installedApps: [InstalledApp] = []

    var body: some View {
        Form {
            Section {
                ForEach(installedApps) { app in
                    Toggle(isOn: isExcluded(app)) {
                        Label {
                            Text(app.name)
                        } icon: {
                            Image(nsImage: app.icon)
                        }
                    }
                }
            } footer: {
                Text("Fenster der ausgewählten Apps sind im Stream nicht sichtbar.")
                    .foregroundStyle(.secondary)
            }
        }
        .task { installedApps = await InstalledApp.all() }
    }

    private func isExcluded(_ app: InstalledApp) -> Binding<Bool> {
        Binding {
            AppSettings.ids(from: excludedApps).contains(app.id)
        } set: { excluded in
            var ids = AppSettings.ids(from: excludedApps)
            if excluded { ids.insert(app.id) } else { ids.remove(app.id) }
            excludedApps = ids.sorted().joined(separator: ",")
        }
    }
}

private struct ShortcutsPane: View {
    var body: some View {
        Form {
            Section {
                LabeledContent("Bereichsauswahl öffnen") {
                    KeyboardShortcuts.Recorder(for: .sectionSelector)
                }
                LabeledContent("Stream unscharf schalten") {
                    KeyboardShortcuts.Recorder(for: .toggleBlur)
                }
            }
        }
    }
}

private nonisolated struct InstalledApp: Identifiable {
    let id: String // bundle identifier
    let name: String
    let icon: NSImage

    /// Apps in /Applications and /System/Applications, without Paylas itself (always hidden).
    /// Runs off the main actor, since loading every bundle and icon takes a moment.
    @concurrent static func all() async -> [InstalledApp] {
        var apps: [String: InstalledApp] = [:]
        for directory in ["/Applications", "/System/Applications"] {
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
                apps[id] = InstalledApp(id: id, name: FileManager.default.displayName(atPath: url.path), icon: icon)
            }
        }
        return apps.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

#Preview {
    SettingsView()
}

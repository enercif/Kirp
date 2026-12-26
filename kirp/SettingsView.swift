//
//  SettingsView.swift
//  kirp
//

import SwiftUI
import KeyboardShortcuts

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("Allgemein", systemImage: "gearshape") { GeneralPane() }
            Tab("Im Stream anzeigen", systemImage: "eye") { ShownAppsPane() }
            Tab("Tastenkürzel", systemImage: "keyboard") { ShortcutsPane() }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 420)
    }
}

private struct GeneralPane: View {
    @AppStorage(AppSettings.showsCursorKey) private var showsCursor = AppSettings.showsCursorDefault
    @AppStorage(AppSettings.pinsWindowKey) private var pinsWindow = AppSettings.pinsWindowDefault
    @AppStorage(AppSettings.showsBorderKey) private var showsBorder = AppSettings.showsBorderDefault
    @AppStorage(AppSettings.borderColorKey) private var borderColor = AppSettings.borderColorDefault

    var body: some View {
        Form {
            Section("Aufnahme") {
                Toggle("Mauszeiger im Stream anzeigen", isOn: $showsCursor)
            }

            Section {
                Toggle("Stream-Fenster anpinnen", isOn: $pinsWindow)
            } header: {
                Text("Stream-Fenster")
            } footer: {
                Text("Neue Streams starten dann mit dem Fenster im Vordergrund. Für den laufenden Stream gilt der Pin in der Leiste.")
                    .foregroundStyle(.secondary)
            }

            Section("Markierung") {
                Toggle("Stream-Bereich gestrichelt umranden", isOn: $showsBorder)
                ColorPicker("Farbe der Umrandung", selection: $borderColor, supportsOpacity: false)
                    .disabled(!showsBorder)
            }
        }
        // The settings window floats at level 19, above the color panel's own level.
        .onAppear { NSColorPanel.shared.level = .mainMenu }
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
        Form {
            Section {
                Toggle("Mitteilungen", isOn: $showsNotifications)
            } footer: {
                Text("Ausgeschaltet sind Mitteilungen nur für dich sichtbar, nicht im Stream.")
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Apps suchen", text: $search, prompt: Text("Apps suchen"))
                        .labelsHidden()
                        .multilineTextAlignment(.leading)
                }
                if foundApps.isEmpty, !installedApps.isEmpty {
                    Text("Keine App gefunden")
                        .foregroundStyle(.secondary)
                }
                ForEach(foundApps) { app in
                    Toggle(isOn: isShown(app)) {
                        Label {
                            Text(app.name)
                        } icon: {
                            Image(nsImage: app.icon)
                        }
                    }
                }
            } footer: {
                Text("Fenster ausgeschalteter Apps sind im Stream nicht sichtbar. Neu geöffnete Apps erscheinen dort mit kurzer Verzögerung.")
                    .foregroundStyle(.secondary)
            }
        }
        .task { installedApps = await InstalledApp.all() }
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
                LabeledContent("Bereichsauswahl öffnen") {
                    KeyboardShortcuts.Recorder(for: .sectionSelector)
                }
                LabeledContent("Letzten Bereich verwenden / anpassen") {
                    KeyboardShortcuts.Recorder(for: .lastSection)
                }
                LabeledContent("Zeichnen") {
                    KeyboardShortcuts.Recorder(for: .toggleDrawing)
                }
                LabeledContent("Lupe") {
                    KeyboardShortcuts.Recorder(for: .toggleZoom)
                }
                LabeledContent("Stream unscharf schalten") {
                    KeyboardShortcuts.Recorder(for: .toggleBlur)
                }
                LabeledContent("Stream-Fenster anpinnen") {
                    KeyboardShortcuts.Recorder(for: .togglePin)
                }
            } footer: {
                Text("Bei aktiver Lupe ⌃⌥ halten: Scrollen ändert die Vergrößerung, Bewegen der Maus verschiebt den Ausschnitt.")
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

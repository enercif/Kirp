//
//  AppSettings.swift
//  kirp
//

import AppKit
import SwiftUI
import KeyboardShortcuts

enum AppSettings {
    private static let finishedOnboardingKey = "kirp.finishedOnboarding"
    private static let askedForAccessKey = "kirp.askedForAccess"

    static var finishedOnboarding: Bool {
        get { UserDefaults.standard.bool(forKey: finishedOnboardingKey) }
        set { UserDefaults.standard.set(newValue, forKey: finishedOnboardingKey) }
    }

    /// Whether macOS has already shown its own question for the screen recording permission.
    static var askedForAccess: Bool {
        get { UserDefaults.standard.bool(forKey: askedForAccessKey) }
        set { UserDefaults.standard.set(newValue, forKey: askedForAccessKey) }
    }

    static let showsCursorKey = "kirp.showsCursor"
    static let showsCursorDefault = true

    static let showsNotificationsKey = "kirp.showsNotifications"
    static let showsNotificationsDefault = false

    static var showsNotifications: Bool {
        UserDefaults.standard.object(forKey: showsNotificationsKey) as? Bool ?? showsNotificationsDefault
    }

    static let pinsWindowKey = "kirp.pinsWindow"
    static let pinsWindowDefault = false

    /// Whether new streams start pinned.
    static var pinsWindow: Bool {
        UserDefaults.standard.object(forKey: pinsWindowKey) as? Bool ?? pinsWindowDefault
    }

    static let showsBorderKey = "kirp.showsBorder"
    static let showsBorderDefault = true

    static let borderColorKey = "kirp.borderColor"
    static let borderColorDefault = Color.blue

    static var currentBorderColor: Color {
        UserDefaults.standard.string(forKey: borderColorKey).flatMap(Color.init(rawValue:)) ?? borderColorDefault
    }

    /// Comma-separated bundle identifiers of the apps switched off in the settings. Storing
    /// these, not the shown ones, is what makes every app visible by default.
    static let hiddenAppsKey = "kirp.excludedApps"

    static var hiddenAppIDs: Set<String> {
        ids(from: UserDefaults.standard.string(forKey: hiddenAppsKey) ?? "")
    }

    private static let lastSectionsKey = "kirp.lastSections"

    /// The last confirmed section of each display, as display UUID and rect string.
    static var lastSections: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: lastSectionsKey) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: lastSectionsKey) }
    }

    private static let penSettingsKey = "kirp.penSettings"

    static var penSettings: PenSettings {
        get { decoded(penSettingsKey) ?? PenSettings() }
        set { encode(newValue, penSettingsKey) }
    }

    private static let zoomSettingsKey = "kirp.zoomSettings"

    static var zoomSettings: ZoomSettings {
        get { decoded(zoomSettingsKey) ?? ZoomSettings() }
        set { encode(newValue, zoomSettingsKey) }
    }

    private static let islandPlacementKey = "kirp.islandPlacement"
    private static let toolbarPlacementKey = "kirp.toolbarPlacement"

    static var islandPlacement: BarPlacement {
        get { decoded(islandPlacementKey) ?? BarPlacement(corner: .topLeft) }
        set { encode(newValue, islandPlacementKey) }
    }

    static var toolbarPlacement: BarPlacement {
        get { decoded(toolbarPlacementKey) ?? BarPlacement(corner: .bottomLeft) }
        set { encode(newValue, toolbarPlacementKey) }
    }

    private static func decoded<Value: Decodable>(_ key: String) -> Value? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private static func encode(_ value: some Encodable, _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
    }

    static func ids(from rawValue: String) -> Set<String> {
        Set(rawValue.split(separator: ",").map(String.init))
    }
}

/// Lets @AppStorage persist a Color as "r,g,b,a" (sRGB).
extension Color: @retroactive RawRepresentable {
    nonisolated public init?(rawValue: String) {
        let components = rawValue.split(separator: ",").compactMap { Double($0) }
        guard components.count == 4 else { return nil }
        self.init(.sRGB, red: components[0], green: components[1], blue: components[2], opacity: components[3])
    }

    nonisolated public var rawValue: String {
        guard let color = NSColor(self).usingColorSpace(.sRGB) else { return "" }
        return "\(color.redComponent),\(color.greenComponent),\(color.blueComponent),\(color.alphaComponent)"
    }
}

extension KeyboardShortcuts.Name {
    static let sectionSelector = Self("sectionSelector", initial: .init(.s, modifiers: [.control, .option]))
    static let lastSection = Self("lastSection", initial: .init(.s, modifiers: [.control, .option, .shift]))
    static let toggleDrawing = Self("toggleDrawing", initial: .init(.d, modifiers: [.control, .option]))
    static let toggleZoom = Self("toggleZoom", initial: .init(.m, modifiers: [.control, .option]))
    static let toggleBlur = Self("toggleBlur", initial: .init(.b, modifiers: [.control, .option]))
    static let togglePin = Self("togglePin", initial: .init(.p, modifiers: [.control, .option]))
    static let stopStream = Self("stopStream", initial: .init(.x, modifiers: [.control, .option]))
}

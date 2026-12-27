//
//  Onboarding.swift
//  kirp
//
//  The window shown on the first launch, and again whenever the permission to
//  record the screen is missing: nothing can be selected without it.
//

import AppKit
import KeyboardShortcuts
import SwiftUI

final class Onboarding: NSObject, NSWindowDelegate {
    /// Called when the user wants to go on to selecting a section.
    var onSelectSection: (() -> Void)?
    private var window: NSWindow?

    static var hasAccess: Bool { CGPreflightScreenCaptureAccess() }

    func showIfNeeded() {
        if !AppSettings.finishedOnboarding || !Self.hasAccess { show() }
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        // Menu bar apps are not active by default, so the window would open behind others.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func makeWindow() -> NSWindow {
        let view = OnboardingView { [unowned self] in
            self.window?.close()
            self.onSelectSection?()
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = String(localized: "Welcome to Kirp")
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    func windowWillClose(_ notification: Notification) {
        // Closed without the permission, it comes back on the next launch or selection.
        if Self.hasAccess { AppSettings.finishedOnboarding = true }
        window = nil
    }
}

struct OnboardingView: View {
    @State var hasAccess = Onboarding.hasAccess
    let onSelectSection: () -> Void

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 88, height: 88)
                    .accessibilityHidden(true)
                Text("Welcome to Kirp")
                    .font(.largeTitle.bold())
            }

            VStack(alignment: .leading, spacing: 22) {
                row(
                    Image(systemName: "rectangle.dashed"), "Share just a part",
                    "Kirp mirrors a region of your screen live into a window. You pick that window when sharing your screen."
                )
                VStack(alignment: .leading, spacing: 10) {
                    row(
                        Image(systemName: hasAccess ? "checkmark.circle.fill" : "record.circle"),
                        hasAccess ? "Screen recording is allowed" : "Allow screen recording",
                        hasAccess
                            ? "Kirp itself doesn’t store or send anything."
                            : "Kirp can’t see the region without it. Kirp itself doesn’t store or send anything. Kirp has to restart afterwards, macOS offers to do that.",
                        tint: hasAccess ? .green : .accentColor
                    )
                    if !hasAccess {
                        Button("Allow…", action: requestAccess)
                            .padding(.leading, Self.iconWidth + Self.iconGap)
                    }
                }
                row(
                    Image("MenuBarIconOff"), "Kirp lives in the menu bar",
                    menuBarHint
                )
            }

            Button(action: onSelectSection) {
                Text(AppSettings.finishedOnboarding ? "Select Region" : "Select First Region")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.extraLarge)
            .keyboardShortcut(.defaultAction)
            .disabled(!hasAccess)
        }
        .padding(EdgeInsets(top: 40, leading: 40, bottom: 32, trailing: 40))
        .frame(width: 460)
        .fixedSize()
        .task {
            // macOS doesn't tell when the permission changes.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                hasAccess = Onboarding.hasAccess
            }
        }
    }

    private static let iconWidth: CGFloat = 32
    private static let iconGap: CGFloat = 14

    private var menuBarHint: LocalizedStringKey {
        guard let shortcut = KeyboardShortcuts.getShortcut(for: .sectionSelector) else {
            return "Click this icon at the top right, then “Select Region”."
        }
        return "Click this icon at the top right, then “Select Region”, or press \(shortcut.description)."
    }

    private func row(_ icon: Image, _ title: LocalizedStringKey, _ text: LocalizedStringKey, tint: Color = .accentColor) -> some View {
        HStack(alignment: .top, spacing: Self.iconGap) {
            icon
                .font(.system(size: 24))
                .foregroundStyle(tint)
                .frame(width: Self.iconWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func requestAccess() {
        // macOS asks only once and doesn't tell whether it did. After that only the settings help.
        CGRequestScreenCaptureAccess()
        if AppSettings.askedForAccess,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        AppSettings.askedForAccess = true
    }
}

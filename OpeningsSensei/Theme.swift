//
//  Theme.swift
//  OpeningsSensei
//
//  Central "Ink & Gold (Zen)" visual theme: warm cream surfaces, ink-navy text,
//  gold accents, serif headings. Provides colors, fonts, a primary button style,
//  and a screen-background modifier used across the app.
//

import SwiftUI
import UIKit

extension Color {
    init(hex: UInt) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

enum Theme {
    // Surfaces & text
    static let cream    = Color(hex: 0xF4EFE3)   // app background
    static let surface  = Color(hex: 0xFCFAF4)   // cards / rows
    static let ink      = Color(hex: 0x1B2433)   // primary text, dark buttons
    static let muted    = Color(hex: 0x6B6253)   // secondary text
    static let gold     = Color(hex: 0xC8A24A)   // accent
    static let goldDeep = Color(hex: 0x8A6E2E)   // readable accent / tint
    static let hairline = Color(hex: 0xE4D9BE)   // borders

    // Board squares (re-themed to match)
    static let boardLight = Color(hex: 0xEFE6CD)
    static let boardDark  = Color(hex: 0xC2A15C)

    static func serif(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    /// Configure UIKit-backed chrome (nav bars) to match the theme.
    static func applyAppearance() {
        let inkColor = UIColor(ink)
        func serifFont(_ size: CGFloat, weight: UIFont.Weight) -> UIFont {
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            if let d = base.fontDescriptor.withDesign(.serif) {
                return UIFont(descriptor: d, size: size)
            }
            return base
        }

        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(cream)
        appearance.shadowColor = .clear
        appearance.titleTextAttributes = [
            .foregroundColor: inkColor,
            .font: serifFont(17, weight: .semibold)
        ]
        appearance.largeTitleTextAttributes = [
            .foregroundColor: inkColor,
            .font: serifFont(32, weight: .bold)
        ]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
        UINavigationBar.appearance().tintColor = UIColor(goldDeep)
    }
}

// MARK: - Primary button style (ink-filled CTA)

struct ZenPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.serif(16, .semibold))
            .foregroundStyle(Theme.cream)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
    }
}

// MARK: - Screen background

private struct ZenScreen: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(Theme.cream.ignoresSafeArea())
    }
}

extension View {
    /// Cream page background; hides the default grouped-list backdrop.
    func zenScreen() -> some View { modifier(ZenScreen()) }
}

//
//  AppTheme.swift
//  StreamTestStudy
//
//  Created by a.titov on 17.08.2026.
//

import UIKit

enum AppTheme {
    static let background = UIColor(red: 0.035, green: 0.043, blue: 0.067, alpha: 1)
    static let surface = UIColor(red: 0.075, green: 0.086, blue: 0.122, alpha: 0.96)
    static let elevatedSurface = UIColor(red: 0.105, green: 0.118, blue: 0.16, alpha: 1)
    static let accent = UIColor(red: 0.49, green: 0.33, blue: 0.98, alpha: 1)
    static let live = UIColor(red: 0.98, green: 0.22, blue: 0.32, alpha: 1)
    static let success = UIColor(red: 0.22, green: 0.82, blue: 0.55, alpha: 1)
    static let warning = UIColor(red: 1, green: 0.69, blue: 0.22, alpha: 1)
    static let secondaryText = UIColor.white.withAlphaComponent(0.64)
    static let separator = UIColor.white.withAlphaComponent(0.09)

    @MainActor
    static func configureAppearance() {
        let navigation = UINavigationBarAppearance()
        navigation.configureWithOpaqueBackground()
        navigation.backgroundColor = background
        navigation.titleTextAttributes = [.foregroundColor: UIColor.white]
        navigation.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        UINavigationBar.appearance().standardAppearance = navigation
        UINavigationBar.appearance().scrollEdgeAppearance = navigation
        UINavigationBar.appearance().compactAppearance = navigation
        UINavigationBar.appearance().tintColor = .white
    }
}

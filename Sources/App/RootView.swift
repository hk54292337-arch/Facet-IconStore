// SPDX-License-Identifier: GPL-3.0-only
//
//  RootView.swift
//  Facet root: Tools / Backups / About tabs, first-run welcome.
//

import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("Facet.acceptedWelcome.v2") private var acceptedWelcome = false
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { WorkshopView(selectedTab: $tab) }
                .tabItem { Label("工坊", systemImage: "square.grid.2x2.fill") }
                .tag(0)
            NavigationStack { IconPacksTabView(selectedTab: $tab) }
                .tabItem { Label("图标包", systemImage: "square.stack.3d.up.fill") }
                .tag(1)
            NavigationStack { StoreTabView() }
                .tabItem { Label("商店", systemImage: "bag.fill") }
                .tag(2)
            NavigationStack { ConverterTabView() }
                .tabItem { Label("转换器", systemImage: "arrow.triangle.2.circlepath") }
                .tag(3)
        }
        .tint(WorkshopPalette.accentBlue)
        .task { await model.bootstrap() }
        .sheet(isPresented: Binding(get: { !acceptedWelcome }, set: { _ in })) {
            WelcomeView { acceptedWelcome = true }
        }
        .fullScreenCover(isPresented: $model.isRespringing) {
            NeoSpringView()
        }
        .onAppear {
            if RespringBridge.consumePending() {
                model.respring()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .facetTriggerRespring)) { _ in
            _ = RespringBridge.consumePending()
            model.respring()
        }
    }
}

/// App icon rendered as a small rounded logo for headers.
struct BrandMark: View {
    var size: CGFloat = 44
    var body: some View {
        Image("AppMark")
            .resizable()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .accessibilityHidden(true)
    }
}

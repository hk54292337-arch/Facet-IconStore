// SPDX-License-Identifier: GPL-3.0-only
//
//  WorkshopView.swift
//  Tab 1: 工坊（实时桌面扫描、一键批量替换、单应用替换、排除 App、还原与设置）
//

import SwiftUI
import UniformTypeIdentifiers
import UIKit

enum WorkshopPalette {
    static let bg = Color(red: 0.96, green: 0.96, blue: 0.95)
    static let card = Color.white
    static let primaryBlack = Color(red: 0.08, green: 0.08, blue: 0.09)
    static let accentBlue = Color(red: 0.14, green: 0.34, blue: 0.90)
    static let accentGreen = Color(red: 0.09, green: 0.48, blue: 0.30)
}

struct WorkshopDots: View {
    var body: some View {
        HStack(spacing: 4) {
            Capsule().fill(Color.pink).frame(width: 10, height: 4)
            Capsule().fill(Color.orange).frame(width: 10, height: 4)
            Capsule().fill(Color.green).frame(width: 10, height: 4)
            Capsule().fill(WorkshopPalette.accentBlue).frame(width: 10, height: 4)
        }
    }
}

struct WorkshopView: View {
    @EnvironmentObject private var iconModel: IconThemeModel
    @EnvironmentObject private var store: IconStoreViewModel
    @EnvironmentObject private var app: AppModel
    @Environment(\.openURL) private var openURL

    @Binding var selectedTab: Int
    @State private var pages: [HomeScreenPage] = []
    @State private var showSingleReplace = false
    @State private var showExcludeApps = false
    @State private var showRestoreSingle = false
    @State private var confirmRestoreAll = false
    @State private var showSettings = false
    @State private var showZipImporter = false
    @State private var savedWallpaperAlert = false

    private var activePack: LocalIconPack? { store.activePack }

    private var effectiveAppsCount: Int {
        iconModel.homeApps.filter { !store.excludedBundleIDs.contains($0.bundleID) }.count
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                headerRow
                announcementCards
                currentPackCard
                actionListCard
                myPacksSection
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .background(WorkshopPalette.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .task {
            await refreshDesktop()
            await store.refreshAll()
        }
        .refreshable {
            await refreshDesktop()
            await store.refreshAll()
        }
        .sheet(isPresented: $showSingleReplace) {
            SingleIconReplaceSheet(pages: pages)
        }
        .sheet(isPresented: $showExcludeApps) {
            ExcludeAppsSheet(pages: pages)
        }
        .sheet(isPresented: $showRestoreSingle) {
            RestoreSingleAppSheet()
        }
        .sheet(isPresented: $showSettings) {
            WorkshopSettingsSheet()
        }
        .fileImporter(isPresented: $showZipImporter, allowedContentTypes: [.zip], allowsMultipleSelection: false) { result in
            guard let url = try? result.get().first else { return }
            Task { await store.importLocalZip(from: url) }
        }
        .alert("确定还原桌面？", isPresented: $confirmRestoreAll) {
            Button("还原全部与原布局", role: .destructive) {
                Task { await iconModel.restoreAll(originalLayout: true) }
            }
            Button("仅移除自定义图标", role: .destructive) {
                Task { await iconModel.restoreAll(originalLayout: false) }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("已替换 \(iconModel.records.count) 枚图标，可以选择恢复到最初备份布局或保留当前页面顺序。")
        }
        .alert("壁纸已保存到相册", isPresented: $savedWallpaperAlert) {
            Button("好") {}
        }
        .overlay {
            if let msg = store.busyMessage ?? (iconModel.busy ? iconModel.busyTitle : nil) {
                BusyOverlay(title: msg, log: iconModel.log)
            }
        }
        .alert("提示", isPresented: Binding(
            get: { store.toastMessage != nil },
            set: { if !$0 { store.toastMessage = nil } }
        )) {
            Button("好") { store.toastMessage = nil }
        } message: {
            Text(store.toastMessage ?? "")
        }
        .alert(Brand.name, isPresented: Binding(
            get: { iconModel.alertMessage != nil },
            set: { if !$0 { iconModel.alertMessage = nil; iconModel.offerRespring = false } }
        )) {
            if iconModel.offerRespring {
                Button("立即刷新桌面") {
                    iconModel.alertMessage = nil
                    iconModel.offerRespring = false
                    app.respring()
                }
                Button("稍后", role: .cancel) {
                    iconModel.alertMessage = nil
                    iconModel.offerRespring = false
                }
            } else {
                Button("确定") { iconModel.alertMessage = nil }
            }
        } message: {
            Text(iconModel.alertMessage ?? "")
        }
    }

    // MARK: - Subviews

    private var headerRow: some View {
        HStack {
            Text("工坊")
                .font(.system(size: 32, weight: .bold))
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(WorkshopPalette.accentBlue)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(WorkshopPalette.card))
                    .shadow(color: .black.opacity(0.05), radius: 6, y: 2)
            }
        }
        .padding(.top, 8)
    }

    private var announcementCards: some View {
        VStack(spacing: 10) {
            if !store.config.announceText.isEmpty {
                Button {
                    if let url = URL(string: store.config.announceUrl), !store.config.announceUrl.isEmpty {
                        openURL(url)
                    }
                } label: {
                    infoBannerRow(icon: "megaphone.fill",
                                  title: store.config.announceTitle,
                                  subtitle: store.config.announceText)
                }
                .buttonStyle(.plain)
            }
            if !store.config.feedbackText.isEmpty {
                Button {
                    if let url = URL(string: store.config.feedbackUrl), !store.config.feedbackUrl.isEmpty {
                        openURL(url)
                    }
                } label: {
                    infoBannerRow(icon: "person.2.fill",
                                  title: store.config.feedbackTitle,
                                  subtitle: store.config.feedbackText)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func infoBannerRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(WorkshopPalette.accentBlue.opacity(0.12))
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: icon)
                        .foregroundStyle(WorkshopPalette.accentBlue)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(WorkshopPalette.card))
    }

    private var currentPackCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                WorkshopDots()
                Text("当前图标包").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if !iconModel.records.isEmpty {
                    Label("已替换 \(iconModel.records.count) 枚", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(WorkshopPalette.accentGreen)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(WorkshopPalette.accentGreen.opacity(0.12)))
                }
            }

            if let pack = activePack {
                HStack(alignment: .firstTextBaseline) {
                    Text(pack.name).font(.title2.weight(.bold))
                    Spacer()
                    Text("v\(pack.version)").font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                Text("\(pack.author) · \(pack.iconCount) 枚图标")
                    .font(.caption).foregroundStyle(.secondary)

                if pack.hasWallpaper {
                    Button {
                        Task { await downloadWallpaper(for: pack) }
                    } label: {
                        Label("下载配套壁纸", systemImage: "photo.badge.arrow.down")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WorkshopPalette.accentBlue))
                    }
                }

                if !pack.previewPNGs.isEmpty {
                    HStack(spacing: 10) {
                        ForEach(Array(pack.previewPNGs.prefix(4).enumerated()), id: \.offset) { _, data in
                            IconThumb(data: data)
                        }
                    }
                }
            } else {
                Text("尚未选择图标包").font(.title3.weight(.semibold))
                Text("请从下方导入本地图标包，或前往「商店」兑换解锁。").font(.caption).foregroundStyle(.secondary)
            }

            HStack {
                statBlock(value: "\(iconModel.homeApps.count)", label: "桌面应用", color: .primary)
                Spacer()
                statBlock(value: activePack?.isStorePack == true ? "核对后" : "\(effectiveAppsCount)",
                          label: "可匹配", color: WorkshopPalette.accentBlue)
                Spacer()
                statBlock(value: "\(iconModel.records.count)", label: "已替换", color: WorkshopPalette.accentGreen)
            }
            .padding(.top, 4)

            Button {
                Task { await applyActivePack() }
            } label: {
                Label(activePack?.isStorePack == true ? "替换桌面图标 · 联网核对后匹配" : "替换桌面图标 · 一键匹配应用",
                      systemImage: "hand.tap")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(WorkshopPalette.primaryBlack))
            }
            .disabled(activePack == nil || iconModel.busy || store.busyMessage != nil)

            Text("商店包需要联网核对权益后才能替换；离线时本地导入的包不受影响，已换到桌面的图标也不受影响。")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(WorkshopPalette.card))
    }

    private func statBlock(value: String, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.bold)).foregroundStyle(color)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var actionListCard: some View {
        VStack(spacing: 0) {
            actionRow(icon: "hand.tap", title: "替换单个图标", subtitle: "为某个应用单独挑一枚") {
                showSingleReplace = true
            }
            Divider().padding(.leading, 56)
            actionRow(icon: "nosign", title: "排除 App",
                      subtitle: store.excludedBundleIDs.isEmpty ? "不参与单独替换和桌面批量替换" : "已排除 \(store.excludedBundleIDs.count) 个应用") {
                showExcludeApps = true
            }
            Divider().padding(.leading, 56)
            actionRow(icon: "arrow.uturn.left.circle", title: "还原单个 App",
                      subtitle: "已替换 \(iconModel.records.count) 枚 · 选择单个还原") {
                showRestoreSingle = true
            }
            Divider().padding(.leading, 56)
            actionRow(icon: "arrow.uturn.backward", title: "还原桌面",
                      subtitle: "已替换 \(iconModel.records.count) 枚 · 按当前布局还原") {
                confirmRestoreAll = true
            }
        }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WorkshopPalette.card))
    }

    private func actionRow(icon: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemFill))
                    .frame(width: 36, height: 36)
                    .overlay(Image(systemName: icon).foregroundStyle(.primary))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
    }

    private var myPacksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("我的图标包").font(.headline.weight(.bold))
                    Text("点按切换当前图标包").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("全部") { selectedTab = 1 }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(WorkshopPalette.accentBlue)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(store.localPacks) { pack in
                        let selected = pack.id == activePack?.id
                        Button {
                            store.selectPack(pack.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                LazyVGrid(columns: [GridItem(.fixed(44)), GridItem(.fixed(44))], spacing: 6) {
                                    ForEach(0..<4, id: \.self) { idx in
                                        if idx < pack.previewPNGs.count {
                                            IconThumb(data: pack.previewPNGs[idx])
                                        } else {
                                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                .fill(Color(uiColor: .secondarySystemFill))
                                                .frame(width: 44, height: 44)
                                        }
                                    }
                                }
                                Text(pack.name).font(.caption.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                                Text("\(pack.iconCount) 枚 · \(pack.isStorePack ? "商店图标包" : "本地图标包")")
                                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .padding(12)
                            .frame(width: 144, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(WorkshopPalette.card))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(selected ? WorkshopPalette.accentBlue : Color.clear, lineWidth: 1.8)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        showZipImporter = true
                    } label: {
                        VStack(spacing: 8) {
                            Image(systemName: "plus")
                                .font(.title2.weight(.medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 44, height: 44)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(uiColor: .secondarySystemFill)))
                            Text("导入图标包").font(.caption.weight(.semibold)).foregroundStyle(.primary)
                            Text("APK · ZIP · 图片").font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(width: 144, height: 158)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color.secondary.opacity(0.25), style: StrokeStyle(lineWidth: 1.2, dash: [5]))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Actions

    private func refreshDesktop() async {
        await iconModel.refreshApps()
        let scanned = await Task.detached(priority: .userInitiated) {
            (try? IconThemeStore.shared.scanHomeScreenPages()) ?? []
        }.value
        pages = scanned
    }

    private func applyActivePack() async {
        guard let pack = activePack else { return }
        do {
            let (icons, _) = try await store.loadIconsForApply(pack: pack)
            let homeIDs = Set(iconModel.homeApps.map(\.bundleID))
            let matched = icons.filter {
                homeIDs.contains($0.id) && !store.excludedBundleIDs.contains($0.id)
            }
            guard !matched.isEmpty else {
                store.toastMessage = "当前图标包与桌面应用没有可匹配的图标"
                return
            }
            await iconModel.applyBatch(matched, hideOriginal: true)
        } catch {
            store.toastMessage = error.localizedDescription
        }
    }

    private func downloadWallpaper(for pack: LocalIconPack) async {
        do {
            let (_, wp) = try await store.loadIconsForApply(pack: pack)
            if let wp {
                UIImageWriteToSavedPhotosAlbum(wp, nil, nil, nil)
                savedWallpaperAlert = true
            } else {
                store.toastMessage = "该图标包没有配套壁纸"
            }
        } catch {
            store.toastMessage = error.localizedDescription
        }
    }
}

// MARK: - 替换单个图标 Sheet + 选择 App 分页列表

private struct SingleIconReplaceSheet: View {
    let pages: [HomeScreenPage]
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var iconModel: IconThemeModel
    @EnvironmentObject private var store: IconStoreViewModel

    @State private var query = ""
    @State private var selectedApps: [HomeScreenApp] = []
    @State private var showPicker = false

    private var filteredSelected: [HomeScreenApp] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return selectedApps }
        return selectedApps.filter {
            $0.displayName.localizedCaseInsensitiveContains(q) || $0.bundleID.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                HStack {
                    Button("关闭") { dismiss() }
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(Capsule().fill(WorkshopPalette.card))
                    Spacer()
                    Text("替换单个图标").font(.headline)
                    Spacer()
                    Color.clear.frame(width: 56, height: 1)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索应用名称或 Bundle ID", text: $query)
                }
                .padding(11)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WorkshopPalette.card))
                .padding(.horizontal, 16)

                ScrollView {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 12) {
                            WorkshopDots()
                            HStack {
                                Text(store.activePack?.name ?? "未选择图标包").font(.title3.weight(.bold))
                                Spacer()
                                Text("\(store.activePack?.iconCount ?? 0) 枚").font(.caption).foregroundStyle(.secondary)
                            }
                            HStack {
                                VStack(alignment: .leading) {
                                    Text("\(iconModel.homeApps.count)").font(.headline)
                                    Text("桌面应用").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .leading) {
                                    Text("\(selectedApps.count)").font(.headline).foregroundStyle(WorkshopPalette.accentBlue)
                                    Text("已勾选").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .leading) {
                                    Text("\(iconModel.records.count)").font(.headline).foregroundStyle(WorkshopPalette.accentGreen)
                                    Text("已替换").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Button {
                                showPicker = true
                            } label: {
                                Label("选择要替换的 App", systemImage: "slider.horizontal.3")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WorkshopPalette.primaryBlack))
                            }
                        }
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WorkshopPalette.card))

                        if filteredSelected.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "checklist")
                                    .font(.title2).foregroundStyle(.secondary)
                                    .frame(width: 48, height: 48)
                                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(uiColor: .secondarySystemFill)))
                                Text("还没有选择要替换的 App").font(.headline)
                                Text("点上方「选择要替换的 App」，在页面里勾选桌面应用并点「选好了」，列表里只显示已勾选的 App。")
                                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            }
                            .padding(24)
                            .frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WorkshopPalette.card))
                        } else {
                            VStack(spacing: 0) {
                                ForEach(filteredSelected) { item in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.displayName).font(.subheadline.weight(.medium))
                                            Text(item.bundleID).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Button("移除") {
                                            selectedApps.removeAll { $0.bundleID == item.bundleID }
                                        }
                                        .font(.caption).foregroundStyle(.red)
                                    }
                                    .padding(14)
                                    Divider()
                                }
                            }
                            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WorkshopPalette.card))
                        }
                    }
                    .padding(.horizontal, 16)
                }

                VStack(spacing: 6) {
                    Button {
                        Task { await applySelected() }
                    } label: {
                        Label("生效", systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(WorkshopPalette.primaryBlack))
                    }
                    .disabled(selectedApps.isEmpty || store.activePack == nil)
                    Text("先勾选应用，再点「生效」执行替换并刷新桌面")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .background(WorkshopPalette.bg.ignoresSafeArea())
            .sheet(isPresented: $showPicker) {
                PageAppPickerSheet(pages: pages, initial: Set(selectedApps.map(\.bundleID))) { picked in
                    selectedApps = picked
                }
            }
        }
    }

    private func applySelected() async {
        guard let pack = store.activePack else { return }
        do {
            let (icons, _) = try await store.loadIconsForApply(pack: pack)
            let wanted = Set(selectedApps.map(\.bundleID))
            let matched = icons.filter { wanted.contains($0.id) }
            guard !matched.isEmpty else {
                store.toastMessage = "当前图标包里没有找到所选应用的图标"
                return
            }
            dismiss()
            await iconModel.applyBatch(matched, hideOriginal: true)
        } catch {
            store.toastMessage = error.localizedDescription
        }
    }
}

private struct PageAppPickerSheet: View {
    let pages: [HomeScreenPage]
    let initial: Set<String>
    let onDone: ([HomeScreenApp]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selected: Set<String> = []

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(WorkshopPalette.card))
                }
                Spacer()
                Text("选择要替换的 App").font(.headline)
                Spacer()
                Color.clear.frame(width: 34, height: 1)
            }
            .padding(.horizontal, 16).padding(.top, 10)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索应用名称或 Bundle ID", text: $query)
            }
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WorkshopPalette.card))
            .padding(.horizontal, 16)

            HStack {
                Text("已选 \(selected.count) 个 App").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("全选") {
                    selected = Set(pages.flatMap(\.apps).map(\.bundleID))
                }.font(.caption).foregroundStyle(WorkshopPalette.accentBlue)
                Button("全不选") {
                    selected.removeAll()
                }.font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(pages) { page in
                        let apps = filter(page.apps)
                        if !apps.isEmpty {
                            HStack {
                                Text("\(page.title)  \(apps.count) 个").font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Button("全选本组") {
                                    for a in apps { selected.insert(a.bundleID) }
                                }.font(.caption).foregroundStyle(WorkshopPalette.accentBlue)
                            }
                            .padding(.horizontal, 4)

                            VStack(spacing: 0) {
                                ForEach(apps) { app in
                                    Button {
                                        if selected.contains(app.bundleID) {
                                            selected.remove(app.bundleID)
                                        } else {
                                            selected.insert(app.bundleID)
                                        }
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: selected.contains(app.bundleID) ? "checkmark.circle.fill" : "circle")
                                                .font(.title3)
                                                .foregroundStyle(selected.contains(app.bundleID) ? WorkshopPalette.accentBlue : .secondary)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(app.displayName).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                                                Text(app.bundleID).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                        }
                                        .padding(12)
                                    }
                                    .buttonStyle(.plain)
                                    Divider()
                                }
                            }
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(WorkshopPalette.card))
                        }
                    }
                }
                .padding(.horizontal, 16)
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("已选 \(selected.count) 个 App").font(.subheadline.weight(.semibold))
                    Text("点「选好了」后，替换单个图标列表只显示这些 App。").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                Button("选好了") {
                    let all = pages.flatMap(\.apps)
                    onDone(all.filter { selected.contains($0.bundleID) })
                    dismiss()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 22).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WorkshopPalette.primaryBlack))
            }
            .padding(16)
            .background(WorkshopPalette.card)
        }
        .background(WorkshopPalette.bg.ignoresSafeArea())
        .onAppear { selected = initial }
    }

    private func filter(_ apps: [HomeScreenApp]) -> [HomeScreenApp] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return apps }
        return apps.filter {
            $0.displayName.localizedCaseInsensitiveContains(q) || $0.bundleID.localizedCaseInsensitiveContains(q)
        }
    }
}

// MARK: - 排除 App / 还原单个 App / 设置

private struct ExcludeAppsSheet: View {
    let pages: [HomeScreenPage]
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: IconStoreViewModel

    var body: some View {
        NavigationStack {
            List {
                ForEach(pages) { page in
                    Section(page.title) {
                        ForEach(page.apps) { app in
                            Button {
                                store.toggleExcluded(app.bundleID)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(app.displayName).foregroundStyle(.primary)
                                        Text(app.bundleID).font(.caption.monospaced()).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if store.excludedBundleIDs.contains(app.bundleID) {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.red)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("排除 App")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
    }
}

private struct RestoreSingleAppSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var iconModel: IconThemeModel

    var body: some View {
        NavigationStack {
            List {
                if iconModel.records.isEmpty {
                    Text("暂无已替换的图标").foregroundStyle(.secondary)
                } else {
                    ForEach(iconModel.records) { rec in
                        HStack(spacing: 12) {
                            IconThumb(data: IconThemeStore.shared.thumbnailData(for: rec))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rec.title).font(.body.weight(.medium))
                                Text(rec.bundleID).font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("还原", role: .destructive) {
                                Task { await iconModel.restore(rec) }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            }
            .navigationTitle("还原单个 App")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
    }
}

private struct WorkshopSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: IconStoreViewModel
    @State private var serverURL = StoreConfig.baseURL

    var body: some View {
        NavigationStack {
            Form {
                Section("云端商店服务器") {
                    TextField("https://你的域名", text: $serverURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.subheadline.monospaced())
                    Button("保存并刷新商店") {
                        StoreConfig.baseURL = serverURL
                        Task { await store.refreshAll() }
                        dismiss()
                    }
                }
                Section("本机设备标识（卡密绑定用）") {
                    Text(DeviceIdentity.current)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
                Section("更多") {
                    NavigationLink("Facet 全部工具") { ToolsView() }
                    NavigationLink("布局备份与恢复") { BackupsView() }
                    NavigationLink("关于与运行日志") { AboutView() }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("关闭") { dismiss() } }
            }
        }
    }
}

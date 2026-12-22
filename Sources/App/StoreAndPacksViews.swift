// SPDX-License-Identifier: GPL-3.0-only
//
//  StoreAndPacksViews.swift
//  Tab 2: 图标包 · Tab 3: 商店（购买跳转/卡密兑换） · Tab 4: 转换器
//

import SwiftUI
import UniformTypeIdentifiers

// MARK: - Tab 2: 图标包

struct IconPacksTabView: View {
    @EnvironmentObject private var store: IconStoreViewModel
    @Binding var selectedTab: Int
    @State private var showImporter = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("图标包").font(.system(size: 32, weight: .bold))
                    Spacer()
                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(WorkshopPalette.accentBlue)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(WorkshopPalette.card))
                    }
                }
                .padding(.top, 8)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        WorkshopDots()
                        Text("图标库").font(.caption).foregroundStyle(.secondary)
                    }
                    Text("装得下你从各处找来的图标。点按卡片切换「使用中」，或者在工坊里一键替换。")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Text("已导入 \(store.localPacks.count) 套").font(.headline.weight(.bold))

                ForEach(store.localPacks) { pack in
                    let isActive = pack.id == store.activePack?.id
                    Button {
                        store.selectPack(pack.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .top, spacing: 12) {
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
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(pack.name).font(.headline).foregroundStyle(.primary).lineLimit(1)
                                        Spacer()
                                        if isActive {
                                            Label("使用中", systemImage: "checkmark")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(WorkshopPalette.accentBlue)
                                                .padding(.horizontal, 10).padding(.vertical, 4)
                                                .background(Capsule().fill(WorkshopPalette.accentBlue.opacity(0.12)))
                                        }
                                    }
                                    Text("\(pack.author) · \(pack.isStorePack ? "商店图标包" : "本地图标包")")
                                        .font(.caption).foregroundStyle(.secondary)
                                    Text("\(pack.iconCount) 枚\(pack.isStorePack ? " · 商店包，替换时联网核对" : "")")
                                        .font(.caption).foregroundStyle(.secondary)
                                    if pack.hasWallpaper {
                                        Label("有配套壁纸", systemImage: "photo")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(WorkshopPalette.accentBlue)
                                            .padding(.horizontal, 8).padding(.vertical, 3)
                                            .background(Capsule().fill(WorkshopPalette.accentBlue.opacity(0.10)))
                                    }
                                }
                            }
                            if !pack.isStorePack {
                                HStack {
                                    Spacer()
                                    Button("删除", role: .destructive) {
                                        store.deleteLocalPack(pack)
                                    }
                                    .font(.caption)
                                }
                            }
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WorkshopPalette.card))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(isActive ? WorkshopPalette.accentBlue : Color.clear, lineWidth: 1.6)
                        )
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    selectedTab = 3
                } label: {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(WorkshopPalette.accentBlue.opacity(0.12))
                            .frame(width: 40, height: 40)
                            .overlay(Image(systemName: "wand.and.stars").foregroundStyle(WorkshopPalette.accentBlue))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("装得下各种图标包").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Text("Android APK、IconBundles 主题、pack.json 和散图，交给转换器自动识别。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(WorkshopPalette.card))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .background(WorkshopPalette.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.zip], allowsMultipleSelection: false) { res in
            guard let url = try? res.get().first else { return }
            Task { await store.importLocalZip(from: url) }
        }
    }
}

// MARK: - Tab 3: 商店

struct StoreTabView: View {
    @EnvironmentObject private var store: IconStoreViewModel
    @Environment(\.openURL) private var openURL
    @State private var redeemTarget: StorePack?
    @State private var showRedeemSheet = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Color.clear.frame(width: 40, height: 1)
                    Spacer()
                    Text("商店").font(.headline.weight(.semibold))
                    Spacer()
                    Button {
                        redeemTarget = nil
                        showRedeemSheet = true
                    } label: {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 20))
                            .foregroundStyle(WorkshopPalette.accentBlue)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(WorkshopPalette.card))
                    }
                }
                .padding(.top, 8)

                if !store.storeEnabled {
                    Text("商店维护中，请稍后再试。")
                        .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 40)
                } else if store.storePacks.isEmpty {
                    VStack(spacing: 10) {
                        Text(store.loadingStore ? "正在加载商店…" : "暂无上架图标包")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Text("服务器：\(StoreConfig.baseURL)")
                            .font(.caption2.monospaced()).foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 40)
                } else {
                    ForEach(store.storePacks) { pack in
                        StorePackCard(
                            pack: pack,
                            owned: store.redeemedPackIDs.contains(pack.id),
                            onBuy: {
                                let link = pack.buyUrl.isEmpty ? store.config.defaultBuyUrl : pack.buyUrl
                                if let url = URL(string: link), !link.isEmpty {
                                    openURL(url)
                                } else {
                                    store.toastMessage = "暂未配置购买链接，请直接点击「兑换」输入卡密"
                                }
                            },
                            onRedeem: {
                                redeemTarget = pack
                                showRedeemSheet = true
                            }
                        )
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .background(WorkshopPalette.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .refreshable { await store.refreshAll() }
        .task {
            if store.storePacks.isEmpty { await store.refreshAll() }
        }
        .sheet(isPresented: $showRedeemSheet) {
            RedeemCodeSheet(pack: redeemTarget)
        }
    }
}

private struct StorePackCard: View {
    let pack: StorePack
    let owned: Bool
    let onBuy: () -> Void
    let onRedeem: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let first = pack.previews.first, let url = URL(string: first) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        Color(uiColor: .secondarySystemFill)
                    }
                }
                .frame(height: 170)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(pack.name).font(.headline)
                    Text("\(pack.author.isEmpty ? "原创作者" : pack.author) · \(pack.iconCount) 枚图标")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        if pack.hasWallpaper {
                            Label("有配套壁纸", systemImage: "photo")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(WorkshopPalette.accentBlue)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(WorkshopPalette.accentBlue.opacity(0.10)))
                        }
                        if pack.hasInteractive {
                            Label("内置交互壁纸", systemImage: "sparkles")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(WorkshopPalette.accentBlue)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(WorkshopPalette.accentBlue.opacity(0.10)))
                        }
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(String(format: "¥%.1f", pack.price)).font(.headline)
                    Text("已售 \(pack.soldCount)").font(.caption2).foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 10) {
                Button(action: onBuy) {
                    Text(owned ? "已解锁 · 去工坊使用" : String(format: "¥%.1f 购买解锁", pack.price))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WorkshopPalette.primaryBlack))
                }
                Button(action: onRedeem) {
                    Text("兑换")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color.secondary.opacity(0.25), lineWidth: 1)
                        )
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WorkshopPalette.card))
    }
}

private struct RedeemCodeSheet: View {
    let pack: StorePack?
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: IconStoreViewModel
    @State private var code = ""
    @State private var submitting = false

    var body: some View {
        NavigationStack {
            Form {
                Section(pack != nil ? "兑换：\(pack!.name)" : "输入卡密兑换图标包") {
                    TextField("XXXX-XXXX-XXXX-XXXX", text: $code)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                }
                Section {
                    Button {
                        submitting = true
                        Task {
                            let ok = await store.redeem(code: code)
                            submitting = false
                            if ok { dismiss() }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            Text(submitting ? "正在核销…" : "立即兑换")
                                .fontWeight(.semibold)
                            Spacer()
                        }
                    }
                    .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || submitting)
                } footer: {
                    Text("兑换后将与本机绑定，前往「工坊」即可联网核对并一键替换图标。")
                }
            }
            .navigationTitle("卡密兑换")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
            }
        }
    }
}

// MARK: - Tab 4: 转换器

struct ConverterTabView: View {
    @EnvironmentObject private var store: IconStoreViewModel
    @State private var showZipPicker = false
    @State private var showImagesPicker = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("转换器")
                    .font(.system(size: 32, weight: .bold))
                    .padding(.top, 8)

                VStack(alignment: .leading, spacing: 12) {
                    WorkshopDots()
                    Text("把图标包交进来").font(.title3.weight(.bold))
                    Text("自动识别格式、补齐名称，整理成工坊里可用的图标包。文件只在这台设备上处理。")
                        .font(.caption).foregroundStyle(.secondary)

                    Button { showZipPicker = true } label: {
                        Label("选择文件（ZIP / 图标包）", systemImage: "folder.badge.plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WorkshopPalette.primaryBlack))
                    }

                    Button { showImagesPicker = true } label: {
                        Label("选择散图（PNG 多选）", systemImage: "photo.on.rectangle.angled")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(Color.secondary.opacity(0.25), lineWidth: 1)
                            )
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WorkshopPalette.card))

                Text("支持的格式").font(.headline.weight(.bold))
                VStack(spacing: 0) {
                    formatRow(color: .pink, icon: "cube", title: "Android / ZIP 图标包", subtitle: "ZIP 压缩包 · 自动识别 Bundle ID 图标")
                    Divider()
                    formatRow(color: .orange, icon: "square.stack.3d.up", title: "IconBundles 主题", subtitle: ".theme / ZIP · 按 Bundle ID 命名的图标")
                    Divider()
                    formatRow(color: .green, icon: "curlybraces", title: "pack.json / AppNameMap.json", subtitle: "名称、别名、Bundle ID 与包名清单")
                    Divider()
                    formatRow(color: WorkshopPalette.accentBlue, icon: "photo", title: "散图", subtitle: "多选以 Bundle ID 命名的 PNG 图片")
                }
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WorkshopPalette.card))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .background(WorkshopPalette.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .fileImporter(isPresented: $showZipPicker, allowedContentTypes: [.zip], allowsMultipleSelection: false) { res in
            guard let url = try? res.get().first else { return }
            Task { await store.importLocalZip(from: url) }
        }
        .fileImporter(isPresented: $showImagesPicker, allowedContentTypes: [.png], allowsMultipleSelection: true) { res in
            guard let urls = try? res.get(), !urls.isEmpty else { return }
            Task { await store.importLocalImages(from: urls, name: "自选图标包") }
        }
    }

    private func formatRow(color: Color, icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(color.opacity(0.14))
                .frame(width: 36, height: 36)
                .overlay(Image(systemName: icon).foregroundStyle(color))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
    }
}

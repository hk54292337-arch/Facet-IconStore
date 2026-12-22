// SPDX-License-Identifier: GPL-3.0-only
//
//  BackupsView.swift
//  Unified center for all in-place system backups across Facet tools.
//  Because backups live inside their original /private/var/mobile/Library/...
//  directories, they remain intact and restorable even if Facet is deleted and reinstalled.
//

import SwiftUI
import UIKit

struct BackupsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var springboard: SpringBoardModel
    @EnvironmentObject private var statusBar: StatusBarModel
    @EnvironmentObject private var tones: ToneModel
    @EnvironmentObject private var iconTheme: IconThemeModel
    @EnvironmentObject private var badges: BadgeModel
    @EnvironmentObject private var homeOrganizer: HomeOrganizerModel

    @State private var refreshTick = UUID()

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private func formatDate(_ date: Date?) -> String? {
        guard let date else { return nil }
        return Self.dateFormatter.string(from: date)
    }

    private var hasAnyBackup: Bool {
        !homeOrganizer.snapshots.isEmpty
            || homeOrganizer.hasOriginalBackup
            || !model.backups.isEmpty
            || iconTheme.hasLayoutBackup
            || badges.hasBackup
            || statusBar.hasBackup
            || springboard.hasBackup
            || tones.hasBackup
            || CarPlayWallpaperStore.hasAnyBackup
    }

    var body: some View {
        List {
            if !homeOrganizer.snapshots.isEmpty || homeOrganizer.hasOriginalBackup {
                Section(L("AI Home Organizer")) {
                    ForEach(homeOrganizer.snapshots) { snap in
                        SnapshotRestoreRow(
                            snap: snap,
                            dateText: Self.dateFormatter.string(from: snap.createdAt),
                            busy: homeOrganizer.busy
                        ) {
                            Task { await homeOrganizer.restoreSnapshot(snap) }
                        } onDelete: {
                            homeOrganizer.deleteSnapshot(snap)
                        }
                    }

                    if homeOrganizer.hasOriginalBackup {
                        SystemBackupActionRow(
                            title: L("Restore Original Layout"),
                            subtitle: formatDate(homeOrganizer.originalBackupDate),
                            busy: homeOrganizer.busy
                        ) {
                            Task { await homeOrganizer.restoreOriginal() }
                        }
                    }
                }
            }

            if !model.backups.isEmpty {
                Section(L("Wallet Card Face")) {
                    ForEach(model.backups) { entry in
                        BackupRow(
                            entry: entry,
                            dateText: Self.dateFormatter.string(from: entry.createdAt),
                            onRestore: {
                                Task { await model.restore(entry) }
                            },
                            onDelete: {
                                model.deleteBackup(entry)
                            }
                        )
                    }
                }
            }

            if iconTheme.hasLayoutBackup {
                Section(L("Custom App Icons")) {
                    let countText = iconTheme.records.isEmpty
                        ? nil
                        : String(format: L("%d apps"), iconTheme.records.count)
                    let sub = [formatDate(iconTheme.backupDate), countText]
                        .compactMap { $0 }
                        .joined(separator: " · ")
                    SystemBackupActionRow(
                        title: L("Remove All Custom Icons & Restore Layout"),
                        subtitle: sub.isEmpty ? nil : sub,
                        busy: iconTheme.busy
                    ) {
                        Task { await iconTheme.restoreAll(originalLayout: true) }
                    }
                }
            }

            if badges.hasBackup {
                Section(L("App Badges")) {
                    let snap = badges.backupSnapshot
                    let sub = [
                        formatDate(snap?.createdAt),
                        snap.map { String(format: L("%d apps"), $0.badges.count) },
                    ].compactMap { $0 }.joined(separator: " · ")
                    SystemBackupActionRow(
                        title: L("Restore backed-up app badges"),
                        subtitle: sub.isEmpty ? nil : sub,
                        busy: badges.busy
                    ) {
                        Task { await badges.restoreBackup() }
                    }
                }
            }

            if statusBar.hasBackup {
                Section(L("Status Bar")) {
                    SystemBackupActionRow(
                        title: L("Restore original status bar"),
                        subtitle: formatDate(statusBar.backupDate),
                        busy: statusBar.busy
                    ) {
                        Task { await statusBar.restoreOriginal() }
                    }
                }
            }

            if springboard.hasBackup(for: [.camera]) {
                Section(L("Camera")) {
                    SystemBackupActionRow(
                        title: L("Restore original preferences"),
                        subtitle: formatDate(springboard.backupDate(for: [.camera])),
                        busy: springboard.busy
                    ) {
                        Task { await springboard.restoreOriginal(domains: [.camera]) }
                    }
                }
            }

            if springboard.hasBackup(for: [.sharingd]) {
                Section(L("AirDrop")) {
                    SystemBackupActionRow(
                        title: L("Restore original AirDrop settings"),
                        subtitle: formatDate(springboard.backupDate(for: [.sharingd])),
                        busy: springboard.busy
                    ) {
                        Task { await springboard.restoreOriginal(domains: [.sharingd]) }
                    }
                }
            }

            if springboard.hasBackup(for: [.nanoRegistry]) {
                Section(L("Watch Pairing")) {
                    SystemBackupActionRow(
                        title: L("Restore original Watch pairing settings"),
                        subtitle: formatDate(springboard.backupDate(for: [.nanoRegistry])),
                        busy: springboard.busy
                    ) {
                        Task { await springboard.restoreOriginal(domains: [.nanoRegistry]) }
                    }
                }
            }

            if CarPlayWallpaperStore.hasAnyBackup {
                Section(L("CarPlay Wallpaper")) {
                    SystemBackupActionRow(
                        title: L("Restore all original CarPlay wallpapers"),
                        subtitle: String(format: L("%d backed-up slots"), CarPlayWallpaperStore.backedUpCount),
                        busy: false
                    ) {
                        Task.detached(priority: .userInitiated) {
                            _ = try? CarPlayWallpaperStore.restoreAll { FacetLog.shared.append("[carplay] \($0)") }
                            await MainActor.run { refreshTick = UUID() }
                        }
                    }
                }
            }

            let tweakDomains: Set<PlistDomain> = [
                .springboard, .globalPreferences, .uiKit, .coreAnimation, .pasteboard,
                .accessibility, .safari, .softwareUpdateServices, .mobileSoftwareUpdate,
                .coreMotion, .chronod
            ]
            if springboard.hasBackup(for: tweakDomains) {
                Section(L("System Tweaks")) {
                    SystemBackupActionRow(
                        title: L("Restore original preferences"),
                        subtitle: formatDate(springboard.backupDate(for: tweakDomains)),
                        busy: springboard.busy
                    ) {
                        Task { await springboard.restoreOriginal(domains: tweakDomains) }
                    }
                }
            }

            if tones.hasBackup {
                Section(L("Call Recording Tones")) {
                    SystemBackupActionRow(
                        title: L("Restore original tones"),
                        subtitle: formatDate(tones.backupDate),
                        busy: tones.busy || tones.locked == true
                    ) {
                        Task { await tones.restore() }
                    }
                }
            }

            if !hasAnyBackup {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 32, weight: .light))
                            .foregroundStyle(.secondary)
                        Text(L("No backups yet")).font(.headline)
                        Text(L("All backups are saved in-place inside the target system directories, so they can still be restored after reinstalling Facet."))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    EmptyView()
                } footer: {
                    Text(L("All backups are saved in-place inside the target system directories, so they can still be restored after reinstalling Facet."))
                }
            }
        }
        .navigationTitle(L("Backups"))
        .task {
            await reloadAllInPlaceBackups()
        }
        .refreshable {
            await reloadAllInPlaceBackups()
        }
        .overlay {
            if let active = activeBusyState {
                BusyOverlay(title: active.title, log: active.log)
            }
        }
        .alert(Brand.name, isPresented: Binding(
            get: { activeAlertMessage != nil },
            set: { if !$0 { clearAllAlerts() } }
        )) {
            if anyWantsRespring {
                Button(L("Refresh SpringBoard")) {
                    clearAllAlerts()
                    model.respring()
                }
                Button(L("Later"), role: .cancel) {
                    clearAllAlerts()
                }
            } else {
                Button(L("OK")) {
                    clearAllAlerts()
                }
            }
        } message: {
            Text(activeAlertMessage ?? "")
        }
    }

    private var activeBusyState: (title: String, log: [String])? {
        if homeOrganizer.busy { return (homeOrganizer.busyTitle, homeOrganizer.log) }
        if model.busy { return (model.busyTitle, model.log) }
        if iconTheme.busy { return (iconTheme.busyTitle, iconTheme.log) }
        if badges.busy { return (badges.busyTitle, badges.log) }
        if statusBar.busy { return (statusBar.busyTitle, statusBar.log) }
        if springboard.busy { return (springboard.busyTitle, springboard.log) }
        if tones.busy { return (tones.busyTitle, tones.log) }
        return nil
    }

    private var activeAlertMessage: String? {
        homeOrganizer.alertMessage
            ?? model.alertMessage
            ?? iconTheme.alertMessage
            ?? badges.alertMessage
            ?? statusBar.alertMessage
            ?? springboard.alertMessage
            ?? tones.alertMessage
    }

    private var anyWantsRespring: Bool {
        homeOrganizer.suggestRespring
            || iconTheme.offerRespring
            || badges.suggestRespring
            || statusBar.offerRespring
            || springboard.suggestRespring
    }

    private func clearAllAlerts() {
        homeOrganizer.alertMessage = nil; homeOrganizer.suggestRespring = false
        model.alertMessage = nil
        iconTheme.alertMessage = nil; iconTheme.offerRespring = false
        badges.alertMessage = nil; badges.suggestRespring = false
        statusBar.alertMessage = nil; statusBar.offerRespring = false
        springboard.alertMessage = nil; springboard.suggestRespring = false
        tones.alertMessage = nil
        refreshTick = UUID()
    }

    private func reloadAllInPlaceBackups() async {
        homeOrganizer.refreshSnapshots()
        await model.rescan(showSpinner: false)
        await iconTheme.refreshApps()
        await tones.refresh()
        refreshTick = UUID()
    }
}

private struct SystemBackupActionRow: View {
    let title: String
    let subtitle: String?
    let busy: Bool
    let onConfirm: () -> Void
    @State private var confirm = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.uturn.backward")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 30, height: 30)
                .facetGlassSurface(cornerRadius: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(L("Restore")) {
                confirm = true
            }
            .font(.footnote.weight(.medium))
            .facetGlassButton()
            .controlSize(.small)
            .disabled(busy)
            .confirmationDialog(title, isPresented: $confirm, titleVisibility: .visible) {
                Button(L("Restore"), action: onConfirm)
                Button(L("Cancel"), role: .cancel) {}
            }
        }
        .padding(.vertical, 2)
    }
}

struct BackupRow: View {
    let entry: BackupEntry
    let dateText: String
    let onRestore: () -> Void
    let onDelete: () -> Void
    @State private var confirm = false
    @State private var artwork: UIImage?
    @State private var showingPreview = false

    var body: some View {
        HStack(spacing: 12) {
            Button {
                showingPreview = true
            } label: {
                // No glass surface over the artwork: on iOS 26 glassEffect would
                // blur/tint the thumbnail itself.
                if let data = entry.thumbnailData, let ui = UIImage(data: data) {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    Image(systemName: entry.direction == "flash" ? "creditcard" : "arrow.uturn.backward")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 48, height: 30)
                        .facetGlassSurface(cornerRadius: 6)
                }
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(L("Preview"))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.cardName)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text("\(dateText) · " + String(format: L("%d files"), entry.fileCount))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(L("Restore")) {
                confirm = true
            }
            .font(.footnote.weight(.medium))
            .facetGlassButton()
            .controlSize(.small)
            .confirmationDialog(L("Restore this card?"), isPresented: $confirm, titleVisibility: .visible) {
                Button(L("Restore"), action: onRestore)
                Button(L("Cancel"), role: .cancel) {}
            } message: {
                Text(L("Puts the original pre-write artwork files back."))
            }
        }
        .sheet(isPresented: $showingPreview) {
            NavigationStack {
                VStack(spacing: 18) {
                    Text(entry.cardName).font(.headline)
                    Text(entry.createdAt.formatted()).foregroundStyle(.secondary)
                    if let img = artwork ?? entry.thumbnailData.flatMap({ UIImage(data: $0) }) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        Label(L("Preview unavailable"), systemImage: "photo")
                    }
                }
                .padding()
                .navigationTitle(L("Preview"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button(L("Done")) {
                        showingPreview = false
                    }
                }
                .task {
                    guard artwork == nil else { return }
                    let selected = entry
                    let loaded = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                        guard let bytes = CardStore.shared.backupArtwork(selected),
                              let image = Skins.image(fromArt: bytes),
                              let data = Skins.thumbnail(fromImage: image, maxDimension: 960) else {
                            return nil
                        }
                        return UIImage(data: data)
                    }.value
                    artwork = loaded
                }
            }
        }
        .swipeActions {
            Button(role: .destructive, action: onDelete) {
                Label(L("Delete"), systemImage: "trash")
            }
        }
    }
}

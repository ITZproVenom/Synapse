//
//  EmptyChatDirectoryTimeline.swift
//  Synapse chat
//

import SwiftUI
import UIKit

/// The welcome state belongs to a draft, never to a restored or locked chat.
/// Keep directory lifetime descriptions in sync with the prompt and storage.
struct EmptyChatDirectoryTimeline: View {
    var showDirectoryDetails: Bool
    var compactForKeyboard: Bool
    var onBrowse: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    private var accent: Color { Color(uiColor: .systemIndigo) }

    var body: some View {
        ViewThatFits(in: .vertical) {
            if !compactForKeyboard { fullWelcome }
            compactWelcome
            Color.clear.frame(height: 0).allowsHitTesting(false).accessibilityHidden(true)
        }
        .frame(maxWidth: 460)
    }

    private var fullWelcome: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                mark
                VStack(alignment: .leading, spacing: 3) {
                    Text("SYNAPSE")
                        .font(.caption.weight(.semibold))
                        .tracking(2)
                        .foregroundStyle(.secondary)
                    Text("New conversation")
                        .font(.title.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                }
            }

            Text("Start with a question, or attach a file to work with.")
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if showDirectoryDetails {
                VStack(alignment: .leading, spacing: 10) {
                    directoryRow("For this chat", icon: "folder",
                                 detail: Text("Workspace, attachments, offloads, and browser files belong to this chat and are cleared when the session ends."))
                    directoryRow("Across chats", icon: "square.stack",
                                 detail: Text("Shared files, skills, memory, and mounts persist across sessions."))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            Button(action: onBrowse) {
                Label("Browse Chat Files", systemImage: "folder")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.primary)
            .accessibilityHint(Text("Opens the files for this conversation"))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(uiColor: .secondarySystemBackground))
                .overlay {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(accent.opacity(colorScheme == .dark ? 0.15 : 0.06))
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color(uiColor: .separator).opacity(0.45), lineWidth: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var compactWelcome: some View {
        VStack(spacing: 4) {
            Text("New conversation")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Button(action: onBrowse) {
                Label("Browse Chat Files", systemImage: "folder")
                    .font(.subheadline)
                    .frame(minHeight: 44)
            }
            .foregroundStyle(Color.primary)
        }
        .padding(.horizontal, 8)
    }

    private var mark: some View {
        Image(systemName: "sparkles")
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color.primary)
            .frame(width: 48, height: 48)
            .background(accent.opacity(colorScheme == .dark ? 0.36 : 0.14),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityHidden(true)
    }

    private func directoryRow(_ title: LocalizedStringKey, icon: String, detail: Text) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                detail
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

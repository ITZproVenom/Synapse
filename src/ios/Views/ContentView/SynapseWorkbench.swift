import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Synapse's front door. This view owns presentation only: the existing
/// coordinator owns sessions, routing, permissions and the actual tools.
struct SynapseWorkbench: View {
    struct Activity: Identifiable {
        let id: String
        let title: String?
        let date: Date
    }

    var activities: [Activity]
    var onStart: () -> Void
    var onOpen: (String) -> Void
    var onArchive: () -> Void
    var onTerminal: () -> Void
    var onBrowser: () -> Void
    var onSettings: () -> Void

    @State private var showsTeamBrief = false
    @State private var teamBrief = SynapseTeamBrief()

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                masthead
                startPanel
                Button {
                    showsTeamBrief = true
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: "person.2").accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Team Brief").font(.headline)
                            Text("Define the work before assigning it to models.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                    .contentShape(RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("synapse.workbench.teamBrief")
                activitySection
                instruments
            }
            .frame(maxWidth: 680)
            .padding(.horizontal, 22)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemBackground))
        .accessibilityIdentifier("synapse.workbench")
        .sheet(isPresented: $showsTeamBrief) {
            SynapseTeamBriefEditor(brief: $teamBrief)
        }
    }

    private var masthead: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("SYNAPSE")
                    .font(.caption.weight(.semibold).monospaced())
                    .tracking(3)
                    .accessibilityHidden(true)
                Text("Workbench")
                    .font(.largeTitle.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            Button(action: onSettings) {
                Image(systemName: "gearshape")
                    .font(.body.weight(.semibold))
                    .frame(width: 48, height: 48)
                    .contentShape(Circle())
                    .modifier(SynapseClearLens(reduceTransparency: reduceTransparency))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("synapse.workbench.settings")
        }
    }

    private var startPanel: some View {
        Button(action: onStart) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    startLabel
                    Spacer(minLength: 4)
                    startGlyph
                }
                VStack(alignment: .leading, spacing: 16) {
                    startLabel
                    startGlyph
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 24))
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("synapse.workbench.start")
    }

    private var startLabel: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Start a task").font(.title2.weight(.bold))
            Text("Open a new conversation.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var startGlyph: some View {
        Image(systemName: "arrow.up.right")
            .font(.title3.weight(.semibold))
            .frame(width: 52, height: 52)
            .modifier(SynapseClearLens(reduceTransparency: reduceTransparency))
            .accessibilityHidden(true)
    }

    private var activitySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Continue working")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            if activities.isEmpty {
                Text("Your recent conversations will appear here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            }

            ForEach(activities) { activity in
                Button {
                    onOpen(activity.id)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: activity.title == nil ? "lock" : "arrow.turn.down.right")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(activity.title ?? "Locked conversation")
                                .font(.body.weight(.medium))
                                .lineLimit(2)
                            if activity.title != nil {
                                Text(activity.date, style: .relative)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 10)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                Divider().accessibilityHidden(true)
            }

            Button(action: onArchive) {
                Label("Conversation library", systemImage: "books.vertical")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("synapse.workbench.library")
        }
    }

    private var instruments: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Instruments")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if typeSize.isAccessibilitySize {
                VStack(spacing: 10) { terminal; browser }
            } else {
                HStack(spacing: 10) { terminal; browser }
            }
        }
    }

    private var terminal: some View {
        instrument("Alpine", caption: "On-device terminal", icon: "terminal", action: onTerminal)
            .accessibilityIdentifier("synapse.workbench.alpine")
    }

    private var browser: some View {
        instrument("Browser", caption: "Open a page", icon: "globe", action: onBrowser)
            .accessibilityIdentifier("synapse.workbench.browser")
    }

    private func instrument(_ title: String, caption: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 9) {
                Image(systemName: icon)
                    .font(.title3)
                    .accessibilityHidden(true)
                Text(title).font(.headline)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(15)
            .frame(maxWidth: .infinity, minHeight: 100, alignment: .leading)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

private struct SynapseClearLens: ViewModifier {
    let reduceTransparency: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), !reduceTransparency {
            content.glassEffect(.clear.interactive(), in: .circle)
        } else {
            content.background(Color(uiColor: .tertiarySystemFill), in: Circle())
        }
    }
}

struct SynapseConversationLibrary: View {
    let activities: [SynapseWorkbench.Activity]
    let onBack: () -> Void
    let onOpen: (String) -> Void
    let onManage: () -> Void
    @State private var filter = ""

    private var visible: [SynapseWorkbench.Activity] {
        let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return activities }
        return activities.filter { $0.title?.localizedStandardContains(query) == true }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                Button(action: onBack) {
                    Label("Workbench", systemImage: "chevron.left")
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("synapse.library.back")

                Text("Conversation library")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    TextField("Filter by title", text: $filter)
                        .submitLabel(.search)
                        .accessibilityIdentifier("synapse.library.filter")
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            Divider().padding(.top, 16)
            List {
                if visible.isEmpty {
                    Text(filter.isEmpty ? "No conversations yet." : "No matching conversation titles.")
                        .foregroundStyle(.secondary)
                }
                ForEach(visible) { activity in
                    Button {
                        onOpen(activity.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(activity.title ?? "Locked conversation",
                                  systemImage: activity.title == nil ? "lock" : "text.bubble")
                                .font(.body.weight(.medium))
                            if activity.title != nil {
                                Text(activity.date, style: .relative)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
                Button(action: onManage) {
                    Label("Manage folders and synced conversations", systemImage: "folder")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("synapse.library.manage")
            }
            .listStyle(.plain)
        }
        .padding(.top, 8)
        .background(Color(uiColor: .systemBackground))
    }
}

private struct SynapseTeamBrief {
    var goal = ""
    var roles = ""
    var checks = ""

    var canCopy: Bool { !goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var formatted: String {
        [("Goal", goal), ("Model roles", roles), ("Success criteria", checks)]
            .compactMap { section -> String? in
                let text = section.1.trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : "## \(section.0)\n\(text)"
            }
            .joined(separator: "\n\n")
    }
}

private struct SynapseTeamBriefEditor: View {
    @Binding var brief: SynapseTeamBrief
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What should the team deliver?", text: $brief.goal, axis: .vertical)
                        .accessibilityIdentifier("synapse.teamBrief.goal")
                } header: {
                    Text("Goal")
                }
                Section {
                    TextField("For example: Draft, critique, then synthesize", text: $brief.roles, axis: .vertical)
                        .accessibilityIdentifier("synapse.teamBrief.roles")
                } header: {
                    Text("Model roles")
                }
                Section {
                    TextField("How will you know the work is done?", text: $brief.checks, axis: .vertical)
                        .accessibilityIdentifier("synapse.teamBrief.checks")
                } header: {
                    Text("Success criteria")
                }
                Section {
                    Button {
                        guard brief.canCopy else { return }
                        UIPasteboard.general.setItems(
                            [[UTType.utf8PlainText.identifier: brief.formatted]],
                            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)]
                        )
                        copied = true
                    } label: {
                        Label(copied ? "Copied" : "Copy brief", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .disabled(!brief.canCopy)
                    .accessibilityIdentifier("synapse.teamBrief.copy")
                } footer: {
                    Text("Nothing is sent from this screen. Paste the brief into a chat when you’re ready. The copy expires in five minutes.")
                }
            }
            .navigationTitle("Team Brief")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("synapse.teamBrief.done")
                }
            }
            .onChange(of: brief.formatted) { _, _ in copied = false }
        }
    }
}

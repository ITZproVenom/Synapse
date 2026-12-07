import SwiftUI

struct SynapseConversationOrganizer: View {
    struct Entry: Identifiable {
        let activity: SynapseWorkbench.Activity
        let folderID: String?
        var id: String { activity.id }
    }
    struct Folder: Identifiable {
        let id: String
        let title: String
    }
    enum Action {
        case rename, move, export
    }

    let entries: [Entry]
    let folders: [Folder]
    let onBack: () -> Void
    let onOpen: (String) -> Void
    let onAction: (Action, String) -> Void
    let onAdvanced: () -> Void
    @State private var selection = Selection.all

    private enum Selection: Hashable {
        case all, unfiled, folder(String)
    }

    private var results: [Entry] {
        switch selection {
        case .all: entries
        case .unfiled: entries.filter { $0.folderID == nil }
        case .folder(let id): entries.filter { $0.folderID == id }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            heading
            List {
                Section {
                    if results.isEmpty {
                        Text("No conversations in this view.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(results) { entry in
                        HStack(spacing: 8) {
                            Button {
                                onOpen(entry.id)
                            } label: {
                                Label(entry.activity.title ?? "Locked conversation",
                                      systemImage: entry.activity.title == nil ? "lock" : "text.bubble")
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if entry.activity.title != nil {
                                Menu {
                                    Button("Rename", systemImage: "pencil") { onAction(.rename, entry.id) }
                                    Button("Move to folder", systemImage: "folder") { onAction(.move, entry.id) }
                                    Button("Export as text", systemImage: "square.and.arrow.up") { onAction(.export, entry.id) }
                                } label: {
                                    Image(systemName: "ellipsis")
                                        .frame(width: 44, height: 44)
                                }
                                .accessibilityLabel("Actions for \(entry.activity.title ?? "conversation")")
                            }
                        }
                    }
                } header: {
                    Text("Conversations")
                }
                Section {
                    Button(action: onAdvanced) {
                        Label("Bulk actions, sync, and folder settings", systemImage: "slider.horizontal.3")
                            .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("synapse.organizer.advanced")
                }
            }
            .listStyle(.plain)
        }
        .background(Color(uiColor: .systemBackground))
        .accessibilityIdentifier("synapse.organizer")
        .onChange(of: folders.map(\.id)) { ids in
            if case let .folder(id) = selection, !ids.contains(id) { selection = .all }
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onBack) {
                Label("Library", systemImage: "chevron.left")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("synapse.organizer.back")

            Text("Organize")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)

            Menu {
                Picker("Folder", selection: $selection) {
                    Text("All conversations").tag(Selection.all)
                    Text("Unfiled").tag(Selection.unfiled)
                    ForEach(folders) { folder in
                        Text(folder.title).tag(Selection.folder(folder.id))
                    }
                }
            } label: {
                HStack {
                    Label(folderTitle, systemImage: "folder")
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.up.chevron.down")
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            }
            .accessibilityIdentifier("synapse.organizer.folder")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private var folderTitle: String {
        switch selection {
        case .all: "All conversations"
        case .unfiled: "Unfiled"
        case .folder(let id): folders.first(where: { $0.id == id })?.title ?? "Folder"
        }
    }
}

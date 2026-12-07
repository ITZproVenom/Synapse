//
//  ContentView+Layout.swift
//  Minis - home screen (session list, navigation, settings entry)
//
//  ContentView, layout: `splitLayout` (NavigationSplitView for iPad / wide
//  windows), `stackLayout` (NavigationStack for iPhone / narrow windows) and
//  the split view's `detailView`. `body` picks one by width.
//
//  Map of the ContentView files: ContentView/ContentView.swift.
//

import SwiftUI

private let shareLog = AppLogger(category: "Share")
private let draftLog = AppLogger(category: "DraftSession")

extension ContentView {

    @ViewBuilder
    private func synapseRoot(useNavigationLinks: Bool) -> some View {
        if showsAdvancedConversationManager {
            sessionList(useNavigationLinks: useNavigationLinks)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            showsAdvancedConversationManager = false
                        } label: {
                            Label("Organize", systemImage: "chevron.backward")
                        }
                        .accessibilityIdentifier("synapse.advanced-manager.back")
                    }
                }

        } else if showsConversationManager {
            SynapseConversationOrganizer(
                entries: sessions.filter { !Self.isNewSessionId($0.id) }.map {
                    SynapseConversationOrganizer.Entry(activity: workbenchActivity($0), folderID: $0.folderId)
                },
                folders: folders.map { SynapseConversationOrganizer.Folder(id: $0.id, title: $0.name) },
                onBack: { showsConversationManager = false },
                onOpen: { openSession($0) },
                onAction: organizeConversation,
                onAdvanced: { showsAdvancedConversationManager = true }
            )
            .toolbar(.hidden, for: .navigationBar)
        } else if showsConversationLibrary {
            SynapseConversationLibrary(
                activities: sessions.filter { !Self.isNewSessionId($0.id) }.map(workbenchActivity),
                onBack: { showsConversationLibrary = false },
                onOpen: { openSession($0) },
                onManage: { showsConversationManager = true }
            )
            .toolbar(.hidden, for: .navigationBar)
        } else {
            SynapseWorkbench(
                activities: Array(sessions.lazy.filter { !Self.isNewSessionId($0.id) }.prefix(4).map(workbenchActivity)),
                onStart: { openSession(Self.makeNewSessionId()) },
                onOpen: { openSession($0) },
                onArchive: { showsConversationLibrary = true },
                onTerminal: { showTerminal = true },
                onBrowser: { activeToolSheet = .browser },
                onSettings: { activeToolSheet = .settings }
            )
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func organizeConversation(_ action: SynapseConversationOrganizer.Action, _ id: String) {
        guard !workbenchLockStore.isVisuallyLocked(id),
              let session = sessions.first(where: { $0.id == id }) else { return }
        switch action {
        case .rename:
            sessionToEdit = session
        case .move:
            folderPickerRequest = FolderPickerRequest(
                sessionIds: [id], fromMultiSelect: false, anyFiled: session.isFiled
            )
        case .export:
            exportSessions(ids: [id], format: .plainText)
        }
    }

    private func workbenchActivity(_ session: ChatSession) -> SynapseWorkbench.Activity {
        SynapseWorkbench.Activity(
            id: session.id,
            title: workbenchLockStore.isVisuallyLocked(session.id) ? nil : (session.title ?? "Conversation"),
            date: session.updatedAt
        )
    }

    // MARK: - Split Layout (iPad / wide window)

    var splitLayout: some View {
        // [T-ios-gh29-font-scale-split-column] App-base font scale for the iPad
        // split view. `appFontScale()` is environment-based (`.dynamicTypeSize`),
        // and SwiftUI environment does NOT bridge across NavigationSplitView's
        // per-column UIHostingController boundaries — applying it on the
        // container (the previous GH#29 fix) left the column contents unscaled,
        // which is why the font slider still didn't take effect on iPad/Mac.
        // Apply it INSIDE each column instead so the modifier lands on the
        // hosting boundary's inner side and reaches the content. The earlier
        // session-switch / tap lag is a separate issue (ChatSession Array `==`
        // in SwiftUI's transaction flush; an A/B test confirmed the font
        // injection is not its cause), so per-column injection is safe here.
        NavigationSplitView(columnVisibility: $columnVisibility) {
            synapseRoot(useNavigationLinks: false)
                .appFontScale()
        } detail: {
            detailView
                .appFontScale()
        }
    }

    // MARK: - Stack Layout (iPhone / narrow window)

    var stackLayout: some View {
        NavigationStack(path: $navigationPath) {
            synapseRoot(useNavigationLinks: true)
                .navigationDestination(for: String.self) { id in
                    // `.id(id)` mirrors detailView (iPad): navigationDestination
                    // views are identified by stack depth, not path value, so
                    // replacing the top element in place (menu "New Chat" swaps
                    // [current] → [draft]) would otherwise reuse the old view's
                    // @StateObject vm and nothing visibly changes.
                    if id.hasPrefix("remote:") {
                        let parts = id.split(separator: ":", maxSplits: 2)
                        if parts.count == 3 {
                            AIChatView(sessionId: String(parts[2]), remoteDeviceId: String(parts[1]))
                                .id(id)
                        }
                    } else {
                        AIChatView(sessionId: Self.isNewSessionId(id) ? nil : id, draftId: Self.isNewSessionId(id) ? id : nil, initialGroupId: Self.extractGroupId(from: id))
                            .id(id)
                            .onAppear {
                                if currentStackSessionId != id {
                                    currentStackSessionId = id
                                    // [T-ios-stacknav-transition-attributegraph-race]
                                    // Keep the outgoing-id tracker in lockstep.
                                    // This branch fires exactly when the two
                                    // have DIVERGED — the "swallowed push left
                                    // currentStackSessionId set to a target
                                    // that never appeared" case documented on
                                    // the .moveInputToSession handler — and it
                                    // mounts a chat WITHOUT a navigationPath
                                    // change, so the observer that normally
                                    // maintains previousStackSessionId does not
                                    // run. Left unsynced, the next real
                                    // transition would suspend whichever id the
                                    // last observer pass recorded instead of
                                    // the vm actually on screen: the wrong vm
                                    // stalls and the real outgoing one keeps
                                    // publishing into its teardown.
                                    previousStackSessionId = id
                                }
                                SessionBadgeStore.shared.remove(.unread, for: id)
                                shareLog.info("🔄SESSION stackNav APPEAR id=\(id)")
                                HangDetector.mark("chat appear")  // [T-main-stall-marks]
                            }
                            .onDisappear {
                                shareLog.info("🔄SESSION stackNav DISAPPEAR id=\(id)")
                                HangDetector.mark("chat disappear")  // [T-main-stall-marks]
                            }
                    }
                }
        }
    }

    // MARK: - Detail View

    @ViewBuilder
    private var detailView: some View {
        if let id = selectedSessionId {
            // Draft sessions always pass nil — the VM creates a real session internally
            // on first send. The .id() ensures each draft gets its own View lifecycle.
            let isDraft = Self.isNewSessionId(id)
            let effectiveId: String? = isDraft ? nil : id
            AIChatView(sessionId: effectiveId, draftId: isDraft ? id : nil, initialGroupId: Self.extractGroupId(from: id))
                .id(id)
                .onAppear {
                    draftLog.info("🔑DRAFT detailView APPEAR id=\(id) effectiveId=\(effectiveId ?? "nil") isDraft=\(isDraft)")
                }
                .onDisappear {
                    draftLog.info("🔑DRAFT detailView DISAPPEAR id=\(id)")
                }
        } else {
            VStack(spacing: 12) {
                Image(systemName: "bubble.left.and.bubble.right")
                    .font(.system(size: 48))
                    .foregroundStyle(.secondary)
                Text("No Conversation Selected")
                    .font(.title3.bold())
                Text("Select a conversation or start a new one")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

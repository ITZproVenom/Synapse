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
            sessionList(useNavigationLinks: false)
                .appFontScale()
        } detail: {
            detailView
                .appFontScale()
        }
    }

    // MARK: - Stack Layout (iPhone / narrow window)

    var stackLayout: some View {
        NavigationStack(path: $navigationPath) {
            synapseCompactRoot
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

enum SynapseArea: String, CaseIterable {
    case home, sessions, tools

    var title: LocalizedStringKey {
        switch self {
        case .home: "Home"
        case .sessions: "Sessions"
        case .tools: "Tools"
        }
    }

    var icon: String {
        switch self {
        case .home: "square.grid.2x2"
        case .sessions: "bubble.left.and.bubble.right"
        case .tools: "wrench.and.screwdriver"
        }
    }
}

private extension ContentView {
    @ViewBuilder
    var synapseCompactRoot: some View {
        Group {
            switch synapseArea {
            case .home:
                synapseHome
                    .toolbar(.hidden, for: .navigationBar)
            case .sessions:
                sessionList(useNavigationLinks: true)
                    .toolbar(.visible, for: .navigationBar)
            case .tools:
                synapseTools
                    .toolbar(.hidden, for: .navigationBar)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            synapseDock
        }
    }

    var synapseHome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Synapse", systemImage: "point.3.connected.trianglepath.dotted")
                        .font(.headline)
                        .foregroundStyle(.indigo)
                    Text("Your workspace")
                        .font(.largeTitle.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Start a task, pick up a conversation, or open your tools.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                synapseNewConversation

                VStack(alignment: .leading, spacing: 10) {
                    Text("Go right to it")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    synapseTile("Models", detail: "Connect a provider or manage model groups",
                                symbol: "cpu") { activeToolSheet = .providers }
                    synapseTile("Conversations", detail: "Find and organize your sessions",
                                symbol: "bubble.left.and.bubble.right") { synapseArea = .sessions }
                    synapseTile("Alpine Terminal", detail: "Open the local Linux shell",
                                symbol: "terminal") { showTerminal = true }
                    synapseTile("Settings", detail: "Models, permissions, and appearance",
                                symbol: "slider.horizontal.3") { activeToolSheet = .settings }
                }
            }
            .frame(maxWidth: 600, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .accessibilityIdentifier("synapse.home")
    }

    @ViewBuilder
    var synapseNewConversation: some View {
        let action = Button {
            handleNewChatRequest()
        } label: {
            Label("New conversation", systemImage: "plus")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 38)
        }
        .tint(.indigo)
        .accessibilityIdentifier("synapse.home.newConversation")
        if #available(iOS 26, *), !synapseReduceTransparency {
            action.buttonStyle(.plain)
                .foregroundStyle(Color.indigo)
                .frame(minHeight: 48)
                .contentShape(Capsule())
                .glassEffect(.clear.interactive(), in: .capsule)
        } else {
            action.buttonStyle(.borderedProminent)
        }
    }

    var synapseTools: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Tools")
                    .font(.largeTitle.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text("Open the tools directly without starting a conversation.")
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 8)
                synapseTile("Alpine Terminal", detail: "Run commands in the local Linux shell",
                            symbol: "terminal") { showTerminal = true }
                synapseTile("Linux files", detail: "Manage the local environment",
                            symbol: "folder") { activeToolSheet = .rootfsManagement }
                synapseTile("Browser", detail: "Open your tabs",
                            symbol: "globe") { activeToolSheet = .browser }
                synapseTile("Browser settings", detail: "Manage browser data and tabs",
                            symbol: "slider.horizontal.3") { activeToolSheet = .browserManagement }
                if #available(iOS 26, *) {
                    synapseTile("Alarms", detail: "Review the alarms in Synapse",
                                symbol: "alarm") { showAlarmList = true }
                }
                synapseTile("Settings", detail: "Open tools, models, and connection settings",
                            symbol: "gearshape") { activeToolSheet = .settings }
            }
            .frame(maxWidth: 600, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .accessibilityIdentifier("synapse.tools")
    }

    func synapseTile(_ title: LocalizedStringKey, detail: LocalizedStringKey,
                     symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            let tile = HStack(alignment: .center, spacing: 14) {
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.indigo)
                    .frame(width: 40, height: 40)
                    .background(Color.indigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(.primary)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward")
                    .foregroundStyle(.tertiary)
                    .font(.footnote.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 15))
            if #available(iOS 26, *), !synapseReduceTransparency {
                tile.glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 15))
            } else {
                tile.background(Color(uiColor: .secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 15))
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    var synapseDock: some View {
        if #available(iOS 26, *), !synapseReduceTransparency {
            synapseDockContent
                .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 20))
                .padding(.horizontal, 8)
                .padding(.bottom, 3)
        } else {
            synapseDockContent
                .background(Color(uiColor: .systemBackground))
        }
    }

    var synapseDockContent: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 4) {
                ForEach(SynapseArea.allCases, id: \.self) { area in
                    Button {
                        synapseArea = area
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: area.icon)
                                .font(.system(size: 19, weight: .semibold))
                                .accessibilityHidden(true)
                            Text(area.title).font(.caption.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(synapseArea == area ? Color.indigo : Color.secondary)
                        .background(synapseArea == area ? Color.indigo.opacity(0.12) : .clear,
                                    in: RoundedRectangle(cornerRadius: 11))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(synapseArea == area ? .isSelected : [])
                    .accessibilityIdentifier("synapse.area." + area.rawValue)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
        }
    }
}

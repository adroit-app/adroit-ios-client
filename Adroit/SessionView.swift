import AdroitKit
import AdroitProtocol
import SwiftUI

struct SessionView: View {
    let session: SessionModel
    @State private var showingPlan = false

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if let first = session.conversation.truncatedBefore {
                        Label("The server keeps this log from event \(first) on.", systemImage: "scissors")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !session.conversation.caughtUp && session.state == .live {
                        ProgressView("Loading the conversation…")
                            .frame(maxWidth: .infinity)
                    }
                    ForEach(session.conversation.blocks) { block in
                        Group {
                            switch block {
                            case .item(let item): ItemView(item: item, session: session)
                            case .raws(let events): RawEventsView(events: events)
                            }
                        }
                        .id(block.id)
                    }
                    if session.conversation.working {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Working…").foregroundStyle(.secondary)
                        }
                        .id("working")
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding()
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: session.conversation.seq) {
                withAnimation { reader.scrollTo("end", anchor: .bottom) }
            }
        }
        .safeAreaInset(edge: .bottom) {
            ComposerView(session: session)
        }
        .safeAreaInset(edge: .top) {
            if !session.errors.isEmpty || session.state != .live {
                StatusBanner(session: session)
            }
        }
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let plan = session.conversation.plan, !plan.isEmpty {
                Button("Plan", systemImage: "checklist") { showingPlan = true }
            }
        }
        .sheet(isPresented: $showingPlan) {
            PlanView(
                items: session.conversation.plan ?? [], meta: session.conversation.meta,
                usage: session.conversation.usage
            )
            .presentationDetents([.medium, .large])
        }
    }
}

struct StatusBanner: View {
    let session: SessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if case .failed(let reason) = session.state {
                Label(reason, systemImage: "bolt.horizontal.circle")
            } else if session.state == .waitingForLink {
                Label("Linking…", systemImage: "antenna.radiowaves.left.and.right")
            }
            ForEach(Array(session.errors.enumerated()), id: \.offset) { _, error in
                Label(error, systemImage: "exclamationmark.triangle")
            }
            if !session.errors.isEmpty {
                Button("Dismiss") { session.dismissErrors() }
                    .font(.caption)
            }
        }
        .font(.callout)
        .foregroundStyle(.red)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.bar)
    }
}

struct ItemView: View {
    let item: Item
    let session: SessionModel

    var body: some View {
        switch item {
        case .message(let message): MessageView(message: message)
        case .tool(let tool):
            ToolView(tool: tool)
                .padding(.leading, CGFloat(session.conversation.depth(of: tool)) * 16)
        case .ask(let ask): AskView(ask: ask, session: session)
        case .turn(let mark): TurnMarkView(mark: mark)
        case .raw(let event): RawEventsView(events: [event])
        }
    }
}

struct MessageView: View {
    let message: Message
    @State private var showingThinking = false

    var body: some View {
        VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 6) {
            if !message.thinking.isEmpty {
                DisclosureGroup("Thinking", isExpanded: $showingThinking) {
                    Text(message.thinking)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                .font(.caption)
            }
            if !message.text.isEmpty {
                Text(markdown(message.text))
                    .textSelection(.enabled)
                    .padding(message.role == .user ? 10 : 0)
                    .background {
                        if message.role == .user {
                            RoundedRectangle(cornerRadius: 12).fill(Color.accentColor.opacity(0.15))
                        }
                    }
            }
            ForEach(Array(message.images.enumerated()), id: \.offset) { _, image in
                if let data = Data(base64Encoded: image.data), let picture = UIImage(data: data) {
                    Image(uiImage: picture)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 240)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
    }

    private func markdown(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

struct ToolView: View {
    let tool: Tool
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 8) {
                if tool.input != .null {
                    CodeBlock(text: tool.input.text)
                }
                if let result = tool.result {
                    if !result.output.isEmpty {
                        CodeBlock(text: result.output, failed: result.failed)
                    }
                    ForEach(Array(result.diffs.enumerated()), id: \.offset) { _, diff in
                        DiffView(diff: diff)
                    }
                }
            }
            .padding(.top, 4)
        } label: {
            HStack(spacing: 6) {
                statusIcon
                Text(tool.name).font(.callout.weight(.medium))
                if let summary = tool.summary {
                    Text(summary)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.5)))
    }

    @ViewBuilder private var statusIcon: some View {
        if let result = tool.result {
            Image(systemName: result.failed ? "xmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(result.failed ? .red : .green)
        } else {
            ProgressView().controlSize(.mini)
        }
    }
}

struct CodeBlock: View {
    let text: String
    var failed = false

    var body: some View {
        ScrollView(.horizontal) {
            Text(text.count > 4000 ? String(text.prefix(4000)) + "\n…" : text)
                .font(.caption.monospaced())
                .foregroundStyle(failed ? .red : .primary)
                .textSelection(.enabled)
                .padding(6)
        }
        .background(RoundedRectangle(cornerRadius: 6).fill(Color(.secondarySystemBackground)))
    }
}

struct DiffView: View {
    let diff: FileDiff

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(diff.created ? "\(diff.path) (new)" : diff.deleted ? "\(diff.path) (deleted)" : diff.path)
                .font(.caption.monospaced().weight(.semibold))
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(
                        Array(diff.patch.split(separator: "\n", omittingEmptySubsequences: false).enumerated()),
                        id: \.offset
                    ) {
                        _, line in
                        Text(line.isEmpty ? " " : String(line))
                            .font(.caption.monospaced())
                            .foregroundStyle(color(of: line))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(background(of: line))
                    }
                }
                .textSelection(.enabled)
            }
        }
    }

    private func color(of line: Substring) -> Color {
        line.hasPrefix("@@") ? .purple : .primary
    }

    private func background(of line: Substring) -> Color {
        if line.hasPrefix("+") { return .green.opacity(0.15) }
        if line.hasPrefix("-") { return .red.opacity(0.15) }
        return .clear
    }
}

struct TurnMarkView: View {
    let mark: TurnMark

    var body: some View {
        switch mark.outcome {
        case .interrupted:
            Label("Interrupted", systemImage: "stop.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .failed(let error):
            Label(error, systemImage: "exclamationmark.octagon")
                .font(.callout)
                .foregroundStyle(.red)
        }
    }
}

struct RawEventsView: View {
    let events: [RawEvent]
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            ForEach(events, id: \.seq) { event in
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.label).font(.caption2.weight(.semibold))
                    CodeBlock(text: event.raw.text)
                }
            }
        } label: {
            Label(label, systemImage: "curlybraces")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var label: String {
        let names = Array(Set(events.map(\.label))).sorted().joined(separator: ", ")
        return events.count == 1 ? names : "\(events.count) events: \(names)"
    }
}

struct PlanView: View {
    let items: [PlanItem]
    let meta: Meta
    let usage: Usage?

    var body: some View {
        NavigationStack {
            List {
                Section("Plan") {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        Label(item.title, systemImage: icon(item.status))
                            .foregroundStyle(item.status == .completed ? .secondary : .primary)
                    }
                }
                Section("Session") {
                    if let model = meta.model { LabeledContent("Model", value: model) }
                    if let mode = meta.permissionMode { LabeledContent("Permissions", value: mode) }
                    if let usage, let tokens = usage.contextTokens {
                        if let limit = usage.contextLimit {
                            LabeledContent("Context", value: "\(tokens) / \(limit)")
                        } else {
                            LabeledContent("Context", value: "\(tokens)")
                        }
                    }
                    if let cost = usage?.costUSD {
                        LabeledContent("Last turn", value: cost.formatted(.currency(code: "USD")))
                    }
                }
            }
            .navigationTitle("Plan")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func icon(_ status: PlanStatus) -> String {
        switch status {
        case .pending: "circle"
        case .inProgress: "circle.lefthalf.filled"
        case .completed: "checkmark.circle.fill"
        }
    }
}

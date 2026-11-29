import AdroitKit
import AdroitProtocol
import SwiftUI

/// An ask as it stands: open, with what answers it, or closed, with what
/// answered it.
struct AskView: View {
    let ask: Ask
    let session: SessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch ask.question {
            case .permission(let tool, let summary):
                Label("\(tool) asks to run", systemImage: "lock.shield")
                    .font(.callout.weight(.semibold))
                CodeBlock(text: summary)
                if !ask.closed { PermissionButtons(ask: ask, session: session) }
            case .choice(let prompt, let options, let multiple):
                Label(prompt, systemImage: "list.bullet")
                    .font(.callout.weight(.semibold))
                if !ask.closed {
                    ChoiceButtons(ask: ask, options: options, multiple: multiple, session: session)
                }
            case .input(let prompt):
                Label(prompt, systemImage: "text.cursor")
                    .font(.callout.weight(.semibold))
                if !ask.closed { InputField(ask: ask, session: session) }
            case .unknown(let question):
                Label(
                    "The agent asks something this app does not know (\(question)).", systemImage: "questionmark.circle"
                )
            }
            if ask.closed {
                answered
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(ask.closed ? Color.secondary.opacity(0.3) : Color.orange, lineWidth: ask.closed ? 1 : 2)
        )
    }

    @ViewBuilder private var answered: some View {
        Text(answerText)
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private var answerText: String {
        switch ask.answer {
        case .allow(let always): always ? "Always allowed" : "Allowed"
        case .deny(let reason): reason.map { "Denied: \($0)" } ?? "Denied"
        case .chosen(let indices):
            if case .choice(_, let options, _) = ask.question {
                "Chose "
                    + indices.compactMap { options.indices.contains($0) ? options[$0] : nil }.joined(separator: ", ")
            } else {
                "Chosen"
            }
        case .text(let text): "Answered: \(text)"
        case nil: "Closed"
        }
    }
}

struct PermissionButtons: View {
    let ask: Ask
    let session: SessionModel
    @State private var denying = false
    @State private var reason = ""

    var body: some View {
        if denying {
            HStack {
                TextField("Why not (optional)", text: $reason)
                    .textFieldStyle(.roundedBorder)
                Button("Deny", role: .destructive) {
                    session.answer(ask, .deny(reason: reason.isEmpty ? nil : reason))
                }
                .buttonStyle(.bordered)
            }
        } else {
            HStack {
                Button("Allow") { session.answer(ask, .allow(always: false)) }
                    .buttonStyle(.borderedProminent)
                Button("Always") { session.answer(ask, .allow(always: true)) }
                    .buttonStyle(.bordered)
                Spacer()
                Button("Deny", role: .destructive) { denying = true }
                    .buttonStyle(.bordered)
            }
        }
    }
}

struct ChoiceButtons: View {
    let ask: Ask
    let options: [String]
    let multiple: Bool
    let session: SessionModel
    @State private var chosen: Set<Int> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                Button {
                    if multiple {
                        if chosen.contains(index) { chosen.remove(index) } else { chosen.insert(index) }
                    } else {
                        session.answer(ask, .chosen([index]))
                    }
                } label: {
                    HStack {
                        if multiple {
                            Image(systemName: chosen.contains(index) ? "checkmark.square.fill" : "square")
                        }
                        Text(option).multilineTextAlignment(.leading)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.bordered)
            }
            if multiple {
                Button("Choose") { session.answer(ask, .chosen(chosen.sorted())) }
                    .buttonStyle(.borderedProminent)
                    .disabled(chosen.isEmpty)
            }
        }
    }
}

struct InputField: View {
    let ask: Ask
    let session: SessionModel
    @State private var text = ""

    var body: some View {
        HStack {
            TextField("Answer", text: $text, axis: .vertical)
                .textFieldStyle(.roundedBorder)
            Button("Send") { session.answer(ask, .text(text)) }
                .buttonStyle(.borderedProminent)
                .disabled(text.isEmpty)
        }
    }
}

struct ComposerView: View {
    @Bindable var session: SessionModel
    @State private var delivery = Delivery.followUp
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 6) {
            if !session.conversation.queued.isEmpty {
                ForEach(session.conversation.queued) { queued in
                    Label(queued.text, systemImage: queued.delivery == .steer ? "arrow.turn.down.right" : "clock")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if session.summary?.running == false {
                Button("Resume the session", systemImage: "play.fill") { session.resume() }
                    .buttonStyle(.borderedProminent)
            } else {
                if session.conversation.working {
                    Picker("Send", selection: $delivery) {
                        Text("After this turn").tag(Delivery.followUp)
                        Text("Into this turn").tag(Delivery.steer)
                    }
                    .pickerStyle(.segmented)
                }
                HStack(alignment: .bottom) {
                    TextField("Prompt", text: $session.draft, axis: .vertical)
                        .lineLimit(1...6)
                        .textFieldStyle(.roundedBorder)
                        .focused($focused)
                    if session.conversation.working {
                        Button("Interrupt", systemImage: "stop.fill") { session.interrupt() }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.bordered)
                            .tint(.red)
                    }
                    Button("Send", systemImage: "arrow.up") { session.sendDraft(delivery: delivery) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderedProminent)
                        .disabled(
                            session.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || session.state != .live)
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

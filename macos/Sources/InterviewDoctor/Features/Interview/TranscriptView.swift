import SwiftUI

struct TranscriptView: View {
    let turns: [TranscriptTurn]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("TRANSCRIPT").font(.caption).fontWeight(.medium).foregroundStyle(.secondary)
            LazyVStack(alignment: .leading, spacing: 24) {
                ForEach(turns) { turn in
                    TranscriptRow(turn: turn)
                }
            }
        }
    }
}

struct TranscriptRow: View {
    let turn: TranscriptTurn

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: turn.isCandidate ? "person.crop.circle" : "waveform.circle")
                .font(.title2).foregroundStyle(turn.isCandidate ? Color.secondary : Color.teal)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(turn.isCandidate ? "You" : "Interviewer").font(.callout).fontWeight(.semibold)
                Text(turn.text).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(4)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

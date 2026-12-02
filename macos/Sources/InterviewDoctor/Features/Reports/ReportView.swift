import SwiftUI

struct ReportView: View {
    let report: InterviewReport

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(report.overallScore)").font(.largeTitle).fontWeight(.semibold).monospacedDigit()
                    Text("OUT OF 100").font(.caption2).foregroundStyle(.secondary)
                }
                Text(report.summary).lineSpacing(3).textSelection(.enabled)
            }
            Divider()
            ForEach(report.categories) { category in
                ReportCategoryView(category: category)
            }
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                Label("What worked", systemImage: "checkmark.seal").font(.headline)
                ForEach(report.strengths, id: \.self) { strength in
                    Text("• \(strength)").textSelection(.enabled)
                }
            }
            VStack(alignment: .leading, spacing: 14) {
                Label("Your next steps", systemImage: "arrow.up.right").font(.headline)
                ForEach(report.improvements) { improvement in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(improvement.area).fontWeight(.medium)
                        Text(improvement.action).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.teal.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct ReportCategoryView: View {
    let category: ReportCategory

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(category.name).font(.headline)
                Spacer()
                Text("\(category.score) / 5").monospacedDigit().foregroundStyle(.secondary)
            }
            Text(category.rationale).textSelection(.enabled)
            ForEach(category.evidence, id: \.turnIndex) { evidence in
                Text("“\(evidence.quote)” — Turn \(evidence.turnIndex + 1)")
                    .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }
}

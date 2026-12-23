#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import WhoopStore

/// JohanUI twin of the Trends `TrainingLoadCard`: the same `TrainingLoadEngine.evaluate` over the same
/// stored daily Effort, so both cards model one history. The engine works on the stored 0-100 Effort;
/// the figures are converted for display to the 0-21 axis the rest of this tab uses (a linear scale, so
/// the model is unchanged).
///
/// Descriptive only, like the original: fitness, fatigue and form feed no score.
struct JohanTrainingLoadCard: View {
    @EnvironmentObject private var repo: Repository
    @State private var result = TrainingLoadEngine.evaluate(days: [])
    @State private var loadedKey = ""

    /// Days plotted: the chronic window, which is what "fitness" averages over.
    private static let plottedDays = TrainingLoadEngine.Configuration.standard.establishedDays
    private static let minimumDays = TrainingLoadEngine.Configuration.standard.minimumDays

    var body: some View {
        // The original card's fingerprint, so both recompute on exactly the same changes.
        let key = TrainingLoadCard.modelKey(for: repo.days)
        JohanCard {
            VStack(alignment: .leading, spacing: 12) {
                JohanOverline(String(localized: "Training Load"))
                if loadedKey.isEmpty {
                    Color.clear.frame(height: 120)
                } else if let latest = result.points.last {
                    available(latest)
                } else {
                    Text("Needs \(Self.minimumDays)+ consecutive days of Effort to begin. \(result.contiguousDays) so far.")
                        .font(.system(.footnote)).foregroundStyle(JohanTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: key) {
            let loads = repo.days.map { TrainingLoadEngine.DailyLoad(day: $0.day, load: $0.strain) }
            result = TrainingLoadEngine.evaluate(days: loads)
            loadedKey = key
        }
    }

    private func display(_ stored: Double) -> Double { UnitFormatter.effortValue(stored, scale: .whoop) }

    @ViewBuilder
    private func available(_ latest: TrainingLoadEngine.Point) -> some View {
        let points = Array(result.points.suffix(Self.plottedDays))
        let form = display(latest.balance)
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(String(format: "%+.1f", form)).johanNumberFont(26).foregroundStyle(JohanTheme.textPrimary)
            Text("Form").font(.system(.caption)).foregroundStyle(JohanTheme.textSecondary)
            Spacer()
        }
        Text(Self.formText(form))
            .font(.system(.footnote)).foregroundStyle(JohanTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        Lines(fitness: points.map(\.chronicLoad), fatigue: points.map(\.acuteLoad))
            .frame(height: 96)
            .accessibilityHidden(true)
        HStack(spacing: 18) {
            figure(String(localized: "Fitness · 42 days"), display(latest.chronicLoad), JohanTheme.recoveryYellow)
            figure(String(localized: "Fatigue · 7 days"), display(latest.acuteLoad), JohanTheme.strainBlue)
            Spacer(minLength: 0)
        }
        if result.state == .building {
            Text("Building — \(result.contiguousDays) of \(Self.plottedDays) days")
                .font(.system(.caption)).foregroundStyle(JohanTheme.textTertiary)
        }
    }

    /// What the sign of form means, in words. Form is fitness minus fatigue, so its sign says only whether
    /// the last week ran above or below the six-week level; no threshold is implied.
    static func formText(_ form: Double) -> String {
        if form <= -0.05 { return String(localized: "Your last 7 days were harder than your 6-week level.") }
        if form >= 0.05 { return String(localized: "Your last 7 days were lighter than your 6-week level.") }
        return String(localized: "Your last 7 days match your 6-week level.")
    }

    private func figure(_ title: String, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.system(.caption)).foregroundStyle(JohanTheme.textSecondary)
            }
            Text(String(format: "%.1f", value)).johanNumberFont(20)
        }
        .accessibilityElement(children: .combine)
    }

    /// Both series on one shared vertical scale, so the gap between the lines is the form.
    private struct Lines: View {
        let fitness: [Double]
        let fatigue: [Double]

        var body: some View {
            let all = fitness + fatigue
            let lo = all.min() ?? 0, hi = all.max() ?? 1
            ZStack {
                Line(values: fatigue, lo: lo, hi: hi)
                    .stroke(JohanTheme.strainBlue, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                Line(values: fitness, lo: lo, hi: hi)
                    .stroke(JohanTheme.recoveryYellow, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private struct Line: Shape {
        let values: [Double]
        let lo: Double
        let hi: Double

        func path(in rect: CGRect) -> Path {
            var p = Path()
            guard values.count >= 2 else { return p }
            let span = max(hi - lo, 0.001)
            for (i, v) in values.enumerated() {
                let pt = CGPoint(x: rect.width * CGFloat(i) / CGFloat(values.count - 1),
                                 y: rect.height * (1 - CGFloat((v - lo) / span)))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            return p
        }
    }
}
#endif

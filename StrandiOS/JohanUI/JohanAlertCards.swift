#if os(iOS)
import SwiftUI
import StrandDesign

/// JohanUI twin of the original Today's `HealthAlertBanner`: the same published `AppModel.healthAlert`
/// and the same `localizedHealthAlertCopy`, so both Today variants state one fact in one wording.
/// Observes `AppModel` in its own view, so the ~1 Hz live stream re-renders this card and not Home.
/// Renders nothing while there is no alert.
struct JohanHealthAlertCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let alert = model.healthAlert {
            let copy = localizedHealthAlertCopy(alert)
            JohanCard {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(.body, weight: .bold))
                        .foregroundStyle(JohanTheme.recoveryYellow)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(JohanTheme.recoveryYellow.opacity(0.16)))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Early warning").font(.system(.headline)).foregroundStyle(JohanTheme.textPrimary)
                        Text(copy)
                            .font(.system(.footnote)).foregroundStyle(JohanTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
            }
            .accessibilityElement(children: .combine)
            .transition(.opacity)
        }
    }
}

/// JohanUI twin of `StressCheckInCard`, on Today instead of inside Breathe. It reads the shared
/// `StressNudgeCenter` the detector posts to, so a nudge answered here is gone from Breathe too.
/// The check-in is opt-in (`BiofeedbackPrefs.checkInEnabled`, switched on in Breathe); while it is off
/// the detector never posts and this renders nothing.
struct JohanStressCheckInCard: View {
    @Environment(\.stressNudgeCenter) private var center

    var body: some View {
        if let center { Card(center: center) }
    }

    private struct Card: View {
        @ObservedObject var center: StressNudgeCenter
        @State private var showBreathe = false

        var body: some View {
            Group {
                if center.pending != nil { card }
            }
            .sheet(isPresented: $showBreathe) {
                NavigationStack {
                    BreathingView()
                        .background(JohanTheme.background.ignoresSafeArea())
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Done") { showBreathe = false }
                            }
                        }
                }
            }
        }

        private var card: some View {
            JohanCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "wind")
                            .font(.system(.body, weight: .bold))
                            .foregroundStyle(JohanTheme.sleepViolet)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(JohanTheme.sleepViolet.opacity(0.16)))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Stress check-in").font(.system(.headline)).foregroundStyle(JohanTheme.textPrimary)
                            Text("Your HRV dipped while you were still. Want a minute to breathe?")
                                .font(.system(.caption)).foregroundStyle(JohanTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 10) {
                        Button {
                            // Breathe starts the one-minute cue itself once it is on screen.
                            center.requestCue()
                            showBreathe = true
                        } label: {
                            Label("Breathe now", systemImage: "wind")
                                .font(.system(.subheadline, weight: .semibold))
                                .foregroundStyle(JohanTheme.background)
                                .frame(maxWidth: .infinity).padding(.vertical, 11)
                                .background(Capsule().fill(JohanTheme.sleepViolet))
                        }
                        .buttonStyle(JohanPressStyle())
                        Button {
                            withAnimation(JohanTheme.Motion.cardIn) { center.dismiss() }
                        } label: {
                            Text("Not now")
                                .font(.system(.subheadline, weight: .semibold))
                                .foregroundStyle(JohanTheme.textPrimary)
                                .frame(maxWidth: .infinity).padding(.vertical, 11)
                                .background(Capsule().strokeBorder(JohanTheme.cardBorder))
                        }
                        .buttonStyle(JohanPressStyle())
                    }
                    Button {
                        BiofeedbackPrefs.checkInEnabled = false
                        withAnimation(JohanTheme.Motion.cardIn) { center.dismiss() }
                    } label: {
                        Text("Turn off")
                            .font(.system(.caption, weight: .semibold))
                            .foregroundStyle(JohanTheme.textTertiary)
                    }
                    .buttonStyle(JohanPressStyle())
                }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.97)))
        }
    }
}
#endif

import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

typealias PyramidState = PyramidActivityAttributes.ContentState

struct PyramidLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PyramidActivityAttributes.self) { context in
            LockScreenView(state: context.state, attributes: context.attributes, isStale: context.isStale)
                .activityBackgroundTint(Theme.graphite)
                .activitySystemActionForegroundColor(Theme.chalk)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(headline(state, total: context.attributes.totalSteps, isStale: context.isStale))
                            .font(.system(size: 15, weight: .semibold).width(.condensed))
                            .foregroundStyle(Theme.darkMute)
                        DetailLine(state: state)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    BigValue(state: state, size: 34)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ActionButton(state: state)
                        .padding(.top, 4)
                }
            } compactLeading: {
                Image(systemName: state.phase == .rest ? "timer" : "figure.strengthtraining.traditional")
                    .foregroundStyle(state.phase == .rest ? Theme.lightBlue : Theme.red)
            } compactTrailing: {
                CompactValue(state: state)
            } minimal: {
                CompactValue(state: state)
            }
            .keylineTint(Theme.red)
        }
    }
}

private func headline(_ s: PyramidState, total: Int, isStale: Bool) -> String {
    switch s.phase {
    case .work: "STEP \(s.stepNumber) OF \(total)"
    case .rest:
        // With named exercises the next step's split is shown on its own line.
        (isStale ? "REST OVER · NEXT" : "REST · NEXT") + (s.detail == nil ? " \(Format.reps(s.reps).uppercased())" : " STEP")
    case .done: "PYRAMID COMPLETE"
    }
}

struct LockScreenView: View {
    let state: PyramidState
    let attributes: PyramidActivityAttributes
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline(state, total: attributes.totalSteps, isStale: isStale))
                        .font(.system(size: 15, weight: .semibold).width(.condensed))
                        .foregroundStyle(Theme.darkMute)
                    BigValue(state: state, size: 46)
                    DetailLine(state: state)
                }
                Spacer(minLength: 0)
                ActionButton(state: state)
                    .frame(maxWidth: 150)
            }
            if state.phase == .rest, let start = state.restStart, let end = state.restEnd, start < end {
                ProgressView(timerInterval: start...end, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(Theme.lightBlue)
            }
        }
        .padding(16)
    }
}

/// Reps to do, the rest countdown (drawn by iOS from the end time), or total reps.
struct BigValue: View {
    let state: PyramidState
    let size: CGFloat

    var body: some View {
        switch state.phase {
        case .work:
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(state.reps)").font(Theme.number(size)).foregroundStyle(Theme.red)
                Text(state.reps == 1 ? "rep" : "reps").font(Theme.heading(size * 0.4)).foregroundStyle(Theme.chalk)
            }
        case .rest:
            if let start = state.restStart, let end = state.restEnd, start < end {
                Text(timerInterval: start...end, countsDown: true)
                    .font(Theme.number(size))
                    .foregroundStyle(Theme.lightBlue)
                    .multilineTextAlignment(.trailing)
            }
        case .done:
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(state.totalReps)").font(Theme.number(size)).foregroundStyle(Theme.chalk)
                Text("reps").font(Theme.heading(size * 0.4)).foregroundStyle(Theme.darkMute)
            }
        }
    }
}

struct CompactValue: View {
    let state: PyramidState

    var body: some View {
        switch state.phase {
        case .work:
            Text(state.compactReps)
                .font(Theme.heading(17))
                .foregroundStyle(Theme.red)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: 52)
        case .rest:
            if let start = state.restStart, let end = state.restEnd, start < end {
                Text(timerInterval: start...end, countsDown: true)
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.lightBlue)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 44)
            }
        case .done:
            Image(systemName: "checkmark")
                .foregroundStyle(Theme.chalk)
        }
    }
}

/// Complete step / Skip rest. Runs in the app without unlocking the phone.
struct ActionButton: View {
    let state: PyramidState

    var body: some View {
        switch state.phase {
        case .work:
            Button(intent: CompleteStepIntent()) {
                Text("Complete step")
                    .font(Theme.heading(19))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.red)
        case .rest:
            Button(intent: SkipRestIntent()) {
                Text("Skip rest")
                    .font(Theme.heading(19))
                    .foregroundStyle(Theme.graphite)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.lightBlue)
        case .done:
            EmptyView()
        }
    }
}

/// The exercise split for the step to do or the next one, e.g. "2 pull-ups + 2 burpees".
struct DetailLine: View {
    let state: PyramidState

    var body: some View {
        if state.phase != .done, let detail = state.detail {
            Text(detail)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.chalk)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
    }
}

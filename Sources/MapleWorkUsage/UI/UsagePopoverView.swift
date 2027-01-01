import MapleWorkUsageKit
import SwiftUI

@MainActor
struct UsagePopoverView: View {
    @ObservedObject var model: UsageModel
    @AppStorage(RefreshInterval.storageKey) private var refreshIntervalSeconds = RefreshInterval.defaultValue.rawValue
    let onRefresh: () -> Void
    let onQuit: () -> Void
    let onScheduleChange: () -> Void

    var body: some View {
        Group {
            if let fixedNow = model.fixedNow {
                content(now: fixedNow)
            } else {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    content(now: context.date)
                }
            }
        }
        .padding(Space.xl)
        .frame(width: Space.popoverWidth, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .gridArea("popover", inset: Space.xl)
    }

    private func content(now: Date) -> some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            header
                .gridProbe("header", area: "popover")

            switch model.state {
            case .loading:
                loadingBlock
                    .gridProbe("status", area: "popover")
            case .loaded(let snapshot):
                loadedBlocks(snapshot: snapshot, now: now)
            case .failed(let error):
                errorBlock(error)
                    .gridProbe("error", area: "popover")
            }

            footer(now: now)
                .gridProbe("footer", area: "popover")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Space.sm) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text("Maple Work")
                    .font(TypeScale.header)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(TypeScale.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: Space.sm)
            if let planName = loadedSnapshot?.planName {
                Text(planName)
                    .font(TypeScale.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, Space.sm)
                    .padding(.vertical, Space.xxs)
                    .background(.quaternary, in: Capsule())
                    .accessibilityLabel("Plan \(planName)")
            }
        }
    }

    @ViewBuilder
    private func loadedBlocks(snapshot: UsageSnapshot, now: Date) -> some View {
        metrics(snapshot)
            .gridProbe("metrics", area: "popover")

        UsageBar(fraction: snapshot.usedPercent / 100, percentText: UsageFormatting.percent(snapshot.usedPercent))
            .gridProbe("progress", area: "popover")

        resetBlock(snapshot, now: now)
            .gridProbe("reset", area: "popover")
    }

    private func metrics(_ snapshot: UsageSnapshot) -> some View {
        HStack(alignment: .top, spacing: Space.lg) {
            MetricColumn(
                label: "Used",
                percent: UsageFormatting.percent(snapshot.usedPercent),
                detail: UsageFormatting.balanceDetail(amount: snapshot.usedAmount, unit: snapshot.unit)
            )

            Divider()
                .frame(height: Space.metricDividerHeight)

            MetricColumn(
                label: "Left",
                percent: UsageFormatting.percent(snapshot.remainingPercent),
                detail: UsageFormatting.balanceDetail(amount: snapshot.remainingAmount, unit: snapshot.unit)
            )
        }
    }

    private func resetBlock(_ snapshot: UsageSnapshot, now: Date) -> some View {
        let localReset = (model.lastAttempt ?? now)
            .addingTimeInterval(snapshot.secondsUntilReset)
        return VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                Text("Resets in")
                    .font(TypeScale.callout)
                    .foregroundStyle(.secondary)
                Spacer(minLength: Space.sm)
                Text(UsageFormatting.countdown(to: localReset, now: now))
                    .font(TypeScale.resetValue)
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                Text(UsageFormatting.resetDate(localReset))
                    .font(TypeScale.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var loadingBlock: some View {
        HStack(spacing: Space.sm) {
            ProgressView()
                .controlSize(.small)
            Text("Reading usage from Maple Agent…")
                .font(TypeScale.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: Space.metricDividerHeight, alignment: .leading)
    }

    private func errorBlock(_ error: UsageError) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(spacing: Space.sm) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text(error.title)
                    .font(TypeScale.header)
                    .foregroundStyle(.primary)
            }
            Text(error.message)
                .font(TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: Space.metricDividerHeight, alignment: .topLeading)
    }

    private func footer(now: Date) -> some View {
        VStack(spacing: Space.md) {
            HStack(spacing: Space.sm) {
                Text("Check every")
                    .font(TypeScale.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: Space.sm)
                Picker("Check frequency", selection: $refreshIntervalSeconds) {
                    ForEach(RefreshInterval.allCases) { interval in
                        Text(interval.title).tag(interval.rawValue)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .frame(width: 148, alignment: .trailing)
                .onChange(of: refreshIntervalSeconds) { _, _ in
                    onScheduleChange()
                }
            }
            Divider()
            HStack(spacing: Space.sm) {
                Text(footerStatus(now: now))
                    .font(TypeScale.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: Space.sm)

                Button(action: onRefresh) {
                    Group {
                        if model.isRefreshing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .frame(width: Space.lg, height: Space.lg)
                }
                .buttonStyle(.borderless)
                .disabled(model.isRefreshing)
                .keyboardShortcut("r", modifiers: .command)
                .help("Refresh usage")
                .accessibilityLabel("Refresh usage")

                Button("Quit", action: onQuit)
                    .buttonStyle(.borderless)
                    .font(TypeScale.button)
                    .keyboardShortcut("q", modifiers: .command)
                    .help("Quit Maple Work Usage")
            }
        }
    }

    private func footerStatus(now: Date) -> String {
        switch model.state {
        case .loading:
            return model.lastAttempt == nil ? "Not updated yet" : "Updating…"
        case .loaded:
            return UsageFormatting.updatedText(lastAttempt: model.lastAttempt, now: now)
        case .failed:
            return "Couldn’t update"
        }
    }

    private var loadedSnapshot: UsageSnapshot? {
        if case .loaded(let snapshot) = model.state { return snapshot }
        return nil
    }

    private var subtitle: String {
        if let snapshot = loadedSnapshot {
            return "\(snapshot.windowLabel) usage"
        }
        return "Plan usage"
    }
}

private struct MetricColumn: View {
    let label: String
    let percent: String
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(label)
                .font(TypeScale.metricLabel)
                .foregroundStyle(.secondary)
            Text(percent)
                .font(TypeScale.hero)
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let detail {
                Text(detail)
                    .font(TypeScale.metricDetail)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        if let detail {
            return "\(label): \(percent), \(detail)"
        }
        return "\(label): \(percent)"
    }
}

private struct UsageBar: View {
    let fraction: Double
    let percentText: String

    var body: some View {
        GeometryReader { proxy in
            let clamped = min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.quaternary)
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: proxy.size.width * clamped)
            }
        }
        .frame(height: Space.progressHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Usage")
        .accessibilityValue("\(percentText) used")
    }
}

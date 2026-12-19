import SwiftUI
import AppKit
import ServiceManagement
import AXSwift

enum SettingsMetrics {
    static let horizontalPadding: CGFloat = 20
    static let sectionSpacing: CGFloat = 16
    static let cardCornerRadius: CGFloat = 12
    static let rowHorizontalPadding: CGFloat = 14
    static let rowVerticalPadding: CGFloat = 10
    static let iconBoxSize: CGFloat = 22
    static let appIconSize: CGFloat = 28
    static let iconSpacing: CGFloat = 10
    static let dividerLeadingInset: CGFloat = rowHorizontalPadding + iconBoxSize + iconSpacing
    static let appDividerLeadingInset: CGFloat = rowHorizontalPadding + appIconSize + iconSpacing
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var loginItems: LoginItemService
    @ObservedObject var runtime: RuntimeStatus

    private let delayPresets = [1, 2, 5, 10]
    @State private var delayText = ""
    @FocusState private var isDelayFieldFocused: Bool

    private var appVersion: String? {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    }

    private var ruleSummary: String {
        let count = settings.applicationPaths.count
        let delay = "\(settings.closeDelay)s"
        switch settings.ruleMode {
        case .excludeApps:
            if count == 0 {
                return "Quits all apps after \(delay)"
            }
            return "Quits all apps except \(count) listed after \(delay)"
        case .includeApps:
            if count == 0 {
                return "No apps set to auto-quit"
            }
            let quittingCount = settings.applicationPaths.filter {
                settings.quitAction(for: $0) != .keepRunning
            }.count
            if quittingCount == 0 {
                return "All \(count) listed apps kept in background"
            }
            if quittingCount < count {
                return "Quits \(quittingCount) of \(count) listed apps after \(delay)"
            }
            let noun = count == 1 ? "app" : "apps"
            return "Quits only \(count) listed \(noun) after \(delay)"
        }
    }

    private var menuBarDescription: String {
        if !settings.showMenuBarIcon && !runtime.accessibilityGranted {
            return "Stays visible until Accessibility is granted"
        }
        if !settings.showMenuBarIcon {
            return "Reopen Swift Quit anytime to view Settings"
        }
        return "Check status and access Settings from the menu bar"
    }

    private var ruleModeDescription: String {
        switch settings.ruleMode {
        case .excludeApps:
            return "Quit every app except those listed below"
        case .includeApps:
            return "Quit only the apps listed below"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBanner
                .padding(.horizontal, SettingsMetrics.horizontalPadding)
                .padding(.top, 10)
                .padding(.bottom, 12)

            Divider()
                .opacity(0.65)

            ScrollView {
                VStack(alignment: .leading, spacing: SettingsMetrics.sectionSpacing) {
                    if !runtime.accessibilityGranted {
                        accessibilityCallout
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    generalSection

                    automaticQuittingSection

                    ApplicationsSection(settings: settings)
                }
                .padding(.horizontal, SettingsMetrics.horizontalPadding)
                .padding(.vertical, 14)
                .animation(.easeOut(duration: 0.18), value: runtime.accessibilityGranted)
            }

            Divider()
                .opacity(0.65)

            footerBar
                .padding(.horizontal, SettingsMetrics.horizontalPadding)
                .padding(.vertical, 10)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 500, minHeight: 560)
        .onAppear {
            delayText = String(settings.closeDelay)
            DispatchQueue.main.async {
                isDelayFieldFocused = false
                NSApp.keyWindow?.makeFirstResponder(nil)
            }
        }
        .onChange(of: settings.closeDelay) { _, newValue in
            if !isDelayFieldFocused {
                delayText = String(newValue)
            }
        }
        .onChange(of: isDelayFieldFocused) { _, focused in
            if !focused {
                commitDelayText()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginItems.refresh()
        }
        .alert("Login Item", isPresented: Binding(
            get: { loginItems.errorMessage != nil },
            set: { if !$0 { loginItems.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { loginItems.errorMessage = nil }
        } message: {
            Text(loginItems.errorMessage ?? "")
        }
    }

    // MARK: - Header

    private var headerBanner: some View {
        HStack(alignment: .center, spacing: 12) {
            Image("Icon256")
                .resizable()
                .interpolation(.high)
                .frame(width: 44, height: 44)
                .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Swift Quit")
                        .font(.system(size: 17, weight: .semibold))
                    if let version = appVersion, !version.isEmpty {
                        Text(version)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.tertiary)
                    }
                }

                Text("Quits apps after closing their last window")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            statusBadge
        }
    }

    private var statusBadge: some View {
        let isActive = runtime.accessibilityGranted && runtime.message == "Automatic quitting is active"
        let isError = runtime.accessibilityGranted && runtime.message == "Unable to monitor windows"
        let tint: Color = isActive ? .green : (isError ? .red : (runtime.accessibilityGranted ? .secondary : .orange))
        let label: String = isActive ? "Active" : (isError ? "Error" : (runtime.accessibilityGranted ? runtime.message : "Permission Needed"))

        return HStack(spacing: 5) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(isActive ? Color.primary.opacity(0.75) : tint)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(tint.opacity(0.1), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(tint.opacity(0.24), lineWidth: 0.75)
        )
        .help(runtime.message)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Status: \(runtime.message)")
    }

    // MARK: - Accessibility Callout

    private var accessibilityCallout: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "exclamationmark.shield.fill")
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.orange)
                .frame(width: SettingsMetrics.iconBoxSize, height: SettingsMetrics.iconBoxSize)

            VStack(alignment: .leading, spacing: 2) {
                Text("Accessibility access required")
                    .font(.subheadline.weight(.semibold))
                Text("Needed to detect when an app closes its last window.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Button("Grant Access…") {
                _ = AXSwift.checkIsProcessTrusted(prompt: true)
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
        .padding(.vertical, 10)
        .background(
            Color.orange.opacity(0.08),
            in: RoundedRectangle(cornerRadius: SettingsMetrics.cardCornerRadius, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: SettingsMetrics.cardCornerRadius, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.24), lineWidth: 1)
        )
    }

    // MARK: - General Section

    private var generalSection: some View {
        SettingsCard(title: "General") {
            VStack(spacing: 0) {
                SettingsRow(
                    symbol: "power",
                    title: "Launch at login",
                    subtitle: loginItems.detail,
                    subtitleIsWarning: loginItems.status == .requiresApproval || loginItems.status == .notFound
                ) {
                    Toggle("", isOn: Binding(get: { loginItems.isRegistered }, set: loginItems.setEnabled))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .accessibilityLabel("Launch at login")
                        .accessibilityValue(loginItems.isRegistered ? "On" : "Off")
                }

                if loginItems.status == .requiresApproval {
                    HStack {
                        Spacer()
                        Button("Open Login Items…") {
                            SMAppService.openSystemSettingsLoginItems()
                        }
                        .controlSize(.small)
                    }
                    .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
                    .padding(.bottom, SettingsMetrics.rowVerticalPadding)
                }

                cardDivider

                SettingsRow(
                    symbol: "menubar.rectangle",
                    title: "Show menu bar icon",
                    subtitle: menuBarDescription,
                    subtitleIsWarning: !settings.showMenuBarIcon && !runtime.accessibilityGranted
                ) {
                    Toggle("", isOn: $settings.showMenuBarIcon)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .accessibilityLabel("Show menu bar icon")
                }
            }
        }
    }

    // MARK: - Automatic Quitting Section

    private var automaticQuittingSection: some View {
        SettingsCard(title: "Automatic Quitting") {
            VStack(spacing: 0) {
                quitDelayRow

                cardDivider

                applyToRow
            }
        }
    }

    private var quitDelayRow: some View {
        HStack(alignment: .top, spacing: SettingsMetrics.iconSpacing) {
            Image(systemName: "timer")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: SettingsMetrics.iconBoxSize, height: SettingsMetrics.iconBoxSize)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Quit delay")
                            .font(.body)
                        Text("Wait after the last window closes")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 8)

                    HStack(spacing: 6) {
                        TextField("", text: $delayText)
                            .focused($isDelayFieldFocused)
                            .multilineTextAlignment(.center)
                            .monospacedDigit()
                            .frame(width: 56)
                            .textFieldStyle(.roundedBorder)
                            .labelsHidden()
                            .onSubmit(commitDelayText)
                            .accessibilityLabel("Delay in seconds")

                        Text("s")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Stepper("", value: Binding(
                            get: { settings.closeDelay },
                            set: { updateDelay($0) }
                        ), in: 1...300)
                        .labelsHidden()
                        .accessibilityLabel("Adjust quit delay")
                    }
                }

                HStack(spacing: 4) {
                    ForEach(delayPresets, id: \.self) { preset in
                        DelayPresetButton(
                            seconds: preset,
                            isSelected: settings.closeDelay == preset
                        ) {
                            updateDelay(preset)
                        }
                    }
                }
                .padding(2)
                .background(
                    Color.primary.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
            }
        }
        .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
        .padding(.vertical, SettingsMetrics.rowVerticalPadding)
    }

    private var applyToRow: some View {
        HStack(alignment: .center, spacing: SettingsMetrics.iconSpacing) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: SettingsMetrics.iconBoxSize, height: SettingsMetrics.iconBoxSize)

            VStack(alignment: .leading, spacing: 2) {
                Text("Apply to")
                    .font(.body)
                Text(ruleModeDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            Picker("Apply to", selection: $settings.ruleMode) {
                Text("Except Listed").tag(AppSettings.RuleMode.excludeApps)
                Text("Only Listed").tag(AppSettings.RuleMode.includeApps)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
        .padding(.vertical, SettingsMetrics.rowVerticalPadding)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 12) {
            Text(ruleSummary)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
                .lineLimit(1)

            Spacer(minLength: 8)

            Button("Quit Swift Quit") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .help("Quit Swift Quit (⌘Q)")
        }
    }

    private var cardDivider: some View {
        Divider()
            .padding(.leading, SettingsMetrics.dividerLeadingInset)
            .opacity(0.6)
    }

    private func updateDelay(_ value: Int) {
        let clamped = max(1, min(300, value))
        withAnimation(.easeOut(duration: 0.14)) {
            settings.closeDelay = clamped
        }
        delayText = String(clamped)
    }

    private func commitDelayText() {
        let digits = delayText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let parsed = Int(digits) {
            updateDelay(parsed)
        } else {
            delayText = String(settings.closeDelay)
        }
    }
}

// MARK: - Delay Preset Pill

private struct DelayPresetButton: View {
    let seconds: Int
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text("\(seconds)s")
                .font(.caption.weight(isSelected ? .semibold : .medium))
                .monospacedDigit()
                .foregroundStyle(isSelected ? Color.accentColor : (isHovering ? Color.primary : Color.secondary))
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(backgroundShape)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
        .accessibilityLabel("Set quit delay to \(seconds) seconds")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var backgroundShape: some View {
        if isSelected {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(0.06), radius: 1, y: 0.5)
        } else if isHovering {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        } else {
            Color.clear
        }
    }
}

// MARK: - Shared Settings Primitives

struct SettingsCard<Content: View, HeaderTrailing: View>: View {
    let title: String
    var count: Int? = nil
    @ViewBuilder let headerTrailing: HeaderTrailing
    @ViewBuilder let content: Content

    init(
        title: String,
        count: Int? = nil,
        @ViewBuilder headerTrailing: () -> HeaderTrailing,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.count = count
        self.headerTrailing = headerTrailing()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center, spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                if let count, count > 0 {
                    Text("\(count)")
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Color.primary.opacity(0.07), in: Capsule())
                        .contentTransition(.numericText())
                }

                Spacer(minLength: 8)

                headerTrailing
            }
            .padding(.horizontal, 2)

            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    Color(nsColor: .controlBackgroundColor),
                    in: RoundedRectangle(cornerRadius: SettingsMetrics.cardCornerRadius, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: SettingsMetrics.cardCornerRadius, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.75)
                )
        }
    }
}

extension SettingsCard where HeaderTrailing == EmptyView {
    init(
        title: String,
        count: Int? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.init(title: title, count: count, headerTrailing: { EmptyView() }, content: content)
    }
}

struct SettingsRow<Accessory: View>: View {
    let symbol: String
    let title: String
    var subtitle: String? = nil
    var subtitleIsWarning: Bool = false
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(alignment: .center, spacing: SettingsMetrics.iconSpacing) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: SettingsMetrics.iconBoxSize, height: SettingsMetrics.iconBoxSize)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(subtitleIsWarning ? Color.orange : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 12)

            accessory
        }
        .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
        .padding(.vertical, SettingsMetrics.rowVerticalPadding)
    }
}

import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers

struct ApplicationsSection: View {
    @ObservedObject var settings: AppSettings
    @State private var searchText = ""
    @State private var isDropTargeted = false
    @State private var confirmClearAll = false
    @FocusState private var isSearchFocused: Bool

    private var sectionTitle: String {
        settings.ruleMode == .excludeApps ? "Excluded Applications" : "Included Applications"
    }

    private var filteredPaths: [String] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return settings.applicationPaths }
        return settings.applicationPaths.filter { path in
            let name = FileManager.default.displayName(atPath: path)
            return name.localizedCaseInsensitiveContains(trimmed)
                || path.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            SettingsCard(
                title: sectionTitle,
                count: settings.applicationPaths.count
            ) {
                HStack(spacing: 8) {
                    if settings.applicationPaths.count > 1 {
                        Button("Clear…") {
                            confirmClearAll = true
                        }
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .help("Remove all applications from this list")
                    }

                    Button(action: addApplications) {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Add…")
                                .font(.caption.weight(.medium))
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            } content: {
                VStack(spacing: 0) {
                    if settings.applicationPaths.isEmpty {
                        emptyState
                    } else {
                        if settings.applicationPaths.count > 4 {
                            searchBar
                            Divider().opacity(0.55)
                        }

                        if filteredPaths.isEmpty {
                            VStack(spacing: 6) {
                                Text("No matching applications")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.secondary)
                                Button("Clear Filter") {
                                    searchText = ""
                                }
                                .buttonStyle(.link)
                                .font(.caption)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                        } else {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(filteredPaths.enumerated()), id: \.element) { index, path in
                                    ApplicationRow(
                                        path: path,
                                        showQuitAction: settings.ruleMode == .includeApps,
                                        quitAction: settings.quitAction(for: path),
                                        onSelectQuitAction: { action in
                                            withAnimation(.easeOut(duration: 0.14)) {
                                                settings.setQuitAction(action, for: path)
                                            }
                                        },
                                        onRemove: {
                                            withAnimation(.easeOut(duration: 0.16)) {
                                                removeApplication(path)
                                            }
                                        }
                                    )
                                    if index < filteredPaths.count - 1 {
                                        Divider()
                                            .padding(.leading, SettingsMetrics.appDividerLeadingInset)
                                            .opacity(0.55)
                                    }
                                }
                            }
                            .accessibilityLabel("Application rules")
                        }
                    }
                }
                .overlay(dropOverlay)
                .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: handleDrop)
                .animation(.easeOut(duration: 0.14), value: isDropTargeted)
            }

            HStack(spacing: 4) {
                Text("System background permissions are managed in")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button {
                    SMAppService.openSystemSettingsLoginItems()
                } label: {
                    Text("Login Items & Extensions…")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.primary.opacity(0.85))
                        .underline()
                }
                .buttonStyle(.plain)
                .help("Open System Settings → General → Login Items & Extensions")
            }
            .padding(.horizontal, 4)
        }
        .confirmationDialog(
            "Remove all \(settings.applicationPaths.count) applications?",
            isPresented: $confirmClearAll,
            titleVisibility: .visible
        ) {
            Button("Clear All", role: .destructive) {
                withAnimation(.easeOut(duration: 0.16)) {
                    settings.clearApplications()
                    searchText = ""
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    @ViewBuilder
    private var dropOverlay: some View {
        if isDropTargeted {
            ZStack {
                RoundedRectangle(cornerRadius: SettingsMetrics.cardCornerRadius, style: .continuous)
                    .fill(Color.accentColor.opacity(0.08))
                RoundedRectangle(cornerRadius: SettingsMetrics.cardCornerRadius, style: .continuous)
                    .strokeBorder(
                        Color.accentColor,
                        style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
                    )
                HStack(spacing: 6) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    Text("Drop apps to add")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    Color(nsColor: .controlBackgroundColor).opacity(0.92),
                    in: Capsule()
                )
            }
            .allowsHitTesting(false)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 7) {
            Image(systemName: settings.ruleMode == .excludeApps ? "app.badge.checkmark" : "plus.app")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.secondary)
                .padding(.bottom, 2)

            Text(settings.ruleMode == .excludeApps ? "No excluded applications" : "No included applications")
                .font(.subheadline.weight(.medium))

            Text("Drop apps here or choose them from Applications.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button(action: addApplications) {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Add Applications…")
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .padding(.top, 3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .padding(.horizontal, 16)
    }

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isSearchFocused ? Color.accentColor : Color.secondary)
            TextField("Filter applications", text: $searchText)
                .textFieldStyle(.plain)
                .font(.subheadline)
                .focused($isSearchFocused)
                .onKeyPress(.escape) {
                    if !searchText.isEmpty {
                        searchText = ""
                        return .handled
                    }
                    isSearchFocused = false
                    return .handled
                }
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear filter")
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Color.primary.opacity(0.045),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isSearchFocused ? Color.accentColor.opacity(0.6) : Color.clear,
                    lineWidth: 1.25
                )
        )
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private func addApplications() {
        let panel = NSOpenPanel()
        panel.title = "Choose Applications"
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.isVisible && !$0.isSheet }) else { return }
        panel.beginSheetModal(for: window) { response in
            guard response == .OK else { return }
            appendUniqueApplications(from: panel.urls)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let directURL = item as? URL {
                    url = directURL
                } else {
                    url = nil
                }
                guard let resolved = url?.standardizedFileURL,
                      resolved.pathExtension.lowercased() == "app" else { return }
                DispatchQueue.main.async {
                    appendUniqueApplications(from: [resolved])
                }
            }
        }
        return accepted
    }

    private func appendUniqueApplications(from urls: [URL]) {
        withAnimation(.easeOut(duration: 0.16)) {
            for url in urls {
                let path = url.path
                if !settings.applicationPaths.contains(path) {
                    settings.applicationPaths.append(path)
                }
            }
        }
    }

    private func removeApplication(_ path: String) {
        settings.removeApplication(at: path)
        if settings.applicationPaths.count <= 4 {
            searchText = ""
        }
    }
}

private struct ApplicationRow: View {
    let path: String
    let showQuitAction: Bool
    let quitAction: AppSettings.AppQuitAction
    let onSelectQuitAction: (AppSettings.AppQuitAction) -> Void
    let onRemove: () -> Void

    @State private var isHovering = false
    @State private var isRemoveHovering = false

    private var exists: Bool {
        FileManager.default.fileExists(atPath: path)
    }

    private var name: String {
        FileManager.default.displayName(atPath: path)
    }

    private var displayPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    var body: some View {
        HStack(spacing: SettingsMetrics.iconSpacing) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .interpolation(.high)
                .frame(width: SettingsMetrics.appIconSize, height: SettingsMetrics.appIconSize)
                .opacity(exists ? 1 : 0.5)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(exists ? Color.primary : Color.secondary)
                        .lineLimit(1)

                    if !exists {
                        Text("Not Found")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.12), in: Capsule())
                    }
                }

                Text(displayPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            if showQuitAction {
                Picker("When last window closes", selection: Binding(
                    get: { quitAction },
                    set: onSelectQuitAction
                )) {
                    ForEach(AppSettings.AppQuitAction.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 118)
                .help(quitAction.detail)
                .accessibilityLabel("Action for \(name)")
            }

            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isRemoveHovering ? Color.primary : Color.secondary)
                    .frame(width: 24, height: 24)
                    .background(
                        Circle()
                            .fill(isRemoveHovering ? Color.primary.opacity(0.1) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .opacity(isHovering || isRemoveHovering ? 1 : 0.45)
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.1)) {
                    isRemoveHovering = hovering
                }
            }
            .help("Remove \(name)")
            .accessibilityLabel("Remove \(name)")
        }
        .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
        .padding(.vertical, 8)
        .background(isHovering ? Color.primary.opacity(0.04) : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
        .contextMenu {
            if showQuitAction {
                Menu("When Last Window Closes") {
                    ForEach(AppSettings.AppQuitAction.allCases) { option in
                        Button {
                            onSelectQuitAction(option)
                        } label: {
                            HStack {
                                Text(option.title)
                                if option == quitAction {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
                Divider()
            }

            Button("Open Login Items & Extensions…") {
                SMAppService.openSystemSettingsLoginItems()
            }

            if exists {
                Button("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                }
            }

            Button("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(path, forType: .string)
            }

            Divider()

            Button("Remove", role: .destructive, action: onRemove)
        }
        .help(path)
        .accessibilityElement(children: .combine)
    }
}

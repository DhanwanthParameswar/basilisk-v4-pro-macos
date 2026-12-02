import SwiftUI

/// "A new version is available" with the release notes, and install progress once it starts.
struct UpdateSheet: View {
    let release: Updater.Release
    @State private var updater = Updater.shared
    @Environment(\.dismiss) private var dismiss

    private var busy: Bool {
        switch updater.state {
        case .downloading, .installing: true
        default: false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Basilisk \(release.version) is available").font(.title3.bold())
                    Text("You have \(Updater.currentVersion). Your settings stay on the mouse and in the app.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }

            ScrollView {
                Text(notes)
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(12)
            }
            .frame(height: 220)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))

            switch updater.state {
            case .downloading(let f):
                ProgressView("Downloading…", value: f).controlSize(.small)
            case .installing:
                ProgressView("Installing and relaunching…").controlSize(.small)
            default:
                EmptyView()
            }

            HStack {
                Button("Skip This Version") { updater.skip(release) }
                    .disabled(busy)
                Spacer()
                Button("Later") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(busy)
                Button(release.download == nil ? "Open Release Page" : "Install and Relaunch") {
                    Task { await updater.install(release) }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(busy)
            }
        }
        .padding(20)
        .frame(width: 500)
        .interactiveDismissDisabled(busy)
    }

    private var notes: AttributedString {
        let text = release.notes.isEmpty ? "No release notes." : release.notes
        return (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
}

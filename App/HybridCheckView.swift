import SwiftUI

/// Placeholder home screen: runs one prompt through `HybridAI` in each mode and shows which
/// model answered. Proves Firebase AI Logic, App Check and the on-device model end to end.
/// The real feature replaces this screen.
struct HybridCheckView: View {
    @State private var results: [Row] = []
    @State private var running = false

    private struct Row: Identifiable {
        let id = UUID()
        let mode: String
        let outcome: String
    }

    private static let instructions =
        "You help a commercial energy auditor. Answer in one short sentence."
    private static let prompt =
        "Name one thing to check on a rooftop air handler during an energy audit."

    var body: some View {
        Form {
            Section("Models") {
                LabeledContent("On device", value: HybridAI.onDeviceUnavailableReason ?? "available")
                LabeledContent("Cloud", value: HybridAI.cloudModelName)
            }
            Section {
                Button(running ? "Running..." : "Run check") {
                    Task { await run() }
                }
                .disabled(running)
            }
            ForEach(results) { row in
                Section(row.mode) {
                    Text(row.outcome).font(.callout)
                }
            }
        }
        .navigationTitle("Wattwalk")
    }

    private func run() async {
        running = true
        defer { running = false }
        results = []
        let modes: [(String, HybridAI.Mode)] = [
            ("Prefer on device", .preferOnDevice),
            ("On device only", .onDeviceOnly),
            ("Cloud only (Firebase AI Logic)", .cloudOnly),
        ]
        for (label, mode) in modes {
            let outcome: String
            do {
                let reply = try await HybridAI.respond(
                    to: Self.prompt, instructions: Self.instructions, mode: mode)
                var line = "[\(reply.source.rawValue)] \(reply.text)"
                if let reason = reply.fallbackReason { line += "\n(fell back: \(reason))" }
                outcome = line
            } catch {
                outcome = "Error: \(String(describing: error))"
            }
            results.append(Row(mode: label, outcome: outcome))
        }
    }
}

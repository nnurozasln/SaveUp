
import SwiftUI

// MARK: - Custom Savings Source

struct SavingsSource: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var createdAt = Date()
}

// MARK: - Source Manager

struct SavingsSourceView: View {

    @Environment(\.dismiss) private var dismiss

    @AppStorage("saveup_custom_sources_v1")
    private var storedSources: Data = Data()

    @State private var sources: [SavingsSource] = []
    @State private var sourceName = ""
    @State private var editingSource: SavingsSource?
    @State private var showEditor = false

    var onSelect: (SavingsSource) -> Void

    var body: some View {

        NavigationStack {

            List {

                Section("Your money sources") {

                    ForEach(sources) { source in

                        Button {

                            onSelect(source)
                            dismiss()

                        } label: {

                            HStack {

                                Image(systemName: "banknote")
                                    .foregroundStyle(.green)

                                Text(source.name)
                                    .foregroundStyle(.primary)

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {

                            Button(role: .destructive) {

                                sources.removeAll {
                                    $0.id == source.id
                                }

                                saveSources()

                            } label: {
                                Label("Delete", systemImage: "trash")
                            }

                            Button {

                                editingSource = source
                                sourceName = source.name
                                showEditor = true

                            } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                    }

                    Button {

                        editingSource = nil
                        sourceName = ""
                        showEditor = true

                    } label: {

                        Label(
                            "New source",
                            systemImage: "plus.circle.fill"
                        )
                        .foregroundStyle(.green)
                    }
                }

                Section {

                    Text(
                        "Create your own savings sources, such as family support, gifts or personal savings."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Money sources")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                loadSources()
            }
            .toolbar {

                ToolbarItem(placement: .cancellationAction) {

                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .primaryAction) {

                    Button {

                        editingSource = nil
                        sourceName = ""
                        showEditor = true

                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .alert(
                editingSource == nil
                    ? "New source"
                    : "Edit source",
                isPresented: $showEditor
            ) {

                TextField(
                    "Source name",
                    text: $sourceName
                )

                Button("Cancel", role: .cancel) {}

                Button("Save") {
                    createOrUpdateSource()
                }

            } message: {

                Text("Enter a name for your money source.")
            }
        }
    }

    private func loadSources() {

        sources = (
            try? JSONDecoder().decode(
                [SavingsSource].self,
                from: storedSources
            )
        ) ?? []
    }

    private func saveSources() {

        if let encoded = try? JSONEncoder().encode(sources) {
            storedSources = encoded
        }
    }

    private func createOrUpdateSource() {

        let name = sourceName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !name.isEmpty else { return }

        guard !sources.contains(where: {
            $0.name.lowercased() == name.lowercased()
            && $0.id != editingSource?.id
        }) else { return }

        if let editingSource,
           let index = sources.firstIndex(
               where: { $0.id == editingSource.id }
           ) {

            sources[index].name = name

        } else {

            sources.append(
                SavingsSource(name: name)
            )
        }

        saveSources()
    }
}

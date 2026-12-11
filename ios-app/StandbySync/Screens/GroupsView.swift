import SwiftUI

struct GroupsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if store.groups.isEmpty {
                        Text("No groups yet. Name one below to start.")
                            .font(.subheadline)
                            .foregroundStyle(SSTheme.dim)
                            .listRowBackground(SSTheme.card.opacity(0.4))
                    }
                    ForEach(store.groups) { group in
                        Button {
                            store.selectGroup(group.id)
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(group.name)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(SSTheme.text)
                                    Text("\(group.cols) × \(group.rows) · \(group.gap) pt gap")
                                        .font(.caption)
                                        .foregroundStyle(SSTheme.faint)
                                }
                                Spacer()
                                if store.activeGroupId == group.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(SSTheme.accent)
                                }
                            }
                        }
                        .listRowBackground(SSTheme.card.opacity(0.35))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                Task { await store.deleteGroup(group) }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text("Groups")
                } footer: {
                    Text("The active group is what the TV shows. With one group it is assigned automatically; with several, assign each TV in Devices.")
                        .font(.caption)
                }

                Section("New group") {
                    HStack {
                        TextField("Group name", text: $newName)
                            .textInputAutocapitalization(.words)
                            .submitLabel(.done)
                            .onSubmit(add)
                        Button("Add", action: add)
                            .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .listRowBackground(SSTheme.card.opacity(0.35))
                }
            }
            .scrollContentBackground(.hidden)
            .background(SSTheme.bg.ignoresSafeArea())
            .navigationTitle("Groups")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func add() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        newName = ""
        Task { await store.createGroup(name: name) }
    }
}

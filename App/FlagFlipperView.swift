import SwiftUI

struct FlagFlipperView: View {
  @ObservedObject private var access = AccessController.shared
  @StateObject private var store = FlagStore()
  @State private var search = ""
  @State private var changedOnly = false
  @State private var showingAddFlag = false

  private var visible: [FlagRecord] {
    store.records.filter { record in
      (!changedOnly || record.override == .on || record.override == .off)
        && (search.isEmpty || record.key.domain.localizedCaseInsensitiveContains(search)
          || record.key.name.localizedCaseInsensitiveContains(search))
    }
  }

  var body: some View {
    List {
      Section {
        Text(store.message)
          .font(.subheadline)
          .foregroundStyle(.secondary)
        if !access.isReady {
          Button("Prepare Access") { access.prepare() }
            .disabled(access.isWorking || !DeviceGate.isSupported)
          if access.isWorking { ProgressView(value: access.progress) }
          Text(access.message).font(.caption).foregroundStyle(.secondary)
        }
        if store.needsOwnershipRepair {
          Button("Repair Directory Ownership") { store.repairOwnership() }
            .disabled(!access.isReady)
        }
        Toggle("Show forced values only", isOn: $changedOnly)
      } header: {
        Text("FlagFlipper")
      } footer: {
        Text("System definitions: \(store.liveDomainCount) live domains. An unspecified default is not an effective-state reading.")
      }

      Section("Flags (\(visible.count))") {
        ForEach(visible) { record in
          flagRow(record)
        }
      }
    }
    .navigationTitle("FlagFlipper")
    .searchable(text: $search, prompt: "Flag or domain")
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("Add Flag", systemImage: "plus") { showingAddFlag = true }
          .disabled(!access.isReady || store.isBusy || store.needsOwnershipRepair)
          .accessibilityLabel("Add custom flag")
      }
      ToolbarItem(placement: .primaryAction) {
        Button("Refresh", systemImage: "arrow.clockwise") { store.refresh() }
      }
    }
    .sheet(isPresented: $showingAddFlag) {
      AddCustomFlagView(store: store)
    }
    .onAppear { store.refresh() }
    .onChange(of: access.isReady) { _, ready in if ready { store.refresh() } }
  }

  @ViewBuilder
  private func flagRow(_ record: FlagRecord) -> some View {
    HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(record.key.name).font(.body).textSelection(.enabled)
        Text(record.key.domain)
          .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
        Text("\(record.override.label) · Definition: \(record.defaultLabel)")
          .font(.caption2).foregroundStyle(.secondary)
        if let phase = record.developmentPhase {
          Text("Phase: \(phase)").font(.caption2).foregroundStyle(.tertiary)
        }
      }
      Spacer(minLength: 0)
      Menu {
        Button("Force On", systemImage: "checkmark.circle") {
          store.set(record.key, enabled: true)
        }
        Button("Force Off", systemImage: "xmark.circle") {
          store.set(record.key, enabled: false)
        }
        Button("Use Default", systemImage: "arrow.uturn.backward") {
          store.set(record.key, enabled: nil)
        }
      } label: {
        Image(systemName: record.override == .on ? "checkmark.circle.fill"
          : record.override == .off ? "xmark.circle.fill" : "ellipsis.circle")
          .font(.title3)
          .accessibilityLabel("Change \(record.key.domain) / \(record.key.name)")
      }
      .disabled(!access.isReady || store.isBusy || store.needsOwnershipRepair)
    }
    .padding(.vertical, 3)
  }
}

private struct AddCustomFlagView: View {
  @Environment(\.dismiss) private var dismiss
  @ObservedObject var store: FlagStore
  @ObservedObject private var access = AccessController.shared
  @State private var domain = ""
  @State private var name = ""
  @State private var enabled = true
  @State private var errorText: String?

  private var trimmedDomain: String {
    domain.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var trimmedName: String {
    name.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var canAdd: Bool {
    access.isReady && !store.isBusy && !store.needsOwnershipRepair
      && !trimmedDomain.isEmpty && !trimmedName.isEmpty
  }

  var body: some View {
    NavigationStack {
      Form {
        Section("Custom Flag") {
          TextField("Domain (for example: Global)", text: $domain)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
          TextField("Flag name", text: $name)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
          Picker("Initial override", selection: $enabled) {
            Text("Force On").tag(true)
            Text("Force Off").tag(false)
          }
          .pickerStyle(.segmented)
        }

        Section {
          Text("Writes an override entry to FeatureFlags/Domain/\(trimmedDomain.isEmpty ? "<domain>" : trimmedDomain).plist. The flag does not need an existing system definition.")
            .font(.caption)
            .foregroundStyle(.secondary)
          if let errorText {
            Text(errorText)
              .font(.caption)
              .foregroundStyle(.red)
          }
        }
      }
      .navigationTitle("Add Custom Flag")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Add") {
            guard store.addCustomFlag(
              domain: trimmedDomain, name: trimmedName, enabled: enabled
            ) else {
              errorText = store.message
              return
            }
            dismiss()
          }
          .disabled(!canAdd)
        }
      }
    }
  }
}

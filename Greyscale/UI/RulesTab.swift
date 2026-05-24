import SwiftUI
import GreyscaleCore

struct RulesTab: View {
    @EnvironmentObject var ruleStore: RuleStore
    @State private var selection: UUID?

    var body: some View {
        HSplitView {
            sidebar
                .frame(minWidth: 200, idealWidth: 220, maxWidth: 320)

            detail
                .frame(minWidth: 360)
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach(ruleStore.rules) { rule in
                    HStack(spacing: 8) {
                        Image(systemName: rule.isEnabled ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(rule.isEnabled ? Color.accentColor : .secondary)
                        Text(rule.name)
                            .lineLimit(1)
                            .foregroundStyle(rule.isEnabled ? .primary : .secondary)
                    }
                    .tag(rule.id)
                }
                .onMove { from, to in
                    ruleStore.rules.move(fromOffsets: from, toOffset: to)
                    ruleStore.save()
                }
            }

            Divider()

            HStack(spacing: 2) {
                Button {
                    let r = Rule(name: "New Rule")
                    ruleStore.add(r)
                    selection = r.id
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.borderless)
                .help("Add a new rule")
                .accessibilityLabel("Add rule")

                Button {
                    if let id = selection {
                        ruleStore.remove(id)
                        selection = nil
                    }
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.borderless)
                .disabled(selection == nil)
                .help("Remove the selected rule")
                .accessibilityLabel("Remove rule")

                Spacer()
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let id = selection, let binding = bindingFor(id) {
            RuleEditor(rule: binding)
        } else {
            emptyState
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "list.bullet.rectangle")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.secondary)
            if ruleStore.rules.isEmpty {
                Text("No rules yet")
                    .font(.headline)
                Text("Click the + button to create your first rule.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Text("Select a rule")
                    .font(.headline)
                Text("Choose a rule on the left to edit it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private func bindingFor(_ id: UUID) -> Binding<Rule>? {
        guard let idx = ruleStore.rules.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { ruleStore.rules[idx] },
            set: { newValue in ruleStore.rules[idx] = newValue; ruleStore.save() }
        )
    }
}

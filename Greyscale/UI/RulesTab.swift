import SwiftUI
import GreyscaleCore

struct RulesTab: View {
    @EnvironmentObject var ruleStore: RuleStore
    @State private var selection: UUID?

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading) {
                List(selection: $selection) {
                    ForEach(ruleStore.rules) { rule in
                        HStack {
                            Image(systemName: rule.isEnabled ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(rule.isEnabled ? Color.accentColor : .secondary)
                            Text(rule.name)
                        }
                        .tag(rule.id)
                    }
                    .onMove { from, to in
                        ruleStore.rules.move(fromOffsets: from, toOffset: to)
                        ruleStore.save()
                    }
                }
                .frame(width: 220)
                HStack {
                    Button {
                        let r = Rule(name: "New Rule")
                        ruleStore.add(r)
                        selection = r.id
                    } label: { Image(systemName: "plus") }
                    Button {
                        if let id = selection { ruleStore.remove(id); selection = nil }
                    } label: { Image(systemName: "minus") }
                        .disabled(selection == nil)
                    Spacer()
                }
            }

            Divider()

            if let id = selection,
               let binding = bindingFor(id) {
                RuleEditor(rule: binding)
                    .frame(maxWidth: .infinity)
            } else {
                VStack {
                    Spacer()
                    Text("Select a rule").foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func bindingFor(_ id: UUID) -> Binding<Rule>? {
        guard let idx = ruleStore.rules.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { ruleStore.rules[idx] },
            set: { newValue in ruleStore.rules[idx] = newValue; ruleStore.save() }
        )
    }
}

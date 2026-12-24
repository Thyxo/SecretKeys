// ClockPlus-indstillingerne: ens for låseskærmen og urskiverne.
import SwiftUI

struct ClockPlanSections: View {
    enum Place { case lock, watch }

    @Binding var plan: ClockPlan
    let place: Place

    private var time: Binding<Date> {
        Binding(get: { Calendar.current.date(bySettingHour: plan.fixed / 60 % 24, minute: plan.fixed % 60, second: 0, of: Date()) ?? Date() },
                set: { d in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                    plan.fixed = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                })
    }

    var body: some View {
        Section {
            Picker("Klokken", selection: Binding(get: { plan.kind }, set: { plan.setKind($0) })) {
                if place == .watch { Text("Som telefon").tag("lock") }
                Text("Forskudt").tag("offset")
                Text("Tidspunkt").tag("fixed")
                Text("Tilskueren").tag("typed")
            }
            .pickerStyle(.segmented)
            switch plan.kind {
            case "lock": EmptyView()
            case "fixed":
                DatePicker("Viser", selection: time, displayedComponents: .hourAndMinute)
                    .environment(\.locale, Locale(identifier: "da_DK"))
            case "typed":
                Picker("Klokkeslættet fra", selection: $plan.source) {
                    ForEach(ClockPlan.sources, id: \.id) { Text($0.name).tag($0.id) }
                }
            default:
                Stepper(value: $plan.offsetMin, in: -720...720) {
                    HStack {
                        Text(plan.offsetMin < 0 ? "Bagud" : "Forud")
                        Spacer()
                        Text("\(abs(plan.offsetMin)) min").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                HStack(spacing: 8) {
                    ForEach([-5, 2, 5, 10, 30], id: \.self) { m in
                        Button { plan.offsetMin = m } label: {
                            Text((m > 0 ? "+" : "−") + "\(abs(m))")
                                .font(.subheadline.weight(.medium).monospacedDigit())
                                .foregroundStyle(plan.offsetMin == m ? Color.black : .white)
                                .frame(maxWidth: .infinity, minHeight: 36)
                                .background(Capsule().fill(plan.offsetMin == m ? Color.orange : Color(white: 0.3)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if plan.kind != "lock" {
                Picker("Bagefter", selection: $plan.behavior) {
                    ForEach(ClockPlan.behaviors, id: \.id) { Text($0.name).tag($0.id) }
                }
            }
            if plan.kind != "lock", plan.needsDuration {
                Stepper("Over \(plan.durMin) min", value: $plan.durMin, in: 1...120)
            }
        } footer: {
            Text(help)
        }
        Section {
            Toggle(place == .lock ? "Nedtælling til rigtig tid" : "Rul til rigtig tid", isOn: $plan.roll)
            if plan.roll {
                ValueSlider(title: "Ruller på", value: $plan.rollSecs, range: 1...10, step: 0.5, text: plan.rollSecs.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "da_DK"))) + " sek.")
            }
            if place == .lock { Toggle("Usynligt tastatur", isOn: $plan.pad) }
        } footer: {
            Text(place == .lock
                 ? "Nedtælling: uret tæller synligt hen til den rigtige tid. Tastatur: hold på uret, til det tikker. I 8 sek. er skærmen 1–9 med fortryd, 0 og færdig nederst. Tast 1437, så står der 14.37."
                 : "Dobbelttryk på skiven, så tæller klokken synligt hen til den rigtige tid.")
        }
    }

    private var help: String {
        let b = ClockPlan.behaviors.first { $0.id == plan.behavior }?.help ?? ""
        switch plan.kind {
        case "lock": return "Uret viser samme tid som låseskærmen, så længe Perform kører på telefonen. Ellers rigtig tid."
        case "typed": return "Viser rigtig tid, til tilskueren har skrevet et klokkeslæt, fx 14.37 eller 1437. " + b
        case "fixed": return "Din forudsigelse. " + b
        default: return "Begynder, når du trykker Perform. " + b
        }
    }
}

/// ClockPlus til låseskærmen (egen side eller ark)
struct LockClockPlusForm: View {
    @ObservedObject var lock: LockModel

    var body: some View {
        Form {
            Section {
                Toggle("ClockPlus", isOn: $lock.s.clock.on)
            } footer: {
                Text("Klokken og datoen viser i hemmelighed noget andet. Statuslinjen bliver tegnet, for iPhonens egen ville vise den rigtige tid.")
            }
            if lock.s.clock.on {
                ClockPlanSections(plan: $lock.s.clock, place: .lock)
                if lock.s.clock.roll { ClockTriggerSection(lock: lock) }
                Section {
                    FieldRow(title: "Operatør øverst", text: $lock.s.carrier, prompt: "fx TDC")
                    Toggle("Tal i batteriet", isOn: $lock.s.batteryNumber)
                } header: { Text("Tegnet statuslinje") }
            }
        }
        .navigationTitle("ClockPlus")
        .navigationBarTitleDisplayMode(.inline)
        .dismissableKeyboard()
    }
}

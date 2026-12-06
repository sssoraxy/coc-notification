import SwiftUI

struct PotionSimulationControl: View {
    let potion: SimulationPotion
    let accountTag: String
    let count: Int
    let color: Color
    let add: () -> Void
    let remove: () -> Void
    @State private var expanded = false

    var body: some View {
        HStack(spacing: 3) {
            Button {
                if count == 0 { add(); expanded = true }
                else { expanded.toggle() }
            } label: {
                ZStack {
                    Image(systemName: "flask.fill")
                    Image(systemName: symbol).font(.system(size: 4, weight: .heavy))
                        .foregroundStyle(.white).offset(y: 1.5)
                }.frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }.accessibilityLabel("\(potion.title)模拟")
                .accessibilityValue(count == 0 ? "未模拟" : "\(count) 瓶，共 \(count * 60) 分钟")
                .accessibilityIdentifier("simulatePotion-\(potion.rawValue)-\(accountTag)")
            if count > 0 {
                if expanded {
                    Button(action: remove) { Image(systemName: "minus").frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .accessibilityLabel("减少一瓶\(potion.title)模拟")
                        .accessibilityIdentifier("removePotion-\(potion.rawValue)-\(accountTag)")
                }
                Text("模拟 ×\(count)").font(.system(size: 9, weight: .medium)).monospacedDigit().fixedSize()
                    .accessibilityIdentifier("potionSimulationCount-\(potion.rawValue)-\(accountTag)")
                if expanded {
                    Button(action: add) { Image(systemName: "plus").frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .disabled(count >= BoostSimulation.maximumCount)
                        .accessibilityLabel("增加一瓶\(potion.title)模拟，60分钟")
                        .accessibilityIdentifier("addPotion-\(potion.rawValue)-\(accountTag)")
                }
            }
        }.buttonStyle(.plain).foregroundStyle(color)
            .onAppear { expanded = count > 0 }
            .onChange(of: count) { _, value in if value == 0 { expanded = false } }
    }

    private var symbol: String {
        switch potion {
        case .builderPotion: return "hammer.fill"
        case .researchPotion: return "sparkles"
        case .petPotion: return "pawprint.fill"
        }
    }
}

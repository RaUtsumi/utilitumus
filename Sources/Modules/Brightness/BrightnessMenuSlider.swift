import AppKit
import Combine

@MainActor
final class BrightnessMenuSlider: NSView {
    private let slider = NSSlider()
    private let percent = NSTextField(labelWithString: "")
    private let id: String
    private let send: (BrightnessAction) -> Void
    private var level = 100
    private var mixed = false
    private var observation: AnyCancellable?

    func observe(_ controller: BrightnessController) {
        observation = controller.$state.sink { [weak self] state in self?.update(state) }
    }

    static func controls(state: BrightnessState, send: @escaping (BrightnessAction) -> BrightnessState) -> [BrightnessMenuSlider] {
        // Меню владеет строками. Слабые ссылки позволяют обновлять соседей без цикла удержания.
        let rows = NSHashTable<BrightnessMenuSlider>.weakObjects()
        func makeRow(id: String, title: String) -> BrightnessMenuSlider {
            let row = BrightnessMenuSlider(id: id, title: title) { action in
                let updated = send(action)
                for control in rows.allObjects { control.update(updated) }
            }
            rows.add(row)
            row.update(state)
            return row
        }
        var controls = state.displays.map { makeRow(id: $0.id, title: $0.name) }
        if state.displays.count > 1 { controls.append(makeRow(id: "all", title: localizedUI("Все экраны"))) }
        return controls
    }

    private init(id: String, title: String, send: @escaping (BrightnessAction) -> Void) {
        self.id = id
        self.send = send
        super.init(frame: NSRect(x: 0, y: 0, width: 248, height: 54))

        let name = NSTextField(labelWithString: title)
        name.lineBreakMode = .byTruncatingTail
        name.toolTip = title
        let valueWidth: CGFloat = id == "all" ? 76 : 46
        name.frame = NSRect(x: 14, y: 32, width: 220 - valueWidth, height: 17)
        addSubview(name)

        percent.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        percent.alignment = .right
        percent.frame = NSRect(x: 234 - valueWidth, y: 32, width: valueWidth, height: 17)
        addSubview(percent)

        slider.frame = NSRect(x: 14, y: 7, width: 220, height: 19)
        slider.minValue = Double(BrightnessState.range.lowerBound)
        slider.maxValue = Double(BrightnessState.range.upperBound)
        slider.isContinuous = true
        slider.setAccessibilityLabel(title)
        slider.target = self
        slider.action = #selector(sliderChanged)
        addSubview(slider)
    }

    required init?(coder: NSCoder) { nil }

    @objc private func sliderChanged() {
        let requested = Int(slider.doubleValue.rounded())
        if requested != level || mixed {
            send(.set(id: id, level: requested))
        }
    }

    private func update(_ state: BrightnessState) {
        if id == "all", state.displays.count > 1 {
            level = state.displays.map(\.level).reduce(0, +) / state.displays.count
            mixed = state.displays.contains { $0.level != level }
        } else if let display = state.displays.first(where: { $0.id == id }) {
            level = display.level
        } else {
            slider.isEnabled = false
            return
        }
        slider.isEnabled = true
        slider.integerValue = level
        percent.stringValue = mixed ? localizedUI("Разные") : "\(level)%"
        slider.setAccessibilityValueDescription(percent.stringValue)
    }
}

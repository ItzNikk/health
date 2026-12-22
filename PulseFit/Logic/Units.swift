import Foundation

/// Storage is always metric; this converts for display and input.
struct Units {
    var metric: Bool
    var weight: String { metric ? "kg" : "lb" }
    var length: String { metric ? "cm" : "in" }
    func show(kg: Double) -> Double { metric ? kg : kg * 2.2046226 }
    func kg(_ input: Double) -> Double { metric ? input : input / 2.2046226 }
    func show(cm: Double) -> Double { metric ? cm : cm / 2.54 }
    func cm(_ input: Double) -> Double { metric ? input : input * 2.54 }
    func weightText(_ kg: Double) -> String { "\(show(kg: kg).clean) \(weight)" }

    func unit(for type: String) -> String {
        switch type {
        case "Body fat": "%"
        case "Muscle mass": weight
        default: length
        }
    }
    func show(_ value: Double, type: String) -> Double {
        type == "Body fat" ? value : type == "Muscle mass" ? show(kg: value) : show(cm: value)
    }
    func store(_ input: Double, type: String) -> Double {
        type == "Body fat" ? input : type == "Muscle mass" ? kg(input) : cm(input)
    }
}

import ShuntCore
import SwiftUI

// Colors for the ShuntCore display states. The macOS app keeps its own copy
// in Sources/Shuntbar/PoolView.swift; the mapping is the same.

extension AccountStatusKind {
    var color: Color {
        switch self {
        case .disabled, .unused: return .gray
        case .rejected: return .red
        case .warning, .unavailable: return .orange
        case .available: return .green
        }
    }
}

extension UsageLevel {
    var color: Color {
        switch self {
        case .exhausted: return .red
        case .high: return .orange
        case .normal: return .accentColor
        }
    }
}

/// A plain capsule meter, as in the macOS app. ProgressView also works on
/// iOS, but a fixed capsule keeps the widget and the app bars identical.
struct UsageBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule()
                    .fill(UsageLevel(utilization: fraction).color)
                    .frame(width: geometry.size.width * min(max(fraction, 0), 1))
            }
        }
        .accessibilityElement()
        .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
    }
}

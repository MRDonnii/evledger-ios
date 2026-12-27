import ActivityKit
import Foundation

/// Data til låseskærmen og Dynamic Island.
struct EVChargeAttributes: ActivityAttributes {
    typealias ContentState = EVChargeStory

    let vehicleID: String
    let vehicleName: String
    /// Hvornår visningen kom frem: iOS lukker den 8 timer senere
    let startedAt: Date
}

import SwiftUI

/// Sizes for the screen the app is built for. Hearth's sizes come from phone
/// mockups; an Apple TV's screen is 1920 × 1080 points seen from across a
/// room, where tvOS sets body text at 29 and nothing reads well under about
/// 23. Every `Font.hearth…` and the shared components go through here, so a
/// phone size that reaches the TV is drawn at the TV's size rather than as it
/// is (the launch screen's 21-pt logo and Household's 12-pt captions were).
/// On iPhone, iPad and the Mac every size comes back unchanged.
public enum HearthScale {
    /// Whether this build is the Apple TV's.
    public static var isTV: Bool {
        #if os(tvOS)
        true
        #else
        false
        #endif
    }

    /// The smallest text the TV shows.
    public static let minimumTVText: CGFloat = 23

    /// A text or symbol size. On the TV a size under `minimumTVText` can only
    /// be a phone's, so it takes the TV's step for the same role (the phone's
    /// 15-pt body becomes tvOS's 29); anything from there up was chosen for
    /// the TV and stays. So never write 20 or 22 for the TV: they are a
    /// phone's section titles, and come out at 34.
    public static func text(_ size: CGFloat, onTV: Bool = isTV) -> CGFloat {
        guard onTV else { return size }
        switch size {
        case ..<13.5: return HearthTVType.caption
        case ..<14.5: return HearthTVType.callout
        case ..<17.5: return HearthTVType.body
        case ..<minimumTVText: return HearthTVType.sectionTitle
        default: return size
        }
    }

    /// A phone's frame, padding or spacing, in proportion to the text beside
    /// it. Only for phone lengths: a TV layout's own numbers stay as written.
    public static func length(_ length: CGFloat, onTV: Bool = isTV) -> CGFloat {
        onTV ? (length * 1.75).rounded() : length
    }

    /// One value for the TV, another everywhere else.
    static func value<Value>(_ value: Value, tv: Value) -> Value {
        isTV ? tv : value
    }
}

extension Font {
    /// An SF Symbol at a fixed size, scaled for the TV as the text beside it
    /// is. Use this rather than `.system(size:)`, which stays phone-sized.
    public static func hearthSymbol(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: HearthScale.text(size), weight: weight)
    }
}

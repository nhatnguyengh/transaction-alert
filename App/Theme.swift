import SwiftUI
import UIKit

enum Palette {
    static let canvas = adaptive(0xFCF9FE, 0x18131F)
    static let panel = adaptive(0xFFFFFF, 0x231B2E)
    static let ink = adaptive(0x21162D, 0xFAF2FF)
    static let muted = adaptive(0x665A72, 0xBDB0C8)
    static let line = adaptive(0xEAE0EF, 0x42354E)
    static let lilac = adaptive(0xEFE6FF, 0x332449)
    static let blush = adaptive(0xFFE9F4, 0x422638)
    static let purple = adaptive(0x6A35AC, 0xD8B8FF)
    static let green = adaptive(0x245D4B, 0xA2E1C6)
    static let mint = adaptive(0xE1F5ED, 0x223C36)
    static let danger = adaptive(0x8B3049, 0xFFC0D0)
    static let aubergine = Color(red: 0.16, green: 0.08, blue: 0.23)

    static func rgb(_ hex: UInt32) -> Color {
        Color(uiColor: uiColor(hex))
    }

    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            uiColor(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    private static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255,
            alpha: 1
        )
    }
}

struct BrandMark: View {
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: "waveform")
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background {
                RoundedRectangle(cornerRadius: size * 0.32)
                    .fill(
                        LinearGradient(
                            colors: [Palette.rgb(0x7841BE), Palette.rgb(0x4B2486)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .accessibilityHidden(true)
    }
}

struct PrimaryButton: View {
    let title: String
    var symbol: String = "arrow.right"
    var busy = false
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title)
                    .frame(maxWidth: .infinity)
                if busy {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: symbol)
                        .accessibilityHidden(true)
                }
            }
            .font(.body.weight(.semibold))
            .padding(.vertical, 17)
            .padding(.horizontal, 20)
            .foregroundStyle(.white)
            .background(disabled ? Palette.muted : Palette.aubergine, in: RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .disabled(disabled || busy)
    }
}

struct IconTile: View {
    let symbol: String
    var color = Palette.purple
    var fill = Palette.lilac
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.41, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(fill, in: RoundedRectangle(cornerRadius: size * 0.34))
            .accessibilityHidden(true)
    }
}

struct SectionTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(.largeTitle, design: .default, weight: .bold))
                .tracking(-1.7)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PaymentIllustration: View {
    let amount: String

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / 338, geometry.size.height / 244)
            ZStack {
                RoundedRectangle(cornerRadius: 34)
                    .fill(LinearGradient(
                        colors: [Palette.rgb(0xFBD4ED), Palette.rgb(0xEDE1FF), Palette.rgb(0xD8C3FC)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                Circle()
                    .fill(.white.opacity(0.36))
                    .frame(width: 163, height: 163)
                    .offset(x: -17, y: 4)
                Circle()
                    .strokeBorder(.white.opacity(0.62), lineWidth: 1)
                    .frame(width: 198, height: 198)
                    .offset(x: -17, y: 4)
                Circle()
                    .fill(Palette.rgb(0xD58DF3).opacity(0.42))
                    .frame(width: 122, height: 122)
                    .blur(radius: 32)
                    .offset(x: 58, y: 23)
                receipt
                    .rotationEffect(.degrees(-13))
                    .offset(x: -25, y: -4)
                sound
                    .rotationEffect(.degrees(13))
                    .offset(x: 79, y: 27)
                Image(systemName: "sparkle")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.white)
                    .offset(x: 120, y: -65)
                Image(systemName: "sparkle")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette.rgb(0x8850BE))
                    .offset(x: -124, y: 67)
                Circle()
                    .fill(.white.opacity(0.8))
                    .frame(width: 7, height: 7)
                    .offset(x: -111, y: -64)
            }
            .frame(width: 338, height: 244)
            .clipShape(RoundedRectangle(cornerRadius: 34))
            .scaleEffect(scale)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .aspectRatio(338 / 244, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private var receipt: some View {
        VStack(alignment: .leading, spacing: 13) {
            Image(systemName: "arrow.down.left")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Palette.rgb(0x6332AD))
                .frame(width: 43, height: 43)
                .background(Palette.rgb(0xEAD8FF), in: RoundedRectangle(cornerRadius: 14))
            Text(amount)
                .font(.system(size: 25, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.rgb(0x2D1745))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            HStack(spacing: 5) {
                Capsule().fill(Palette.rgb(0xE2D4ED)).frame(width: 42, height: 5)
                Capsule().fill(Palette.rgb(0xE2D4ED)).frame(width: 17, height: 5)
            }
        }
        .padding(16)
        .frame(width: 164, alignment: .leading)
        .background(
            LinearGradient(colors: [.white, Palette.rgb(0xF9E8FA)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 25)
        )
        .overlay { RoundedRectangle(cornerRadius: 25).strokeBorder(.white, lineWidth: 1) }
        .shadow(color: Palette.rgb(0x6A35AC).opacity(0.23), radius: 17, x: 5, y: 13)
    }

    private var sound: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26)
                .fill(LinearGradient(
                    colors: [Palette.rgb(0xA060E1), Palette.rgb(0x5D29A2), Palette.rgb(0x3D165E)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            RoundedRectangle(cornerRadius: 26)
                .strokeBorder(.white.opacity(0.45), lineWidth: 1)
            Image(systemName: "speaker.wave.2.fill")
                .font(.system(size: 38, weight: .medium))
                .foregroundStyle(Palette.rgb(0xF6CEFA))
        }
        .frame(width: 96, height: 92)
        .shadow(color: Palette.rgb(0x592B8B).opacity(0.34), radius: 16, x: 4, y: 11)
    }
}

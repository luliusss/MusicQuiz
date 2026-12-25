import SwiftUI

enum Theme {
    static let background = Color(red: 0.055, green: 0.053, blue: 0.067)
    static let surface = Color(red: 0.11, green: 0.108, blue: 0.132)
    static let accent = Color(red: 1, green: 0.26, blue: 0.41)
    static let primaryButton = Color(red: 0.79, green: 0.055, blue: 0.23)
}

extension Category {
    var tint: Color {
        switch self {
        case .act, .title: return Color(red: 0.46, green: 0.86, blue: 0.49)
        case .before2000, .exactYear: return Color(red: 1, green: 0.47, blue: 0.79)
        case .year4, .artist: return Color(red: 0.98, green: 0.87, blue: 0.33)
        case .decade: return Color(red: 0.77, green: 0.59, blue: 0.98)
        case .year2, .year3: return Color(red: 0.35, green: 0.80, blue: 0.96)
        }
    }

    var symbol: String {
        switch self {
        case .act, .artist: return "person.2"
        case .before2000: return "clock"
        case .decade: return "square.stack"
        case .title: return "music.note"
        default: return "calendar"
        }
    }
}

struct PressStyle: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(prominent ? .white : Theme.accent)
            .frame(maxWidth: .infinity, minHeight: 55)
            .padding(.horizontal, 12)
            .background(prominent ? Theme.primaryButton : Theme.surface, in: RoundedRectangle(cornerRadius: 19))
            .overlay {
                RoundedRectangle(cornerRadius: 19)
                    .strokeBorder(.white.opacity(prominent ? 0.19 : 0.10), lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct Panel: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.085)) }
    }
}

struct Cover: View {
    let image: UIImage?
    var symbol = "music.note"
    var tint = Theme.accent

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                RoundedRectangle(cornerRadius: 22).fill(Theme.surface)
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: geometry.size.width * 0.34, weight: .medium))
                        .foregroundStyle(tint)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.12)) }
        .accessibilityHidden(true)
    }
}

struct FeatureRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    var trailing = "chevron.right"

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 50, height: 50)
                .background(Theme.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).foregroundStyle(.white)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if !trailing.isEmpty {
                Image(systemName: trailing).font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .modifier(Panel())
        .accessibilityElement(children: .combine)
    }
}

struct PreparationControls: ViewModifier {
    @ObservedObject var game: GameController

    func body(content: Content) -> some View {
        content
            .disabled(game.preparing)
            .overlay {
                if game.preparing {
                    ZStack {
                        Color.black.opacity(0.65).ignoresSafeArea()
                        VStack(spacing: 20) {
                            ProgressView().tint(Theme.accent)
                            Text(game.preparationText).font(.headline).multilineTextAlignment(.center)
                            Button("Abbrechen") { game.cancelPreparation() }
                        }
                        .modifier(Panel(padding: 24))
                        .frame(maxWidth: 340)
                        .padding(24)
                    }
                }
            }
            .alert("Musikquelle", isPresented: Binding(
                get: { game.message != nil },
                set: { if !$0 { game.message = nil } }
            )) {
                Button("OK", role: .cancel) { game.message = nil }
            } message: {
                Text(game.message ?? "")
            }
            .alert("Weniger verfügbare Songs", isPresented: Binding(
                get: { game.shortened != nil },
                set: { if !$0 { game.shortened = nil } }
            ), presenting: game.shortened) { proposed in
                Button("Mit \(proposed.target) Songs spielen") {
                    game.shortened = nil
                    game.begin(proposed)
                }
                Button("Abbrechen", role: .cancel) { game.shortened = nil }
            } message: { proposed in
                Text("Für diese Partie stehen \(proposed.target) von \(proposed.settings.songCount) gewünschten Songs mit passenden Antworten bereit.")
            }
    }
}

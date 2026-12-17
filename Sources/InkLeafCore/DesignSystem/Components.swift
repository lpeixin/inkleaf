import SwiftUI

// MARK: - Button Styles

/// Crisp 1px bordered E-Ink button; inverted when active.
public struct InkButtonStyle: ButtonStyle {
    public var isActive: Bool
    public var isProminent: Bool
    public var compact: Bool

    public init(isActive: Bool = false, isProminent: Bool = false, compact: Bool = false) {
        self.isActive = isActive
        self.isProminent = isProminent
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        let inverted = isActive || isProminent || configuration.isPressed
        configuration.label
            .foregroundStyle(inverted ? InkTheme.paperBackground : InkTheme.primaryInk)
            .padding(.horizontal, compact ? 9 : 12)
            .padding(.vertical, compact ? 5 : 6)
            .background(
                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                    .fill(inverted ? InkTheme.primaryInk : InkTheme.paperBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                    .stroke(InkTheme.strongBorder, lineWidth: InkTheme.borderWidth)
            )
            .contentShape(Rectangle())
    }
}

/// Subtle ghost button with hover surface tint and optional border.
public struct InkGhostButtonStyle: ButtonStyle {
    public var isActive: Bool
    public var showBorder: Bool

    public init(isActive: Bool = false, showBorder: Bool = false) {
        self.isActive = isActive
        self.showBorder = showBorder
    }

    public func makeBody(configuration: Configuration) -> some View {
        InkGhostButtonBody(configuration: configuration, isActive: isActive, showBorder: showBorder)
    }

    private struct InkGhostButtonBody: View {
        let configuration: Configuration
        let isActive: Bool
        let showBorder: Bool
        @State private var isHovering = false

        var body: some View {
            let inverted = isActive || configuration.isPressed
            configuration.label
                .foregroundStyle(inverted ? InkTheme.paperBackground : InkTheme.primaryInk)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                        .fill(
                            inverted
                                ? InkTheme.primaryInk
                                : (isHovering ? InkTheme.secondarySurface : Color.clear)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                        .stroke(
                            showBorder ? InkTheme.subtleBorder : Color.clear,
                            lineWidth: InkTheme.borderWidth
                        )
                )
                .onHover { hovering in
                    isHovering = hovering
                }
                .contentShape(Rectangle())
        }
    }
}

// MARK: - Reusable E-Ink Badge

public struct InkBadge: View {
    public let text: String
    public var inverted: Bool
    public var uppercase: Bool

    public init(_ text: String, inverted: Bool = false, uppercase: Bool = true) {
        self.text = text
        self.inverted = inverted
        self.uppercase = uppercase
    }

    public var body: some View {
        Text(uppercase ? text.uppercased() : text)
            .font(InkTheme.monoFont(size: 10, weight: .medium))
            .tracking(uppercase ? 0.7 : 0.2)
            .foregroundStyle(inverted ? InkTheme.paperBackground : InkTheme.primaryInk)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(inverted ? InkTheme.primaryInk : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .stroke(inverted ? InkTheme.primaryInk : InkTheme.subtleBorder, lineWidth: 1)
            )
    }
}

// MARK: - E-Ink Segmented Control

public struct InkSegmentedControl<Option: Hashable & Identifiable>: View {
    public let options: [Option]
    @Binding public var selection: Option
    public let label: (Option) -> String
    public let countBadge: ((Option) -> Int?)?
    public let uppercase: Bool

    public init(
        options: [Option],
        selection: Binding<Option>,
        uppercase: Bool = false,
        countBadge: ((Option) -> Int?)? = nil,
        label: @escaping (Option) -> String
    ) {
        self.options = options
        self._selection = selection
        self.uppercase = uppercase
        self.countBadge = countBadge
        self.label = label
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                let isSelected = option == selection
                Button {
                    selection = option
                } label: {
                    HStack(spacing: 5) {
                        Text(uppercase ? label(option).uppercased() : label(option))
                            .font(InkTheme.monoFont(size: 11, weight: isSelected ? .semibold : .regular))
                            .tracking(uppercase ? 0.8 : 0.2)
                        if let count = countBadge?(option) {
                            Text("\(count)")
                                .font(InkTheme.monoFont(size: 10, weight: .regular))
                                .opacity(isSelected ? 0.85 : 0.65)
                        }
                    }
                    .foregroundStyle(isSelected ? InkTheme.paperBackground : InkTheme.secondaryInk)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(isSelected ? InkTheme.primaryInk : Color.clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if index < options.count - 1 {
                    Rectangle()
                        .fill(InkTheme.strongBorder)
                        .frame(width: 1)
                }
            }
        }
        .fixedSize(horizontal: true, vertical: true)
        .background(InkTheme.paperBackground)
        .clipShape(RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall))
        .overlay(
            RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                .stroke(InkTheme.strongBorder, lineWidth: InkTheme.borderWidth)
        )
    }
}

// MARK: - Thin Hairline Divider

public struct InkDivider: View {
    public var strong: Bool

    public init(strong: Bool = false) {
        self.strong = strong
    }

    public var body: some View {
        Rectangle()
            .fill(strong ? InkTheme.strongBorder : InkTheme.subtleBorder)
            .frame(height: 1)
    }
}

// MARK: - Minimal Progress Bar (E-Ink Style)

public struct InkProgressBar: View {
    public let progress: Double
    public var height: CGFloat

    public init(progress: Double, height: CGFloat = 3) {
        self.progress = min(max(progress, 0), 1)
        self.height = height
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(InkTheme.subtleBorder)
                Rectangle()
                    .fill(InkTheme.primaryInk)
                    .frame(width: max(0, geo.size.width * progress))
            }
        }
        .frame(height: height)
    }
}

// MARK: - Clean Text Field Container

public struct InkTextFieldContainer<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                    .fill(InkTheme.paperBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: InkTheme.cornerRadiusSmall)
                    .stroke(InkTheme.subtleBorder, lineWidth: InkTheme.borderWidth)
            )
    }
}

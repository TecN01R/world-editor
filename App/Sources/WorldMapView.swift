import SwiftUI
import DesignTokens
import WriterCore

/// Connections: the author's world as a web that grows around them (`WorldMap`; Kevin,
/// 2026-11-27: "I want to feel like my world is growing itself and I'm uncovering it"): a card for
/// each page, faint and dashed while it's only been named, like a rumour; lines between pages that
/// point to each other; what the companion has added that the author hasn't opened yet glowing,
/// and growing in as Connections opens.
///
/// It opens with the whole world in view, fitted to its own leaf (`ZoomingScroll`). Where that
/// leaves the cards too small to touch, a tap brings that part of the world to full size, and
/// there a card opens its page.
///
/// Called Connections, not a map: it isn't geography (Kevin, 2026-11-27, of a map: "I'd have to
/// know the geology and geography of the world and I don't yet"). One of World's own screens,
/// reached from the overflow menu in the Duo's column (`ColumnBar`), under the line that leads back (`WorldLeaf`) and its
/// own title.
struct WorldMapView: View {
    @Environment(Library.self) private var library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Opens a page.
    let open: (UUID) -> Void
    @State private var map: WorldMap?
    /// New cards whose arrival has been shown since Connections opened.
    @State private var arrived: Set<UUID> = []
    @ScaledMetric(relativeTo: .headline) private var cardWidth: CGFloat = 156
    @ScaledMetric(relativeTo: .headline) private var cardHeight: CGFloat = 90   // the kind, then a name on two lines
    @ScaledMetric(relativeTo: .headline) private var gap: CGFloat = 28
    /// How thick a line between two cards is: growing with the cards, so that with the whole
    /// world zoomed out to fit, the lines show as well at any text size.
    @ScaledMetric(relativeTo: .headline) private var lineWidth: CGFloat = 1.5

    var body: some View {
        VStack(spacing: 0) {
            // Where a page's title is, under the line at the screen's head. It stays while the
            // world under it is moved about.
            ScreenTitle("Connections")
                .padding(.top, PageMetrics.aboveTitle)
                .padding(.bottom, Spacing.gap)
                .readingColumn()
            if let map, !map.cards.isEmpty {
                canvas(map)
                    .fadingUnderHead()
            } else if map != nil {
                EmptyState(missing: "No Connections Yet",
                           fills: "Talk about your world. What you mention appears here, joined to what it\u{2019}s linked to.")
                    .readingColumn()
                    .frame(maxHeight: .infinity)
            } else {
                Color.clear   // until the world has been read: it's said to be empty only once it is
            }
        }
        .lookBackground()
        .task(id: library.pages) {
            let new = WorldMap(pages: library.pages, schema: library.schema, placed: library.mapPlaces)
            map = new
            library.mapPlaces = new.places   // so cards keep their places next time
        }
    }

    private func canvas(_ map: WorldMap) -> some View {
        let xs = map.cards.map(\.place.x), ys = map.cards.map(\.place.y)
        let (minX, minY) = (xs.min() ?? 0, ys.min() ?? 0)
        let step = CGSize(width: cardWidth + gap, height: cardHeight + gap)
        // The cards and nothing around them: the margin at the leaf's sides is the scroll
        // view's, the same at every zoom (`ZoomingScroll`).
        let size = CGSize(width: CGFloat((xs.max() ?? 0) - minX) * step.width + cardWidth,
                          height: CGFloat((ys.max() ?? 0) - minY) * step.height + cardHeight)
        let centres = Dictionary(uniqueKeysWithValues: map.cards.map { card in
            (card.id, CGPoint(x: cardWidth / 2 + CGFloat(card.place.x - minX) * step.width,
                              y: cardHeight / 2 + CGFloat(card.place.y - minY) * step.height))
        })
        // A card can be touched once it is a touch target each way on the screen.
        let reach = Sizing.minimumTarget / min(cardWidth, cardHeight)
        return ZoomingScroll(size: size, reach: reach) { withinReach in
            ZStack(alignment: .topLeading) {
                // Each line a shape of its own, under the cards. (They were drawn in one
                // `Canvas`, which draws only the part of itself it takes to be on the display,
                // and takes itself to be at full size there, whatever the scroll view has
                // zoomed it to (`ZoomingScroll`). With the whole world zoomed out into view, the
                // lines past the display's width of the content, about 470 pt, were never drawn:
                // at an accessibility text size, all but the first. Review, 2026-11-28.)
                ForEach(map.lines, id: \.self) { line in
                    let ends = line.compactMap { centres[$0] }
                    if ends.count == 2 {
                        Path { path in
                            path.move(to: ends[0])
                            path.addLine(to: ends[1])
                        }
                        // The stronger of the two rules: the lines still show with the whole world in view.
                        .stroke(Color.ruleStrong, lineWidth: lineWidth)
                    }
                }
                .accessibilityHidden(true)   // the cards say what they're linked to by being there
                ForEach(map.cards) { card in
                    cardView(card, opens: withinReach).position(centres[card.id] ?? .zero)
                }
            }
            .frame(width: size.width, height: size.height)
            .environment(library)
        }
    }

    /// A card. Within reach it is a button that opens its page. With the whole world in view it
    /// may be too small to touch: then it is only drawn, a tap on it brings that part of the
    /// world closer (`ZoomingScroll`), and VoiceOver, which needs no aim, still opens the page
    /// from it.
    private func cardView(_ card: WorldMap.Card, opens: Bool) -> some View {
        // His words, as print sets them, as the front page's rows have them.
        let title = Typeset.printed(card.title.isEmpty ? WriterCore.Document.untitled : card.title)
        let new = library.unseen.contains(card.id)
        let shown = !new || reduceMotion || arrived.contains(card.id)
        return Group {
            if opens {
                Button { open(card.id) } label: { face(of: card, title: title, new: new) }
                    .buttonStyle(.plain)
            } else {
                face(of: card, title: title, new: new)
                    .accessibilityElement(children: .ignore)
                    .accessibilityAction { open(card.id) }
            }
        }
        // A new card arrives once: it grows in and settles, a moment after Connections opens.
        .scaleEffect(shown ? 1 : 0.85)
        .opacity(shown ? 1 : 0)
        .onAppear {
            guard !shown else { return }
            withAnimation(.smooth(duration: 0.6).delay(0.3)) { _ = arrived.insert(card.id) }
        }
        .accessibilityLabel([title, card.kind,
                             card.isRumour ? "only mentioned so far" : nil, new ? "new" : nil]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint("Opens it")
    }

    /// A card as it is drawn: its kind, and its name on two lines.
    private func face(of card: WorldMap.Card, title: String, new: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        return VStack(alignment: .leading, spacing: 3) {
            if let kind = card.kind {
                Text(kind).font(.subheadline).foregroundStyle(.secondary)
            }
            Text(title)
                .font(.authored(card.isRumour ? .subheadline : .headline))
                .foregroundStyle(Color(Look.ink).opacity(card.isRumour ? 0.65 : 1))
                .lineLimit(2)
        }
        .padding(12)
        .frame(width: cardWidth, height: cardHeight, alignment: .leading)
        // Solid, a rumour's too (the leaf's own background under its dashes): a line to a card
        // ends at the card's edge, and never runs on through its name.
        .background(card.isRumour ? Color.surface : Color.raised, in: shape)
        .overlay {
            shape.strokeBorder(new ? Color(Look.emphasis) : Color(Look.ink).opacity(card.isRumour ? 0.35 : 0.08),
                               style: StrokeStyle(lineWidth: new ? 1.5 : 1, dash: card.isRumour ? [4, 4] : []))
        }
        .shadow(color: new ? Color(Look.emphasis).opacity(0.25) : .clear, radius: 12)
        .contentShape(shape)
    }
}

import SwiftUI

/// One rule for every page with a Save button (Gorm, 29 Dec): nothing changes until Save, and
/// leaving with changes asks. Tapping outside the card stays on the page.
struct SaveChangesCard: View {
    let message: String
    var onSave: () -> Void
    var onDrop: () -> Void
    var onStay: () -> Void

    var body: some View {
        ConfirmCard(title: "Save changes?", message: message, action: "Save", cancel: "Don’t save",
                    onConfirm: onSave, onCancel: onDrop, onOutside: onStay)
    }
}

/// Picks the day of an entry: a month at a time, days with an entry outlined, the picked day
/// filled, days ahead dimmed.
struct DateCard: View {
    let marked: Set<Date>
    var onPick: (Date) -> Void
    var onClosed: () -> Void

    @State private var day: Date
    @State private var month: Date
    @State private var shown = false

    init(day: Date, marked: Set<Date>, onPick: @escaping (Date) -> Void, onClosed: @escaping () -> Void) {
        self.marked = marked
        self.onPick = onPick
        self.onClosed = onClosed
        let calendar = Calendar.current
        _day = State(initialValue: calendar.startOfDay(for: day))
        _month = State(initialValue: calendar.dateInterval(of: .month, for: day)?.start ?? day)
    }

    private var today: Date { Calendar.current.startOfDay(for: .now) }
    private var isLatest: Bool { Calendar.current.isDate(month, equalTo: .now, toGranularity: .month) }

    /// Blank cells up to the 1st (weeks start on Monday), then the days.
    private var cells: [Date?] {
        let calendar = Calendar.current
        let lead = (calendar.component(.weekday, from: month) + 5) % 7
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        return Array(repeating: nil, count: lead)
            + (0..<count).map { calendar.date(byAdding: .day, value: $0, to: month) }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.background.opacity(shown ? 0.7 : 0)
                .ignoresSafeArea()
                .onTapGesture { close() }
            PillCover(shown: shown)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text("DATE").type(.mono(16))
                    Spacer(minLength: 8)
                    Text(day == today ? "Today" : day.werksDay).type(.mono(16))
                }
                .buildIn(0, shown: shown)

                monthBar
                    .padding(.top, 24)
                    .buildIn(1, shown: shown)
                grid
                    .padding(.top, 14)
                    .buildIn(2, shown: shown)

                Button("Use this date") { close { onPick(day) } }
                    .buttonStyle(CardPillStyle())
                    .padding(.top, 20)
                    .buildIn(3, shown: shown)
                Button("Cancel") { close() }
                    .buttonStyle(CardPillStyle(foreground: Theme.ink, outlined: true))
                    .padding(.top, 8)
                    .buildIn(3, shown: shown)
            }
            .padding(32)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Theme.ink)
            .background(Theme.sage, in: RoundedRectangle(cornerRadius: 40))
            .cardOutline(cornerRadius: 40)
            .cardShadow(shown)
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, Theme.bottomInset)
            .offset(y: shown ? 0 : 72)
            .scaleEffect(shown ? 1 : 0.96, anchor: .bottom)
            .opacity(shown ? 1 : 0)
        }
        .ignoresSafeArea(edges: .bottom)
        .onAppear { withAnimation(CardMotion.open) { shown = true } }
    }

    private var monthBar: some View {
        let sameYear = Calendar.current.isDate(month, equalTo: .now, toGranularity: .year)
        return ZStack {
            Text(sameYear ? month.formatted(.dateTime.month(.wide).locale(.werks))
                          : month.formatted(.dateTime.month(.wide).year().locale(.werks)))
                .type(.mono(16))
            HStack(spacing: 0) {
                IconButton(.chevronLeft, glyph: 24, label: "Previous month") { step(-1) }
                    .padding(.leading, -15)
                Spacer(minLength: 0)
                if !isLatest {
                    IconButton(.chevronRight, glyph: 24, label: "Next month") { step(1) }
                        .padding(.trailing, -15)
                }
            }
        }
        .frame(height: 40)
    }

    /// Always six weeks tall, so the card keeps its height from month to month.
    private var grid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
        return VStack(spacing: 12) {
            HStack(spacing: 0) {
                ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, letter in
                    Text(letter).type(.rounded(12)).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, date in
                    if let date { cell(date) } else { Color.clear.frame(height: 40) }
                }
            }
            .frame(height: 260, alignment: .top)
        }
    }

    private func cell(_ date: Date) -> some View {
        let picked = date == day
        let ahead = date > today
        return Button { withAnimation(.snappy(duration: 0.2)) { day = date } } label: {
            Text("\(Calendar.current.component(.day, from: date))")
                .type(.rounded(16))
                .foregroundStyle(picked ? Theme.sage : Theme.ink)
                .frame(width: 40, height: 40)
                .background {
                    if picked {
                        Circle().fill(Theme.ink)
                    } else if marked.contains(date) {
                        Circle().strokeBorder(Theme.ink, lineWidth: 1)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(ahead ? 0.3 : 1)
        .disabled(ahead)
        .accessibilityLabel(date.werksDay)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    private func step(_ months: Int) {
        guard let next = Calendar.current.date(byAdding: .month, value: months, to: month) else { return }
        withAnimation(.snappy) { month = next }
    }

    private func close(then next: @escaping () -> Void = {}) {
        withAnimation(CardMotion.close) { shown = false } completion: {
            onClosed()
            next()
        }
    }
}

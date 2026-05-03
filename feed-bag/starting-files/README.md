# CalendarComponent — Drop-in Package

Project-agnostic version of `NNCompactCalendarView` and its supporting files. Uses only system colors (`.label`, `.secondaryLabel`, `.tertiaryLabel`, `.separator`, `.systemGray4/6`, `.systemBackground`, `.tintColor`) so it inherits your app's tint automatically.

## Files

| File | Purpose |
|---|---|
| `NNCompactCalendarView.swift` | The calendar strip itself. |
| `NNCompactCalendarView.md` | Full usage documentation for the calendar. |
| `SessionEvent.swift` | Minimal event model the calendar buckets by day. Merge fields into your own event type if you already have one. |
| `UIViewController+BottomPalette.swift` | `addNavigationBarPalette(_:)` — attaches a view beneath the nav bar via private `_UINavigationBarPalette`. |
| `HapticsHelper.swift` | Haptic feedback helpers (`superLightHaptic`, `lightHaptic`, …). |
| `UIFont+Extensions.swift` | Design-system font shorthand (`.h1`…`.h5`, `.bodyXL`…`.bodyS`, `.captionBoldM/S`) + SF Rounded helpers. |
| `Date+EndOfDay.swift` | `Calendar.endOfDay(for:)` — required by the calendar for inclusive range-end comparisons. |
| `NNPrimaryButton.swift` | Simple primary button with touchDown/touchUp scale + darken animation and light haptics. Uses `.tintColor` by default. |

## Quick start

1. Drop all `.swift` files into your project.
2. In a `UIViewController` with a `UINavigationController`:

```swift
final class MyViewController: UIViewController, NNCompactCalendarViewDelegate {
    private let calendar: NNCompactCalendarView

    init(range: DateInterval, events: [SessionEvent]) {
        self.calendar = NNCompactCalendarView(dateRange: range, events: events)
        super.init(nibName: nil, bundle: nil)
        self.calendar.delegate = self
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        calendar.frame.size.height = 70
        addNavigationBarPalette(calendar)
    }

    func calendarView(_ calendarView: NNCompactCalendarView, didSelectDate date: Date) {
        // Scroll your content to `date`, highlight events, etc.
    }
}
```

3. Push onto a nav stack — the calendar strip renders under the nav bar and participates in the large-title collapse.

## Using NNPrimaryButton

```swift
let button = NNPrimaryButton(title: "Continue")
button.addAction(UIAction { _ in print("tapped") }, for: .touchUpInside)
view.addSubview(button)
// Add your own layout constraints — set a height around 55pt.
```

Customize by passing `backgroundColor:` / `foregroundColor:` at init. Defaults to `.tintColor` background with white text.

## Notes

- See `NNCompactCalendarView.md` for full API docs, caveats, and integration patterns.
- The nav-bar palette extension uses **private API** (`_UINavigationBarPalette`). Obfuscated string lookups keep it out of static analysis, but retest on each new iOS major.
- If you already have your own event type, either adapt `SessionEvent.swift` or swap the `SessionEvent` references in `NNCompactCalendarView.swift` to your type (only `startDate` is actually read).

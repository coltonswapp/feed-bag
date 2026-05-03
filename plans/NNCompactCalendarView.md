# NNCompactCalendarView — Usage Reference

A horizontal, paging, week-at-a-time compact calendar strip with a fixed month/year label on the leading edge and event indicator dots. Designed to be dropped into a navigation bar as a bottom palette accessory.

---

## 1. Component Overview

`NNCompactCalendarView` is a `UIView` subclass that shows a single week of dates at a time in a horizontally paging `UICollectionView`. Users swipe left/right between weeks; a fixed leading label shows the month + year of the currently visible week. Each date cell can display an event indicator dot when events exist for that day.

**File:** `nest-note/Scenes/Common/Views/NNCompactCalendarView.swift`

### Layout anatomy

```
┌─────────────────────────────────────────────────────────┐
│  DEC  │  S   M   T   W   T   F   S                     │
│  2025 │  1   2   3  [4]  5   6   7    ← paging week    │
│       │           •                   ← event dot      │
└─────────────────────────────────────────────────────────┘
  ↑       ↑
  month/  horizontal paging collection view
  year    (one week per page)
  stack
         ↑
       vertical separator (0.5pt)
```

### Key behaviors

- **Paging:** `isPagingEnabled = true`, `decelerationRate = .fast`. One week per page; width is `collectionView.bounds.width`.
- **Date range bounding:** Dates outside `dateRange` render as disabled (tertiary label, no background) and are not selectable.
- **Range styling:** The first and last days of `dateRange` get rounded left/right corners respectively (16pt). A single-day range rounds all corners.
- **Selection:** Tapping an in-range date invokes the delegate, fires a light haptic, and reloads the collection view. Selected cell is dark with inverted text.
- **Today:** Rendered in `NNColors.primary` with `.h4` font (instead of `.bodyL`).
- **Event dots:** A 4×4 circle in `NNColors.primary` rendered below the date number when that day has events.
- **Haptics on swipe:** A `superLightHaptic` fires when the paged week index changes during scroll.

---

## 2. Public API

### Delegate

```swift
protocol NNCompactCalendarViewDelegate: AnyObject {
    func calendarView(_ calendarView: NNCompactCalendarView, didSelectDate date: Date)
}
```

Fires only when an in-range date is tapped.

### Initializer

```swift
init(dateRange: DateInterval, events: [SessionEvent])
```

- `dateRange`: The valid selectable window. Dates outside render disabled. The view expands its visible weeks to cover the full week containing `dateRange.start` through the full week containing `dateRange.end` (Sun–Sat, using `.yearForWeekOfYear`/`.weekOfYear`).
- `events`: Flat array of `SessionEvent`. The initializer buckets them by `Calendar.current.startOfDay(for: event.startDate)` to drive the event indicator dot.

> Note: `required init?(coder:)` is unimplemented — this view is code-only, no storyboards/XIBs.

### Public methods

```swift
var delegate: NNCompactCalendarViewDelegate?

func updateEvents(_ events: [Date: [SessionEvent]])
```
Replaces the events dictionary and reloads. **Important:** this overload takes a pre-bucketed `[Date: [SessionEvent]]` keyed by `startOfDay`, unlike the initializer which takes a flat `[SessionEvent]`. Callers are responsible for bucketing by `Calendar.current.startOfDay(for:)`.

```swift
func scrollToWeek(containing date: Date, animated: Bool = true)
```
Programmatically scrolls to the week containing `date`, updates the month/year labels, and syncs `currentWeekIndex`. Safe to call with any date — if the date is not in the visible weeks, the function returns without scrolling.

### Scroll hooks

`scrollViewDidEndDecelerating(_:)` and `scrollViewDidEndDragging(_:willDecelerate:)` are implemented on the view itself (not as delegate methods on a hosting VC). They call `updateVisibleDateLabels()` which rounds `contentOffset.x / bounds.width` to determine the visible week. **These are only called if the collection view's scroll delegate routes to them** — currently the view sets itself as `collectionView.delegate`, so these fire automatically.

---

## 3. Supporting Files & Dependencies

| Dependency | Used for |
|---|---|
| `SessionEvent` (`nest-note/Models/SessionEvent.swift`) | Event model; only `startDate` is used for bucketing. |
| `NNColors.primary` (`nest-note/Common/NNColors.swift`) | Today text color + event indicator dot color. |
| `NNColors.paletteGray` | In-range background color for unselected dates. |
| `HapticsHelper` | `superLightHaptic()` on week change, `lightHaptic()` on date tap. |
| `UIFont.bodyS` / `UIFont.h5` / `UIFont.h4` / `UIFont.bodyL` / `UIFont.captionBoldS` | Font styles for labels. Defined in the app's font extension. |
| `Calendar.endOfDay(for:)` | Extension used for inclusive range-end comparison. Must exist in the host project. |
| `UIViewController+BottomPalette` (`nest-note/Scenes/Common/Extensions/UIViewController+BottomPalette.swift`) | Hosts the view under the nav bar (see section 4). |

### Private internals

- `CompactCalendarDateCell`: Private `UICollectionViewCell` rendering one date. Handles selected/today/in-range/out-of-range styling, corner masking for range endpoints, and the event indicator dot.
- `Date.isSameDay(as:)`: Private extension used for selection comparison.

---

## 4. Using It as a Navigation Bar Bottom Palette

The component is designed to be hosted as an Apple-private `_UINavigationBarPalette` via `addNavigationBarPalette(_:)`. This renders the calendar directly beneath the nav bar and participates in the large-title collapse animation.

### The extension

`UIViewController+BottomPalette.swift` uses obfuscated class/selector strings (`"_UINavigationBarPalette"` and `"_setBottomPalette:"` reversed) to create a palette, initialize it with the provided view via `initWithContentView:`, and assign it to `navigationItem._bottomPalette`.

```swift
extension UIViewController {
    func addNavigationBarPalette(_ view: UIView)
}
```

### Integration pattern (from `SessionCalendarViewController`)

```swift
// 1. Store as a property — it must be retained
private let compactCalendarView: NNCompactCalendarView

// 2. Initialize with the session's date range + current events
self.compactCalendarView = NNCompactCalendarView(
    dateRange: cleanDateRange,
    events: events
)
super.init(nibName: nil, bundle: nil)
self.compactCalendarView.delegate = self

// 3. In viewDidLoad (or similar), set a fixed height and attach
let compactCalendar = compactCalendarView
compactCalendar.frame.size.height = 70
addNavigationBarPalette(compactCalendar)
```

**Critical details:**

- **Set `frame.size.height` before calling `addNavigationBarPalette`.** The palette honors the content view's intrinsic/explicit height. A height of 70pt works well for this compact strip.
- **Retain the view.** Store it on the view controller; the palette does not take ownership in a way you can reach later, and you'll want to call `scrollToWeek(containing:)` / `updateEvents(_:)` on it as state changes.
- **Delegate plumbing:** Adopt `NNCompactCalendarViewDelegate` on the hosting VC and wire the selected date to whatever scrolls the main content (e.g., scroll a list to the tapped day, highlight events, etc.).

### Typical delegate implementation

```swift
extension MyViewController: NNCompactCalendarViewDelegate {
    func calendarView(_ calendarView: NNCompactCalendarView, didSelectDate date: Date) {
        selectedDate = date
        scrollToDate(date)          // scroll your list/collection to the tapped day
        highlightEventsFor(date)    // visual highlight in your content area
    }
}
```

### Keeping events in sync

When events change (add/edit/delete), rebucket and push into the calendar:

```swift
let bucketed = events.reduce(into: [Date: [SessionEvent]]()) { dict, event in
    let key = Calendar.current.startOfDay(for: event.startDate)
    dict[key, default: []].append(event)
}
compactCalendarView.updateEvents(bucketed)
```

### Syncing the calendar to scroll position

When the user scrolls the main content and crosses a day boundary, call:

```swift
compactCalendarView.scrollToWeek(containing: newVisibleDate, animated: true)
```

This keeps the week strip in lockstep with the content below.

---

## 5. Caveats & Gotchas

- **Private API risk:** `addNavigationBarPalette` relies on `_UINavigationBarPalette`. It's been stable across recent iOS versions but is not guaranteed by Apple. Obfuscated strings help avoid static-analysis rejection, but test on each new iOS major.
- **`init?(coder:)` is a `fatalError`.** Do not instantiate from Interface Builder.
- **`updateEvents` vs `init` signatures differ** — init takes `[SessionEvent]`, update takes `[Date: [SessionEvent]]`. Don't pass a flat array to `updateEvents`.
- **Week indexing assumes Sun–Sat.** `calculateWeeks()` hard-codes `weekday == 7` as the end-of-week marker. Locales with Monday-first calendars will still render correctly because of `yearForWeekOfYear`/`weekOfYear` anchoring, but the column order in cells comes from `calendar.veryShortWeekdaySymbols` so it follows the user's locale.
- **Height:** Item `sizeForItemAt` returns height 50; the palette frame is 70. The extra 20pt is breathing room for the month/year stack on the left.
- **Out-of-range taps are silently ignored** — no delegate callback, no haptic.

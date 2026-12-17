# TrainingTracker

A simple iOS strength-training log that replaces FitNotes 2. Milestone 1 is a plain "wireframe" build: system styling only, so the real design can be done in Figma first.

## What's in milestone 1

- **Today**: a big START button. Between START and FINISH you add exercises, log sets (weight, reps, done), and see last time's numbers next to each set. FINISH shows a summary and saves the workout to Apple Health.
- **Rest timer** starts when you tick a set done. It has −15 / +15 / Skip, and a notification fires when rest is over, even with the phone locked.
- **Exercise variants**: one exercise can have variants such as "Single arm" whose weight is logged per side. History can be filtered per variant.
- **Exercises**: library grouped by category, with history, best set and an estimated 1RM graph.
- **History**: workouts by month, with start, finish, duration, volume and notes.
- **Import from FitNotes 2** (Settings → Import, or on first launch): the workout CSV and the body tracker CSV. One-arm and one-leg copies (e.g. "Cable Single Arm Row") are offered as variants of the main exercise.

## Design (from Figma, Dec 2026)

The app is moving from the plain wireframe look to Gorm's Figma design, one step at a time. Colours, fonts (SF Mono and SF Rounded) and shared pieces such as the menu button, hairlines and pill buttons live in `TrainingTracker/Views/Theme.swift`. A menu replaces the tab bar (`AppShell.swift`).

## Run it on your iPhone (free Apple account)

1. Open `TrainingTracker.xcodeproj` in Xcode 16 or later.
2. Select the **TrainingTracker** target → **Signing & Capabilities** → set **Team** to your personal team (your Apple ID).
3. If Xcode says the bundle identifier is taken, change `se.gorm.TrainingTracker` to something unique.
4. Check **HealthKit** is listed under capabilities. If not, click **+ Capability** → HealthKit.
5. Plug in the iPhone, pick it as the run destination, press **Run** (⌘R).
6. First time only, on the iPhone: Settings → Privacy & Security → **Developer Mode** on (restarts), then Settings → General → **VPN & Device Management** → trust your developer certificate.

With a free account the app stops opening after 7 days. Plug in and press Run again; your data stays on the phone.

## Import your FitNotes 2 history

Export the workout log and the body tracker from FitNotes 2 as CSV, save them in Files (or AirDrop them to the phone), then in the app go to Settings → Import from FitNotes 2.

## Project layout

- `TrainingTracker/Models` – SwiftData models (exercise, variant, workout, set, body measurement)
- `TrainingTracker/Views` – SwiftUI screens
- `TrainingTracker/Import` – FitNotes 2 CSV parser and importer
- `TrainingTracker/Services` – rest timer and Apple Health
- `Tools/ImportCheck` – checks the parser against real exports on any machine with Swift:
  `swiftc TrainingTracker/Import/FitNotesParser.swift Tools/ImportCheck/main.swift -o check && ./check workouts.csv bodytracker.csv`
- `Design/wireframes` – one SVG per screen, ready to drag into Figma

# WERKSWidgets (rest timer Live Activity)

The app already starts, updates and ends the Live Activity. Xcode needs a widget extension
target to draw it. One-time setup in Xcode:

1. File > New > Target... > **Widget Extension** > Next.
2. Product Name: **WERKSWidgets**. Untick "Include Configuration App Intent".
   Tick **Include Live Activity**. Finish. If asked to activate the scheme, choose Activate.
3. Xcode puts template files into this folder. In the Project navigator, delete
   `WERKSWidgets.swift`, `WERKSWidgetsBundle.swift`, `WERKSWidgetsLiveActivity.swift`
   and `AppIntent.swift` if they appear (Move to Trash). Keep `Assets.xcassets` and `Info.plist`.
   The files from the repo (`WerksWidgetBundle.swift`, `RestTimerLiveActivity.swift`,
   `RestActivityAttributes.swift`) stay.
4. Select the WERKSWidgets target > Signing & Capabilities > pick the same Team as the app.
   Set its Minimum Deployment to iOS 18.0.
5. Run the WERKS scheme on the phone. Log a set: the rest timer shows on the lock screen
   and in the Dynamic Island.

`RestActivityAttributes.swift` is also in `TrainingTracker/Services/`: keep both copies the same.

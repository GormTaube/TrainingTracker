import SwiftUI
import WidgetKit

/// The WERKS widget extension: for now only the rest timer's Live Activity.
@main
struct WerksWidgetBundle: WidgetBundle {
    var body: some Widget {
        RestTimerLiveActivity()
    }
}

import SwiftUI

/// Maps a tab to its view.
struct TabContentView: View {
    let model: NotchViewModel
    let environment: AppEnvironment
    let onSettings: () -> Void

    var body: some View {
        Group {
            switch model.selectedTab {
            case .clipboard:
                ClipboardTabView(service: environment.clipboard, snippets: environment.snippets, state: environment.clipboardTab)
            case .tray:
                TrayTabView(store: environment.tray, airDrop: environment.airDrop, clipboard: environment.clipboard)
            case .timer:
                TimerTabView(service: environment.pomodoro)
            case .island:
                IslandTabView(environment: environment, onOpenTab: model.select)
            case .calendar:
                CalendarTabView(service: environment.calendar)
            case .music:
                MusicTabView(nowPlaying: environment.nowPlaying, audio: environment.audioOutput)
            case .dev:
                DevTabView(service: environment.dev, ci: environment.ci)
            case .agents:
                AgentsTabView(service: environment.agents)
            case .tools:
                ToolsTabView(
                    model: model,
                    clipboard: environment.clipboard,
                    keepAwake: environment.keepAwake,
                    notes: environment.quickNotes,
                    drafts: environment.toolDrafts,
                    shortcuts: environment.shortcuts,
                    microphone: environment.microphone,
                    onSettings: onSettings
                )
            }
        }
        .padding(.horizontal, NotchMetrics.contentPadding)
        .padding(.top, 6)
        .padding(.bottom, 12)
    }
}

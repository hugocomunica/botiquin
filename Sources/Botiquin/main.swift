import Foundation

// `Botiquin --quick-check` is the weekly reminder's run: no window, only a notification if needed.
if CommandLine.arguments.contains("--quick-check") {
    Reminder.quickCheck()
    exit(0)
}
BotiquinApp.main()

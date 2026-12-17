import AppKit

let launchOptions = LaunchOptions.parse(CommandLine.arguments)
Log.verbose = launchOptions.verbose
if let path = launchOptions.logPath { Log.open(path: path) }
let app = NSApplication.shared
let delegate = AppDelegate(options: launchOptions)
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

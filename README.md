# Notch Reader

A teleprompter for the Mac that lives in the camera notch. Your script sits directly under
the camera, so you keep eye contact while you read. It follows your voice and waits when
you stop.

The app installs as **Notch**. It runs entirely on your Mac: no account, no network, no
analytics. Speech recognition is Apple's on-device recogniser.

- A black panel hangs from the notch and shows four lines of your script, with the line
  you are reading brighter than the rest.
- **Word tracking** moves the script to the words you actually say. Skip a sentence or go
  off script and it finds you again.
- **Speak to scroll** rolls at a steady speed while you talk and pauses when you stop.
- The panel is hidden from screen recordings and screen sharing. You see it, your audience
  does not.
- A simple editor keeps your scripts as plain `.txt` or `.md` files in a folder you choose.

## What you need

- A Mac running macOS 14 (Sonoma) or later. It was built and tested on Apple Silicon
  MacBooks with a notch. On a display without a notch the panel becomes a small pill at the
  top centre of the screen.
- Apple's Command Line Tools (free, a few minutes to install). Full Xcode is not needed.
- An internet connection for the first build, which downloads one small dependency.

## Download and install

There is no installer to download. You build the app on your own Mac with one command,
which takes about a minute. Building it yourself also means macOS will not block it as an
unknown download.

**1. Install Apple's Command Line Tools.** Open the Terminal app and run:

```bash
xcode-select --install
```

Click Install in the window that appears and wait for it to finish. If it says the tools
are already installed, carry on.

**2. Get the code.** Either with git:

```bash
git clone https://github.com/freakngenius/Notch-Reader.git
cd Notch-Reader
```

or without git: on the GitHub page click **Code**, then **Download ZIP**, unzip it, and in
Terminal type `cd ` (with a space), drag the unzipped folder onto the Terminal window and
press Return.

**3. Build and install.**

```bash
bash Scripts/build-app.sh --install
```

This builds the app, puts it in `~/Applications/Notch.app` (the Applications folder inside
your home folder) and opens it. When it finishes you will see a small icon in the menu bar
and the editor window.

To open it again later, open `~/Applications/Notch.app` from Finder or Spotlight. To have
it start with your Mac, turn on **Launch at login** in Settings.

## Using it

1. Notch lives in the menu bar and has no Dock icon. Click its icon and choose
   **Open Editor**.
2. Click **+** to make a new script, or pick the sample script in the sidebar. Type or
   paste your text. It saves by itself.
3. Press **Play** in the toolbar. The panel grows out of the notch and shows your script.
4. Start reading out loud. The script moves with you.
5. Move the pointer over the panel for controls: play and pause, restart, speed, text
   size, follow mode, and a button that tucks the panel back into the notch.

The first time you press Play, macOS asks for two permissions:

- **Microphone**, so the script can follow your voice.
- **Speech Recognition**, so the app can match your words to the script. This happens on
  your Mac.

If you say no to Speech Recognition, the app still works in speak-to-scroll mode, which
only needs the microphone.

Scripts are ordinary text files in `~/Documents/Notch Scripts`. You can change the folder
from the editor toolbar or in Settings, and a synced folder such as iCloud Drive or Dropbox
works. Edits you make while a script is playing show up in the notch straight away.

### The two follow modes

| Mode | What it does | Good for |
|---|---|---|
| Word tracking | Listens to what you say and keeps the bright line on those words | Reading a script word for word |
| Speak to scroll | Scrolls at the speed you set while you talk, stops when you stop | Bullet points, loose notes, languages the recogniser does not support |

Switch between them with the mode button on the panel, in Settings, or with ⌃⌥M.

## Keyboard shortcuts

They work from any app, including while another app is full screen. You can change them in
Settings › Hotkeys.

| Action | Shortcut |
|---|---|
| Play / pause | ⌃⌥P |
| Restart from the top | ⌃⌥R |
| Speed up / slow down | ⌃⌥] / ⌃⌥[ |
| Text bigger / smaller | ⌃⌥= / ⌃⌥- |
| Next / previous line | ⌃⌥↓ / ⌃⌥↑ |
| Switch follow mode | ⌃⌥M |
| Show / hide the panel | ⌃⌥H |
| Open the editor | ⌃⌥E |

## Settings

Font, text size, number of visible lines, which line is the reading line, stepped or smooth
scrolling, scroll speed, panel width, corner radius, glow on or off and its colour,
microphone, recognition language, follow mode, silence timeout, speak threshold, launch at
login, scripts folder and shortcuts. Changes apply to the notch immediately and are
remembered.

## Updating and removing

To update, get the latest code (`git pull`, or download the ZIP again) and run the build
command again. macOS asks for the microphone and speech permissions again after every
rebuild, because each build is signed fresh on your Mac.

To remove it, choose Quit from the menu bar icon, delete `~/Applications/Notch.app`, and
if you want to clear its settings run:

```bash
defaults delete com.notchreader.app
```

Your scripts folder is left alone.

## Troubleshooting

- **The build command fails straight away**: check that step 1 finished. Run
  `swift --version` in Terminal. It should print a version of 5.9 or later.
- **No notch, or an external display**: the panel becomes a floating pill at the top centre
  of the main display.
- **Speech Recognition was denied**: open System Settings › Privacy & Security › Speech
  Recognition and turn on Notch, then switch the mode back to word tracking.
- **The script does not move**: check System Settings › Privacy & Security › Microphone,
  then Settings › Voice in the app to pick the right microphone. "System default" follows
  whatever macOS is using.
- **Word tracking holds still**: it waits when it is unsure instead of jumping. Read the
  next few words of the current line and it catches up within about four words. You can
  nudge it with ⌃⌥↓.
- **The voice level looks stuck on "speaking"**: some microphones report several channels
  and one of them carries only background noise. The app follows the loudest channel and
  adapts its threshold to the room, but a specific device chosen in Settings › Voice can
  behave better than the system default.
- **I cannot find the menu bar icon**: it sits a little way in from the right edge so the
  open panel never covers it. Hold ⌘ and drag it to move it.
- **The hover controls do not appear**: a script has to be loaded and the panel open.
  Press ⌃⌥H if you hid the panel.

## For developers

Swift 5.9, AppKit hosting SwiftUI, Swift Package Manager only. There is no Xcode project.

| Script | Purpose |
|---|---|
| `Scripts/build-app.sh [--install] [--debug]` | Builds `build/Notch.app` (Info.plist, icon, ad-hoc signature) and optionally installs it |
| `Scripts/test.sh` | Runs the unit tests |
| `Scripts/run-dev.sh [flags]` | Debug build launched with verbose logging and the panel visible to screenshots |
| `Scripts/qa-synthetic-audio.sh` | Speaks the sample script with `say` and checks the aligner follows it to the end |

```
Sources/NotchReaderCore   pure logic: tokenizer, markdown strip, layout, aligner, voice activity, geometry, player, settings
Sources/NotchReader       the app: notch panel, editor, settings, audio and speech
Sources/nr-align-check    synthetic-audio alignment check
Tests/NotchReaderTests    unit tests
Scripts/                  build, run, test and QA helpers
```

Things worth knowing before you change anything:

- **Tests run through `Scripts/test.sh`, not `swift test`.** Command Line Tools ship
  neither XCTest nor Swift Testing, so the test files use the XCTest API through a small
  shim and a generated registry. With full Xcode you can delete the shim target, turn
  `NotchReaderTests` back into a `.testTarget` and use `swift test`.
- **Always launch through `open` or `Scripts/run-dev.sh`.** If you run the binary from a
  shell, macOS attributes the microphone and speech prompts to the terminal's parent app
  and the app is killed for a missing usage description.
- **The speech recogniser is restarted every 50 seconds**, keeping the last committed
  words, because Apple limits the length of one recognition request.
- **The one dependency is [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts)**
  (MIT), pinned to 1.10.0 because later versions need macro plugins that only ship with
  full Xcode.

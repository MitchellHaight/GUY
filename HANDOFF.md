# GUY handoff

Read `PLAN.md` for the design and the rules. This file is the state of things.

## Run it
- `./build.sh` builds, signs and installs `~/Applications/GUY.app`. `./build.sh open` also starts it. After that it's a double-click.
- `swift test` runs the core tests.
- `.build/debug/GUY --snapshots previews` draws every screen without showing a window. Data in the `example-` pictures is made up, lives in memory, and is labelled.
- `.build/debug/GUY --test <folder>` runs the real app on a throwaway memory with no microphone. Commands on standard input: `say <text>`, `hear <sound file>`, `key`, `mode <pane>`, `state`, `shot <name>`, `volume 0`, `unlocked`, `done`, `quit`. Add `-wake NO` or `-speak NO` to override settings. It speaks out loud unless you send `volume 0`, and an empty memory triggers the morning greeting.

## Where things live
- Memory: `~/Library/Application Support/GUY/guy.db`. Settings: defaults domain `local.guy`. Secrets: Keychain service `local.guy`.
- `Sources/GuyCore` has no interface and holds the logic. `Sources/GUY` is the app; `Guy.swift` is the centre of it.

- `Hands.swift` works a `Stage`: the real Mac, or `FakeStage` in a `--test` copy, which never touches a real app. Test commands for it: `page mail`, `page evil`, `steps`. Also `mailbox` (a pretend inbox), `explain <text>`.
- `Island.swift` is GUY at the notch: strip, panel and conversation in one shape, laid out after the Notch+ app at the owner's request: flat near-black, title and one button in the corners, rows and tiles, a dock along the bottom. `Hover.swift` (GuyCore, tested) decides when it opens and closes. `guy.full` shows the floating pieces. Test commands: `hover tasks`, `hover off`, `full`, `full off`, `point x y` (a pretend pointer, measured from the middle of the notch) and `click x y`.
- `British.swift` writes British sounds into his words before Voicebox speaks them, because Voicebox gives every English voice American pronunciations. The word list is `Resources/british.txt`, made from misaki's (see CREDITS). It goes by `/generate/stream`; the other route strips the marks. Words not in the list still come out American.
- `Eyes.swift` reads the screen, `Errands.swift` does background research and page checks, `Mail.swift` reads Gmail and writes drafts. The iPhone app is `iPhone/GUY.xcodeproj` with `Sources/Phone`.

## Learned the hard way
- Give the model whole examples of each step. With a shorthand list it invented its own shapes and wasted two steps.
- His own voice comes out of the speakers, so "stop" only counts when his current sentence doesn't contain it.
- Actions from the brain run as they arrive, before the words. They used to run at the end, and cutting GUY off lost a task he'd said he'd saved.
- Apple's recogniser needs `AssetInventory.reserve` first. When asked to finish early it sometimes returns only a full stop, so `Ears.heard` keeps the words it had.
- `-key NO` settings arrive as text, so read them with `d.bool`, never `as? Bool`.
- Looks: `Sources/Shared/Theme.swift` holds colour, type, controls and frame marks; `Faces.swift` holds the four instruments. `GUY --snapshots <folder>` draws every screen, `-theme arc` just one look. A widget covered by another window draws nothing on purpose; send `seen` to a `--test` copy to check.
- The orb draws on its own display link and stops when hidden. MTKView's own clock kept running for a window nobody could see.
- GUY does nothing while the screen is locked. Reminders wait for the unlock.
- Signing is ad hoc, so macOS may ask for permissions again after a rebuild. `GUY_SIGN="certificate name" ./build.sh` uses a real certificate.

- AVAudioPlayerNode throws an Objective-C exception, which Swift can't catch, if the speakers drop out as it starts. `GuyCatch` turns that into a failed start, and the words stay on screen. The crash was seen once in a test and hasn't been reproduced since.
- He never opens the microphone after coming out on his own unless hands-free is on. The hotkey answers him.
- Slashed dates in a spreadsheet are read day first or month first according to the rest of the file. If the file can't settle it, the working says how it was read.

- Voicebox: only one big voice model fits in 16 GB of memory at a time. Two at once pushed the Mac into 14 GB of swap. Kokoro makes a 4-second line in about 0.6 seconds. If Voicebox is his voice and it is closed, GUY opens it hidden and closes it again when he quits. Its engine outlives its window, so GUY also calls `/shutdown`. From cold it takes about 16 seconds to answer, and he uses the Mac's voice until then.

## Not done
See "Waiting on the owner" in `PLAN.md`.
- Voice: "GUY Daniel" is the owner's pick (2026-12-25), made more British. "GUY Daniel Deep", "Close", "Suit" and "Crisp" are the same ready-made Kokoro voice reshaped with Voicebox effects; the speeds are in `Voice.pace`. Voicebox refuses blended Kokoro voices.
- Looks: `Theme.kin` says which older look a blue one borrows type and buttons from. `Theme.wide` looks fill the screen; the rest are one group you drag.

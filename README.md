# GUY

A personal assistant that lives in a Mac's notch. Point at it for a small panel, press a hotkey to talk, or say "expand" for the full view. He listens and answers out loud. He keeps your tasks, hours, workouts, meetings and income, and calls you out when you keep pushing something.

Native Swift, macOS 26 or later, no outside packages. Speech is recognised on the Mac. Answers that need thinking go to the Claude command line app if it's installed and signed in, or to a local Ollama model.

What he does:
- **Explain anything.** Point at it or select it, then Option+Shift+E or "what's this?". Selected text also works from any app's Services menu, with no permissions.
- **Hands-free**, off until you turn it on. Say what you want done and he uses your apps. He asks before sending, buying, deleting, posting or quitting, and stays out of password apps. Say "stop", press a key or move the mouse and he lets go.
- Plans your day, sorts a brain dump, breaks up stuck tasks, tracks goals and bills, watches pages, researches things in the background, and takes back his last change when you say "undo that".
- Reads your email when asked and puts replies in Drafts. He can't send them.
- An iPhone app that syncs with the Mac over your own Wi-Fi.

- Run it: `./build.sh open`
- Test it: `swift test`
- How it's designed: [PLAN.md](PLAN.md). Where things stand: [HANDOFF.md](HANDOFF.md).

Your data stays in `~/Library/Application Support/GUY` and your keys in the Keychain. Neither is ever in this folder.

Borrowed ideas and their licences are in [CREDITS.md](CREDITS.md).

All type is set in fonts that come with macOS.

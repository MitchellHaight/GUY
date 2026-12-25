# GUY

A personal assistant that lives in a Mac's notch. Press a hotkey and he comes out, listens, and answers out loud. He keeps your tasks, hours, workouts, meetings and income, and calls you out when you keep pushing something.

Native Swift, macOS 26 or later, no outside packages. Speech is recognised on the Mac. Answers that need thinking go to the Claude command line app if it's installed and signed in, or to a local Ollama model.

- Run it: `./build.sh open`
- Test it: `swift test`
- How it's designed: [PLAN.md](PLAN.md). Where things stand: [HANDOFF.md](HANDOFF.md).

Your data stays in `~/Library/Application Support/GUY` and your keys in the Keychain. Neither is ever in this folder.

The typeface is Urbanist, copyright 2021 The Urbanist Project Authors (https://github.com/coreyhu/Urbanist), under the SIL Open Font License 1.1 (https://scripts.sil.org/OFL).

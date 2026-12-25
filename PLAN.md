# GUY: plan

Written 2026-12-24 from the owner's brief. Architecture: fully native Swift app (the owner, 2026-12-24).
Status lives in HANDOFF.md.

## Goal
One character on the owner's Mac who knows their tasks, meetings, hours, workouts and income from real data, comes out of the notch when called, and says the true thing like a brother would.

## Look: things seen through AR glasses
Sleek, realistic, close to Jarvis. Nothing cartoonish, no characters, nothing that bounces. Every piece sits on its own smoked glass so it reads over any window. The blue four (Reactor, Cobalt, Orbit, Horizon) came from the owner's two favourites, Core and Signal: blue glass at 90%, every colour at least 4.5 to 1 against it even over a white page, one accent for things to press, a light-up under the pointer, and solid glass when Reduce Transparency or Increase Contrast is on (from Apple's guidelines). Core is the default: separate readings round the edge of the view, the middle left clear. Every gauge shows a real number. The owner picks the look; the ones not picked go afterwards.

## Shape of the code
- `Sources/GuyCore`: no UI. SQLite store, push streaks, hour log, workouts, income sums, next-meeting logic, wake phrase, quick answers, brain clients, reply parser. Unit tested.
- `Sources/Shared`: the looks, instruments (Metal) and widget views, for the Mac and the phone.
- `Sources/GUY`: the app. Notch panel, desktop widget, orb (Metal), microphone, voice, hotkey, Notes import, calendars, settings.
- No outside packages.

## Rules the code has to keep
- Quit means quit: no background helper, no login item. Child processes die with the app.
- Secrets only in the Keychain.
- Notes is only ever read.
- Every number is recomputed from its rows when shown. A confirmed month that no longer matches its rows is flagged.
- Income is recorded only after the owner says yes to a figure GUY has already shown.
- Empty screens say what to add. Nothing invented.
- He appears unasked rarely, and the owner controls how often.
- He starts small, at the notch, every time (the owner, 2026-12-25). Three sizes: a strip either side of the notch, a panel that opens under the pointer or the hotkey, and the full view of floating pieces, only when asked (Expand, or "expand") and gone again with Collapse, or "collapse".
- While Clatt is running, the notch itself and the few points beside it are Clatt's. GUY opens from the two ends of his strip.

## Milestones
1. App shell, notch panel, orb
2. Hotkey (Option+Shift+G) and wake phrase ("Hey GUY")
3. Listening and speaking
4. Brain: pick the strongest, stream, speak by sentence
5. Tasks and Notes import
6. Google Calendar (directly, or through the Mac's Calendar)
7. Hour log: ask and confirm
8. Workout log, runs included. Strava is out for now (the owner, 2026-12-24)
9. Businesses and income, confirmed together
10. Floating pieces that change shape, now the full view
11. Personality: three-day call-out, first open of the day
12. Impatient-user pass, number audit, spoken-copy pass

## State, 2026-12-24
Built: 1 to 5, 7 to 12, and the interface and both routes for 6. Checked in throwaway copies of the real app: spoken commands from recorded clips, brain replies, tasks, hours and corrections, workouts, a reminder, the call-out, income by hand, from a CSV and from a web link (total recalculated separately, equal to the cent), the agreed-then-changed flag, vague and impatient requests, quitting and force quitting. Checked on the owner's screen: launch, notch, widget, microphone, the add-a-business form.
Not yet checked with real data: Google Calendar, Notes import, a full day of use.

## Decided since the brief
- The microphone is off until the hotkey is pressed. The wake phrase only listens in hands-free mode, which is off by default.
- The code is public. Nothing personal goes in this folder: no data, screenshots of the real screen, names or keys.
- The voice comes from Voicebox and its small Kokoro model, using a ready-made British voice. Voices designed from a written description took 7 seconds or more a line on this Mac, too slow for talking. No recordings of anyone.
- Order of work: everything in the original brief, then four new looks (done) and the iPhone app, then the confirmed new features.

## Added after the brief (confirmed by the owner, 2026-12-24)
Built: explain anything, hands-free, email into tasks and drafts, sleep from the iPhone, day plan and replan, stuck-task steps, brain dump, undo, hours that fill themselves in, useful or not, meeting brief, memory list, evening wrap-up, goals, bills, page watch, hand off a job, spoken music controls.
Tested only with made-up data: hands-free (a pretend mail app), email (a pretend inbox), sleep (permission only, no real nights).
"What did they just say?" (the Mac's sound) is tested with a sound file, not with a real call.

## Hands-free, the rules in code
- `Gate` in `Moves.swift` judges every step before it happens. It isn't a request to the model, so words on a screen can't talk past it.
- With someone else's words in front of him (email, selected text), only the actions named for that turn can run.
- He asks for "yes, send", not a plain yes.

## Waiting on the owner (ask first)
- Accessibility for GUY (hands-free and reading what's under the pointer), Screen Recording (only for pictures of things words can't describe).
- Gmail: their own Google client ID.
- A signing certificate on this Mac, so permissions survive rebuilds. Needed before macOS 27.3.
- Calendar and Notes access, after the certificate.
- Optional: Ollama and a Qwen3 model as the offline brain.

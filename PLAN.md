# GUY: plan

Written 2026-12-24 from the owner's brief. Architecture: fully native Swift app (the owner, 2026-12-24).
Status lives in HANDOFF.md.

## Goal
One character on the owner's Mac who knows their tasks, meetings, hours, workouts and income from real data, comes out of the notch when called, and says the true thing like a brother would.

## Look: "Depth, with instruments"
AR glasses you're always wearing: sleek, realistic, close to Jarvis. Only light over the desktop, with a soft dimming behind the words and no panel edge. Nothing cartoonish, no characters, nothing that bounces. Four looks, picked in Settings or the menu bar: Arc (reactor rings), Flight (a pilot's display), Gold (the lens inside the suit), Mind (a globe of points). Each has its own instrument, type, controls and frame marks. The first four looks were playful; they were rejected and live only in the git history.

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
- Hover on the notch belongs to Clatt while Clatt is running. GUY comes when called.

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
10. Desktop widget that changes shape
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

## Waiting on the owner (ask first)
- A signing certificate on this Mac, so permissions survive rebuilds. Needed before macOS 27.3.
- Calendar and Notes access, after the certificate.
- Optional: Ollama and a Qwen3 model as the offline brain.

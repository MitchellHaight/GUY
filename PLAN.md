# GUY: plan

Written 2026-12-24 from the owner's brief. Architecture: fully native Swift app (the owner, 2026-12-24).
Status lives in HANDOFF.md.

## Goal
One character on the owner's Mac who knows their tasks, meetings, hours, workouts and income from real data, comes out of the notch when called, and says the true thing like a brother would.

## Look: "Depth, with instruments"
Clatt's current glass (black flowing out of the notch into clear Liquid Glass, fine double edge, Urbanist in light weights) plus a thin Iron Man instrument layer: hairline arcs, ticks, cyan for calm and amber for effort. The orb is a glass ball with a small light inside made of pixels, a nod to Clatt's old pixel coin. That light looks at the pointer, blinks and breathes.

## Shape of the code
- `Sources/GuyCore`: no UI. SQLite store, push streaks, hour log, workouts, income sums, next-meeting logic, wake phrase, quick answers, brain clients, reply parser. Unit tested.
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
Built: 1 to 5, 7 to 11, and the interface and both routes for 6. Checked in throwaway copies of the real app: wake phrase and spoken commands from recorded clips, brain replies, adding tasks, hours and corrections, a gym session with sets, a run, a reminder, the call-out, income agreed and then flagged when it changed, quitting and force quitting. Checked on the owner's screen: launch, notch, widget, microphone, the add-a-business form.
Not yet checked with real data: Google Calendar, Notes import, CSV and web-link income, a premium or Voicebox voice, a full day of use.

## Waiting on the owner (ask first)
- Install Voicebox for the Jarvis-style voice. Until then he uses the Mac's British voice.
- A signing certificate on this Mac, so permissions survive rebuilds.
- Calendar connection.
- Optional: Ollama and a Qwen3 model as the offline brain.

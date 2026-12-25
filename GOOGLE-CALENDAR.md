# Connecting Google Calendar

GUY only ever reads your calendar. There are two ways in.

## The easy way: through the Mac's Calendar
1. Open System Settings, Internet Accounts, Add Account, Google. Sign in and leave Calendars on. Skip this if your Google events already show in the Calendar app.
2. In GUY's settings, under Calendar, click **Use it** and allow access.

The Mac fetches new events on its own schedule. For the freshest copy, open Calendar, Settings, Accounts, and set Refresh Calendars to every minute or to push.

## The direct way: your own Google sign-in
This takes about ten minutes, once. Google changes these pages now and then, so a button may have moved.

1. Go to https://console.cloud.google.com and make a project. Call it GUY.
2. Open APIs & Services, Library. Find **Google Calendar API** and enable it.
3. Open Google Auth Platform and press Get started. App name GUY, your own email for support and contact, audience **External**.
4. Under Audience, add your own Google address as a test user.
5. Under Clients, create a client of type **Desktop app**. Google shows a client ID and a client secret.
6. In GUY's settings, open "Or sign in to Google directly" and paste both. Press Sign in.
7. Your browser opens. Google warns that it hasn't checked this app. It's your own app, so choose Advanced, then continue, and allow it to see your calendar.

The ID, the secret and the sign-in go into the macOS Keychain. Nothing goes in a file.

**It signs you out every week.** Google does that to apps in Testing. Under Audience, press **Publish app**, then sign in again from GUY's settings. If Publish is greyed out, fill in the Branding page first. Some people report it staying greyed out; if that happens, use the easy way.

## Email, if you want it
Use the same project and the same client ID and secret.

1. In APIs & Services, Library, enable the **Gmail API** as well.
2. In GUY's settings, under Email, paste the ID and secret and press **Sign in to Gmail**.
3. Tick both email boxes on Google's page: one to read, one to manage drafts.

Google's permission for drafts also covers sending. GUY has no code that sends, so nothing goes out until you press Send yourself.

<img src="docs/assets/app-icon.png" width="96" align="right" alt="Suhail Akhtar's Next Meeting icon">

# Suhail Akhtar's Next Meeting

Made by [Suhail Akhtar](https://github.com/gitSambhal).

A Mac menu bar app that shows your meetings for today and the next 7 days.
It reads Google Calendar through the macOS Calendar app.

- The icon shows how many meetings are left today.
- The icon turns amber with a countdown in the 15 minutes before a meeting.
- Shortly before a meeting starts, and while it runs, the icon becomes a **Join** button. The default is 1 minute before. Change it in the ellipsis menu: 1, 2, 5 or 10 minutes.
- Right-click (or Control-click, or Option-click) the icon to open the agenda at any time.
- Click a meeting in the agenda to see guests, organizer, location and description.
- **Snooze** quiets a meeting for 1, 5 or 10 minutes: the Join button, the colored card and the menu bar cues go gray. Use the Snooze button in a meeting's details, or the ellipsis menu.
- Choose System, Light or Dark for the agenda in the ellipsis menu.

See the live preview on the project website.

## Requirements

- macOS 15 or newer
- Xcode command line tools (to build from source)
- Your Google account added in System Settings, Internet Accounts, with Calendars turned on

## Install with Homebrew

```bash
brew install --cask gitSambhal/tap/next-meeting
```

## Build and install

```bash
./build.sh            # builds build/Next Meeting.app
./build.sh install    # also copies it to ~/Applications and starts it
```

The first start asks for calendar access.

## Test the Join button

Open the agenda, click the ellipsis menu, and click **Add test meeting (in 2 min)**.
Click **Remove test meetings** when you finish.
The test meeting goes to an "On My Mac" calendar when one exists. Otherwise it goes to your default calendar.

## Make the website images

The images in `docs/assets/` are real renders of the app views with sample data (no real meetings).

```bash
for k in idle soon join live snoozed live-hero; do
  "build/Next Meeting.app/Contents/MacOS/NextMeeting" --snapshot $k "$PWD/docs/assets"
done
```

Each run writes a dark and a light popover image, and the menu bar icons.

## Publish the website (GitHub Pages)

The `docs/` folder is the website.

1. Push this repository to GitHub.
2. Open the repository Settings, then Pages.
3. Set Source to **Deploy from a branch**, branch `main`, folder `/docs`.
4. In `docs/index.html` and this file, replace `gitSambhal` with your GitHub user name.

## Publish a release (the download link)

```bash
./build.sh
ditto -c -k --keepParent "build/Next Meeting.app" build/Next-Meeting.zip
gh release create v1.0.0 build/Next-Meeting.zip --title "Next Meeting 1.0.0" --notes "First release"
```

The app is signed with an ad-hoc signature and is not notarized.
Users must right-click the app and click Open the first time.

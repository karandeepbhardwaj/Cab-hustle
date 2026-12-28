# Cab Hustle

Checks Uber and Lyft for the same trip and shows you the cheaper ride. Built for Toronto and Montréal.

![Planning a trip, checking both apps, comparing fares and watching Uber](docs/screens.png)

*Screenshots use stand-in fares.*

## Auto: it checks for you

1. Pick where you're going and tap **Compare fares**.
2. The edges of the screen glow while Uber's fares are read in the background.
3. Lyft opens for a few seconds, its fares are read off the screen, and you're brought back.
4. You see like-for-like fares, with UberX against a standard Lyft and XL against XL.
5. Tap **Watch Uber** to re-check Uber every 45 seconds for up to 10 minutes.
6. Tap **Book** to open that app with the trip filled in.

## Live: it watches while you flip

<img src="docs/live.png" alt="Live mode: choosing a trip, starting the recording, the first fare, and the verdict" width="800">

1. Switch to **Live**, tap **Compare fares**, then **Start recording**.
2. Open Uber and Lyft, and flip between them as often as you like.
3. Each fare is read as it appears. You get a notification with the first fare, then one whenever the cheaper app
   or a price changes. Tap it to jump to the app it names.

iOS hides notification banners during a recording unless you turn on **Settings → Notifications → Screen Sharing → Allow
Notifications**. Without it, Live still works: come back to Cab Hustle to see which is cheaper.

The recording stops when you close Live in Cab Hustle, or after 30 minutes. Live needs no Shortcut and no Uber sign-in here.

## How it works

iOS doesn't let one app read or control another, or draw over it, so each side is read in the way iOS allows:

- **Uber** still offers rides on the web. Its page stays open behind the interface, signed in as you, and
  [`FareExtractor.js`](CabHustle/Resources/FareExtractor.js) finds prices by how they look, not by class names.
- **Lyft** closed its ride website, so its fares only exist in its app. A Shortcut opens Lyft, takes a screenshot and passes it
  back, and [`ScreenshotReader.swift`](CabHustle/Services/ScreenshotReader.swift) reads it on the phone.
  You can also pick a screenshot yourself.

- **Live** uses a screen recording extension, [`SampleHandler.swift`](CabHustleLive/SampleHandler.swift). It reads one frame a second
  in memory and never saves or sends it. iOS limits it to about 50 MB, so it uses the faster, less precise text reader and only
  believes a fare that is still there on a second look.

There's no server and no analytics. Your Uber sign-in lives in the app's web storage on your phone.

**Uber's and Lyft's terms restrict automated access.** This is a personal tool. Use it on your own account, at your own risk,
and expect App Store review to object to a public release.

## Set up Lyft once (Auto only)

Make a shortcut named exactly **Cab Hustle** with these actions, in order:

1. **Get Trip Link** (from Cab Hustle)
2. **Open URLs**, using the trip link
3. **Wait** 6 seconds. Use longer if Lyft is slow to show fares.
4. **Take Screenshot**
5. **Read Fares** (from Cab Hustle), using the screenshot

Choose Always Allow when iOS asks for permission the first time.

## Run it from Xcode

Open `CabHustle.xcodeproj` in Xcode 26, choose your team under Signing & Capabilities for both CabHustle and CabHustleLive, and run. It needs iOS 18 or later.

Add `-fixtures` to the scheme's launch arguments to use stand-in fares. This only works in debug builds.

## Put it on TestFlight

This needs a paid Apple Developer account. No Mac is required.

1. In [Identifiers](https://developer.apple.com/account/resources/identifiers/list), register an App Group,
   `group.com.karandeepbhardwaj.cabhustle`. Then register two App IDs, `com.karandeepbhardwaj.cabhustle` and
   `com.karandeepbhardwaj.cabhustle.live`, and turn on App Groups for both with that group selected.
2. In [App Store Connect](https://appstoreconnect.apple.com/apps), create an app with the first bundle ID.
3. Under Users and Access → Integrations, create a team API key with the **Admin** role and download the `.p8` file.
4. In this repository's Settings → Secrets and variables → Actions, add:

   | Secret | Value |
   | --- | --- |
   | `ASC_KEY_ID` | The key's ID |
   | `ASC_ISSUER_ID` | The issuer ID shown above the keys |
   | `ASC_KEY_P8` | Everything in the `.p8` file |
   | `APPLE_TEAM_ID` | Your 10-character team ID |

5. Run **Actions → TestFlight → Run workflow**. The workflow must be on `main` for the button to appear.
6. In App Store Connect, add yourself to an internal testing group. Internal builds don't wait for review.

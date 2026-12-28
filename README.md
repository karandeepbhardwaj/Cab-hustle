# Cab Hustle

Checks Uber and Lyft at the same time and shows you the cheaper ride. Built for Toronto and Montréal.

1. Pick where you're going.
2. The edges of the screen glow while both fares are read.
3. You see like-for-like fares, with UberX against a standard Lyft and XL against XL.
4. Tap **Watch prices** to re-check every 45 seconds for up to 10 minutes and see which way fares are moving.
5. Tap **Book** to open that app with the trip filled in.

## How it works

iOS doesn't let one app read or control another, or draw over it. Instead, Cab Hustle keeps Uber's and Lyft's
own web pages open behind its interface, signed in as you, and reads the fares they show.
[`FareExtractor.js`](CabHustle/Resources/FareExtractor.js) finds prices by how they look, not by class names,
so small site redesigns shouldn't break it. If a fare can't be found, you can open the page and see why.

There's no server and no analytics. Sign-ins live in the app's web storage on your phone.

**Uber's and Lyft's terms restrict automated access.** This is a personal tool. Use it on your own account, at your own risk,
and expect App Store review to object to a public release.

## Run it from Xcode

Open `CabHustle.xcodeproj` in Xcode 26, choose your team under Signing & Capabilities, and run. It needs iOS 18 or later.

Add `-fixtures` to the scheme's launch arguments to use stand-in fares. This only works in debug builds.

## Put it on TestFlight

This needs a paid Apple Developer account. No Mac is required.

1. In [Identifiers](https://developer.apple.com/account/resources/identifiers/list), register `com.karandeepbhardwaj.cabhustle`.
2. In [App Store Connect](https://appstoreconnect.apple.com/apps), create an app with that bundle ID.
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

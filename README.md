# HANSplanner for iOS

HANSplanner is a native iOS client for planning and managing company work. It is
built with SwiftUI and supports iOS 17 and later.

## Features

- Calendar views and tools for managing bookings, schedules, and events
- Projects, clients, contacts, and relations
- File library with search, previews, sharing, and recently deleted items
- Sign-in with email and password, passkeys, Google, and Microsoft
- Two-factor authentication, optional biometric unlock, and app settings
- English, Dutch, German, French, and Spanish localization

The app connects to the HANSplanner service. Debug builds use
`https://dev.hansplanner.com` by default; release builds use
`https://hansplanner.com`. Pass `--release` to a debug build to use the
production service.

## Requirements

- macOS with Xcode that supports the iOS 17 SDK
- XcodeGen
- An iOS Simulator or iOS device

Install XcodeGen with Homebrew:

```sh
brew install xcodegen
```

## Generate and open the project

The Xcode project is generated from `project.yml` and is not the source of
truth. From the repository root, run:

```sh
xcodegen generate
open HANSplanner.xcodeproj
```

In Xcode, select the `HANSplanner` scheme and an iOS 17 or later simulator.
Select your development team in Signing & Capabilities when building for a
physical device.

## Sign-in configuration

Email/password and passkey sign-in use the configured HANSplanner service.
Google and Microsoft sign-in also require provider configuration:

- Set `GOOGLE_IOS_CLIENT_ID` and `GOOGLE_IOS_REVERSED_CLIENT_ID` in the Xcode
  build settings. Register the Google iOS client ID with the service as
  `GOOGLE_MOBILE_CLIENT_IDS`.
- Register `msauth.com.hansplanner.ios://auth` as the Microsoft iOS redirect
  URI. The Microsoft client ID is supplied by the service.
- The app's associated domains are declared in
  `HANSplanner/HANSplanner.entitlements`.

Do not commit private credentials or tokens to the repository.

## Build and test

Build for an available iOS Simulator:

```sh
xcodebuild build \
  -project HANSplanner.xcodeproj \
  -scheme HANSplanner \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Run the unit and UI test suites:

```sh
xcodebuild test \
  -project HANSplanner.xcodeproj \
  -scheme HANSplanner \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -parallel-testing-enabled NO
```

The UI tests that sign in to a demo account require the
`HANSPLANNER_DEMO_EMAIL` and `HANSPLANNER_DEMO_PASSWORD` environment variables.
If that account uses two-factor authentication, also configure
`HANSPLANNER_DEMO_2FA_SECRET` for the development service or
`HANSPLANNER_RELEASE_DEMO_2FA_SECRET` for production. The TOTP test uses a
fixed RFC 6238 test vector and does not need an account secret.

## GitHub Actions

The **iOS tests** workflow is manually triggered with `workflow_dispatch`.
Configure the demo login and, if needed, two-factor secrets in the repository's
GitHub Actions secrets. The workflow can run against the development service
(default) or production, and can run the test suites or only build the app.

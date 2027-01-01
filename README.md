[![Build Status](https://github.com/pqrs-org/ShowyEdge/workflows/ShowyEdge%20CI/badge.svg)](https://github.com/pqrs-org/ShowyEdge/actions)
[![License](https://img.shields.io/badge/license-Public%20Domain-blue.svg)](https://github.com/pqrs-org/ShowyEdge/blob/main/LICENSE.md)

# ShowyEdge

ShowyEdge displays a color bar at the top edge of the screen depending on the current input source.
You can recognize the current input source very easily even if you are using fullscreen apps.

## Web pages

<https://showyedge.pqrs.org/>

## System requirements

macOS 13 Ventura or later

## How to build

System Requirements:

- macOS 26.6+
- Xcode 27.2+
- Command Line Tools for Xcode

### Get the source code

```shell
git clone --depth 1 https://github.com/pqrs-org/ShowyEdge.git
cd ShowyEdge
git submodule update --init --recursive --depth 1
```

### Prepare a code signing identity

For locally signed builds, you can create an **Apple Development** certificate with a free Apple Account.

1.  Open **Xcode > Settings > Apple Accounts** and add your Apple Account.
2.  Select the account, open **Manage Certificates**, and use the **+** button to create an **Apple Development** certificate.
3.  In Terminal, list the available signing identities:

    ```shell
    security find-identity -p codesigning -v
    ```

4.  Copy the hash next to your **Apple Development** identity and export it in the shell where you will build:

    ```shell
    export PQRS_ORG_CODE_SIGN_IDENTITY=YOUR_IDENTITY_HASH
    ```

For public distribution and notarization, set the same variable to your **Developer ID Application** identity hash. [Apple Developer ID certificates](https://developer.apple.com/help/account/certificates/create-developer-id-certificates)

### Build

Run `make build` to build the app in `src/build/Release`. To create `ShowyEdge-VERSION.dmg` in the repository root, run:

```shell
make all
```

With an Apple Development identity, the app inside the DMG is signed for local testing.

To build and notarize a distribution DMG, run `make notarized-dmg` with a Developer ID Application identity and a `notarytool` keychain profile. Use `NOTARY_PROFILE` to select a different profile from the default, `pqrs.org notarization`.

Run `make test` to run the unit tests.

### Formatting and DMG layout

Run `make format` to format Swift, the Xcode project, and Markdown. It requires [Prettier](https://prettier.io/) on your PATH.

Run `make -C files/dmg` after editing the [DMG layout](files/dmg/layout.json).

If a previous checkout contains an XcodeGen-generated `src/ShowyEdge.xcodeproj/project.pbxproj`, run `make clean` once before building.

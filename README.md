<img src="assets/icon/nas-health.svg" width="96" alt="">

# NAS health

A small app for Android, Linux and Windows that shows the state of my home NAS, wakes it up and
switches it off. It sends no alert and does nothing in the background.

## How it talks to the NAS

Over SSH, with one key per device. The account on the NAS accepts two words and nothing else:

| Word | Reply |
|---|---|
| `status` | one JSON object: problems, storage, disks, last snapshot, updates |
| `poweroff` | `{"ok": true}`, or `{"ok": false, "reason": "…"}` |

These limits are set in the SSH server of the NAS, so a stolen device can do no more. Waking up
uses a magic packet on the home network, without SSH.

The app says "All is well" only when the NAS checked itself recently, since its last start, and
every value is known and fine. When nothing answers, it does not claim that the NAS is off.

## Setup on a device

1. Copy the key shown by the app, and add it on the NAS.
2. Enter the address of the NAS.
3. Compare the fingerprint with the one the NAS gives, and accept it.

The key is made on the device and kept in the secure storage of the system (Android Keystore,
Linux keyring, Windows credential storage). Uninstalling the app on Android deletes it.

## Build

Flutter 3.47.7. On Linux, `libgtk-3-dev` and `libsecret-1-dev` are needed too.

```
flutter build linux --release && scripts/install-linux.sh
flutter build apk --release      # then: adb install -r build/app/outputs/flutter-apk/app-release.apk
```

The APK is signed with the key named in `android/key.properties` (not in the repository), or with
a debug key without it. An update must be signed with the same key as the installed app.

The Windows version is built by the `windows` workflow, started by hand on GitHub. A tag `v*`
builds the signed APK and attaches it to a GitHub release as `nas-health.apk`.

## Widget

On Android, a widget with two buttons opens the app and wakes the NAS up, or asks to confirm
before switching it off. It shows no state.

## Try it without a NAS

`tool/fake-nas` starts a real SSH server on `127.0.0.1:2222` that follows the protocol, with
several scenes (hot disk, failed disk, repair…). Its header explains how to use it.

```
flutter test                                    # logic, and the SSH client against the fake NAS
flutter test tool/screens --update-goldens      # every screen as PNG, in tool/screens/out/
```

## License

MIT. Fonts: Barlow and IBM Plex Mono, SIL Open Font License.

<img src="lib/look/icon.svg" width="96" alt="">

# NAS health

A small app for Android, Linux and Windows that shows the state of my home NAS, wakes it up and
switches it off. It sends no alert and does nothing in the background. It is dark or light, as the system is.

## Install

| System | Download | Then |
|---|---|---|
| Android | [nas-health.apk](https://github.com/corentinravoux-perso/nas-health/releases/latest/download/nas-health.apk) | Open the file on the phone and allow the install. |
| Linux (x64) | [nas-health-linux.tar.gz](https://github.com/corentinravoux-perso/nas-health/releases/latest/download/nas-health-linux.tar.gz) | Extract it and run `nas-health/scripts/install-linux.sh`. |
| Windows (x64) | [nas-health-windows.zip](https://github.com/corentinravoux-perso/nas-health/releases/latest/download/nas-health-windows.zip) | Extract it and open `nas-health.exe`. The app is not signed, so Windows asks for a confirmation. |

To update, install the new file over the old one. The setup is kept.

## How it talks to the NAS

Over SSH, with one key per device. The account on the NAS accepts these orders and nothing else:

| Order | Reply |
|---|---|
| `status` | one JSON object: what the NAS finds wrong, storage, disks, updates, last events |
| `poweroff` | `{"ok": true}`, or `{"ok": false, "reason": "…"}` |
| `fan quiet`, `fan normal`, `fan cool` | the same; only for a NAS that controls its fans |

These limits are set in the SSH server of the NAS, so a stolen device can do no more. Waking up
uses a magic packet on the home network, without SSH.

The NAS judges its own state, and the app shows it: a problem in red, a warning in amber, what is unknown
in grey. A tap on a disk of the drawing opens its page: bad sectors, cable errors, self-tests, age, and
what to do. Other pages show the storage, the copies, the system and a journal. The last reply is kept in
the secure storage of the device, and shown in grey when the NAS is off.

The app says "All is well" only when the NAS checked itself recently, since its last start, and
every value is known and fine. When nothing answers, it does not claim that the NAS is off.

## Setup on a device

1. Copy the key shown by the app, and add it on the NAS.
2. Enter the address of the NAS.
3. Compare the fingerprint with the one the NAS gives, and accept it.

The key is made on the device and kept in the secure storage of the system (Android Keystore,
Linux keyring, Windows credential storage). Uninstalling the app on Android deletes it.

The settings also take a second address, for a private network such as Tailscale: away from home, the app
then shows the state and switches the NAS off, but cannot wake it up.

## Build

Flutter 3.47.7. On Linux, `libgtk-3-dev` and `libsecret-1-dev` are needed too.

```
flutter build linux --release && scripts/install-linux.sh
flutter build apk --release      # then: adb install -r build/app/outputs/flutter-apk/app-release.apk
```

The APK is signed with the key named in `android/key.properties` (not in the repository), or with
a debug key without it. An update must be signed with the same key as the installed app.

A tag `v*` builds the three files above on GitHub and publishes them as a release.

The files in `lib/look` (colours, sizes, controls, fonts, logo) are generated, the same for all my apps:
they are not edited here.

## Widget

On Android, a widget with two buttons wakes the NAS up or switches it off without opening the app.
Switching off takes a second press. The widget tells how the order goes, then shows its buttons
again; it does not show the state of the NAS.

## Try it without a NAS

`tool/fake-nas` starts a real SSH server on `127.0.0.1:2222` that follows the protocol, with
several scenes (hot disk, failed disk, repair…). Its header explains how to use it.

```
flutter test                                    # logic, and the SSH client against the fake NAS
flutter test tool/screens --update-goldens      # every screen as PNG, in tool/screens/out/
```

## License

MIT. Fonts: Barlow and IBM Plex Mono, SIL Open Font License.

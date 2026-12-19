# EasyTier for Android

The two `libeasytier.so` files are unmodified, statically linked PIE executables from [EasyTier v2.6.4](https://github.com/EasyTier/EasyTier/releases/tag/v2.6.4). Source is at [8428a89d](https://github.com/EasyTier/EasyTier/tree/8428a89d2dabc94c97d370ec607c6ca142473626). See [LICENSE](LICENSE).

Extract `easytier-core` from the corresponding release archive and rename it to `libeasytier.so` under the ABI directory. Android extracts native libraries into the app's executable native library directory. Keep legacy JNI packaging enabled.

Some x86_64 emulators select the ARM64 app directory for both Flutter and JNI. Universal APKs include an extra copy of the x86_64 executable there because the emulator's ARM translator cannot launch the standalone executable. The Android host selects it when the emulator advertises x86_64.

| ABI | Release archive | Archive SHA-256 |
| --- | --- | --- |
| arm64-v8a | easytier-linux-aarch64-v2.6.4.zip | f533ec25a7ea714e09f645615012200278058525795cc3bb690ff011aec1a70f |
| x86_64 | easytier-linux-x86_64-v2.6.4.zip | 61b659eaedba658fa66fe47d17e1426cdd77e5d02fa15fed447bb4357c09dfd6 |

The app passes the per-session configuration over stdin. It discards stdout and stderr because the core prints the network secret on startup. The node uses no TUN, binds the forwarded port on loopback and only carries AP traffic over direct peer connections.

To test, install the debug and AndroidTest APKs, start an isolated AzurPilot-Remote registry on localhost port 18882 and run `adb reverse tcp:18882 tcp:18882`. In the desktop repository run `uv run python -m dev_tools.easytier_smoke`. The registry carries signaling only. The test starts a separate AP gateway with temporary credentials and checks three authenticated pings. Remove the mapping with `adb reverse --remove tcp:18882` afterwards.

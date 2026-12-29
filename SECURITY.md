# Security

Please do not open a public issue for a vulnerability. Use **Security → Report a vulnerability** on GitHub, which keeps the report private until a fix is available. Include the version, the steps and what an attacker could do. Leave out window titles and other private data.

Fixes go into the latest release. Older versions are not patched.

## What Rektile can access

- **Window access.** macOS gives Rektile permission to read and control other apps' windows. It uses that to find, move, resize, focus, minimize and close windows. You grant the permission yourself, and Rektile only acts on it after you start tiling. The setting is called Accessibility up to macOS 26, Device Control and Data Access in 27.0 to 27.2 and System & App Protection Override since 27.3, where you can limit it to chosen apps. macOS warns that this access can expose your messages, photos, browsing and typing. Rektile reads none of them.
- **Local commands.** The app listens on a Unix socket in a private directory and accepts commands only from your macOS account. No command received through the socket can run a shell.
- **Saved layout.** To put windows back after a restart, Rektile keeps `session.json` and `recovery.json` in `~/Library/Application Support/Rektile`, readable only by your account. They hold app identifiers, process identities, frames and workspaces, never window titles.
- **Suggested rules.** To notice a correction that you repeat, Rektile keeps `habits.json` in the same folder. It holds app identifiers, whether you float or move their new windows, how many times in a row and which suggestions you declined. Turning off **App rules → Suggest rules** deletes it.
- **Trackpad.** With swipes between workspaces turned on, Rektile listens to trackpad gestures while it tiles. It reads the number, position and state of the fingers, whether a mouse button is down and which display the pointer is on. It cannot change or block a gesture through this, sees no keystrokes, and forgets the positions when the fingers are lifted. The setting is off by default. To show a hint, it also reads two trackpad settings and never changes them.
- **Links.** `rektile://` links are off by default. When enabled, they can place a window or apply a saved layout. They cannot launch, close or minimize an app.
- **Network.** The app makes no network connections. It does not record keystrokes or the screen, and it does not read window titles.

Any way around these limits counts as a vulnerability.

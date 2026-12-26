<p align="center">
  <img src="App/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png" width="128" alt="CleanYourMac icon">
</p>

<h1 align="center">CleanYourMac</h1>

<p align="center"><b>Finds and removes what your Mac keeps for no reason.</b></p>
<p align="center">Clean up junk, uninstall apps completely, tune performance and see what's eating your disk.</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-black">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-orange">
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue">
</p>

---

CleanYourMac is a free and open-source alternative to CleanMyMac. It scans caches, logs, leftovers
of removed apps, old downloads, duplicates and everything AI coding tools leave behind, and shows
you exactly what it found. You review every item, and it removes only what you select. Nothing
comes pre-checked. Available in English and Brazilian Portuguese.

<p align="center">
  <img src="docs/images/cleanup.png" width="49%" alt="Cleanup: a laptop drawn in letters throwing files into a trash can">
  <img src="docs/images/performance.png" width="49%" alt="Performance: a speedometer drawn in letters">
</p>
<p align="center">
  <img src="docs/images/ai-agents.png" width="49%" alt="AI Agents: a list of git worktrees, each with its status and size">
  <img src="docs/images/space-lens.png" width="49%" alt="Space Lens: a magnifying glass over a storage map, drawn in letters">
</p>

## Features

### Cleanup
Scan, then review item by item before anything is deleted.

| Category | What it finds |
|---|---|
| **System junk** | User and system caches, logs, universal binaries (code for a processor your Mac doesn't use), unused language files, broken login items and preferences, old document versions, deleted users, old iPhone/iPad backups, Xcode data |
| **AI clutter** | Caches, logs, temp files and old versions of Claude Code, Claude, Codex, Gemini/Antigravity, Cursor, OpenCode and Chrome DevTools MCP; local Ollama and LM Studio models |
| **Mail attachments** | Local copies of IMAP attachments and Mail downloads (files you edited stay) |
| **Trash bins** | Trash, iCloud and external disk trash, Mail trash |

### Applications
- **Uninstaller:** every app with its last use and total size (app plus files spread across the
  system), with filters by usage, store, vendor and audio plug-ins. **Uninstall** removes the app
  and the checked files; **Reset** removes only the files and keeps the app.
- **Updater:** apps with a new version (App Store, the app's own update feed, Homebrew) and macOS
  updates. It doesn't install anything yet: it opens the App Store, System Settings, the app
  itself, or shows the Homebrew command.
- **Leftovers:** files of apps that are already gone, and forgotten installers (DMG).

Network access happens only during the scan, to check versions. Your app list never leaves the
Mac: the Homebrew catalog is downloaded and compared locally.

### Performance
- **Maintenance Tasks:** only the ones that make sense on your Mac: Speed Up Mail, Flush DNS
  Cache, Free Up Purgeable Space, Reindex Spotlight, Repair Home Permissions and, when they apply,
  Free Up RAM (Intel), Periodic Scripts (older macOS) and Thin Time Machine Snapshots. Each one runs
  a macOS tool, with a timeout and a Stop button.
- **Login Items:** turn off (and back on later) or remove apps that open when you log in.
- **Background Items:** third-party launchd agents and daemons (never Apple's): turn off/on with
  `launchctl`, or remove them. The owning app stays, and you're warned when it may recreate the item.
- **Time Machine Snapshots:** delete local snapshots by date.

### Space Lens
- Maps your whole disk (about 3.6 million items in ~20 s) or a folder you pick.
- A list of the biggest items in each folder, hidden files included, next to a bubble map sized
  by space. Click a folder to dive in; use the path bar, back and forward to move around.
- Check what you don't need, review and move it to the Trash. macOS items and standard folders
  (Library, Downloads…) can't be checked, and iCloud items come with a warning.

### My Clutter
Searches your home folder (or a folder you pick) for:
- **Large & Old** files, from 50 MB up, filtered by kind, size and last opened.
- **Duplicates**, exact copies with a suggested one to keep.
- **Similar Images**, across files and your Photos library, with the best ones starred.
- **Downloads** from Chrome and Safari, by their history.

Checking every copy in a group asks for confirmation. Files go to the Trash, photos to
*Recently Deleted*.

### AI Agents
Gets back the space AI coding agents leave behind:
- **Finished worktrees:** tells you which linked worktrees are done and why: nothing uncommitted, the work already in a main
  branch (squash merges included), unused for 7 days and no terminal, server or agent open in them. After you review them,
  the whole folder can go. Files git ignores, like `.env`, are flagged when they exist only there. It works offline, with
  any remote, as of your last `git fetch`.
- **node_modules and builds:** in linked git worktrees (`git worktree add`), sends only `node_modules` and build
  folders to the Trash. Build folders count only if git ignores them, they hold nothing tracked and
  there's a "producer" next to them (`package.json`, `Cargo.toml`, etc.). Worktrees touched in the
  last 24 hours are left out of the one-click clean.
- **Sessions:** Claude Code, Codex and Gemini conversations older than 7 days, except those of
  agents still running.
- **Two ways to remove:** move to the Trash (always the default) or delete permanently, chosen at the confirmation.

Memory, settings and history are never touched. Branches and commits are never deleted, and a worktree with pending work
never goes whole.

### Look
The whole interface is made of characters: every module has its own animated ASCII scene for start, scan and done, with
pixel titles, monospaced text and `[x]` checkboxes. Animations stop when the window is hidden and respect
**Reduce Motion**.

### And also
- Every cleanup writes a log to `~/Library/Logs/CleanYourMac/`.
- When it changes an app (universal binaries, languages), the code signature is checked before and
  after; if it would break, the app is restored.
- A command-line tool (`cym`) for read-only scans and dry runs.

## Requirements

- macOS 14 Sonoma or later, Apple Silicon or Intel

## Permissions

| Permission | Why | Required |
|---|---|---|
| **Full Disk Access** | Without it, macOS hides data from Mail, Safari and other apps. | Recommended |
| **Helper** | Measures system caches on every scan and cleans system items without asking for your password; uninstalls apps owned by other users and unloads their system services; runs admin maintenance tasks and turns off daemons (admin accounts only). | Optional |
| **Photos** | Finds similar photos in your Photos library (My Clutter). | Optional |
| **App Management** | Removes extra code and languages from other apps; uninstalls apps from `/Applications`. | Optional |

All of them live in **System Settings → Privacy & Security**, except the helper: click **Install
Helper** in the scan results, then allow it in **System Settings → General → Login Items &
Extensions**.

<details>
<summary>About the helper</summary>

The helper is a system service (`SMAppService`) bundled with the app. It only accepts connections
from CleanYourMac signed by the same developer and never runs scripts: it can only delete, empty a
folder, thin a binary, measure, move to the requester's Trash, unload/disable/enable a launchd
service, run one of the maintenance tasks (fixed commands) and forget a package receipt. Every
request is revalidated as root: never vital locations, never through links, never `com.apple.*`
items, always tied to the chosen app. After updating the app, click **Update Helper** if the button
shows up. To remove it, turn it off in Login Items & Extensions.
</details>

> [!WARNING]
> In **Cleanup**, removal is **permanent** (items don't go to the Trash). Everywhere else
> (Applications, Performance, Space Lens, My Clutter, AI Agents), items go to the Trash and photos
> to Recently Deleted. In AI Agents you can also choose **Delete permanently**. Review before you confirm.

## Install

### Download

1. Download `CleanYourMac-<version>.zip` from the [latest release](https://github.com/guigx7/CleanYourMac/releases/latest),
   unzip it and move `CleanYourMac.app` to `/Applications`.
2. Open it. CleanYourMac isn't notarized yet, so macOS blocks the first launch:
   - Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next
     to the CleanYourMac message, then confirm.
   - Or run this once in Terminal:

     ```sh
     xattr -dr com.apple.quarantine /Applications/CleanYourMac.app
     ```
3. Grant the permissions you want (see above).

> [!NOTE]
> Signed and notarized builds are planned. Until then, the helper may be refused on other Macs; in
> that case CleanYourMac asks for your password when it needs it, and everything keeps working.

### Build from source

Requires Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
git clone https://github.com/guigx7/CleanYourMac.git
cd CleanYourMac
xcodegen generate
open CleanYourMac.xcodeproj
```

In Xcode, under **Signing & Capabilities**, switch the team to yours (`project.yml` uses the
maintainer's). **Debug builds simulate cleaning** by default (`CYM_DRY_RUN=0` turns it off); the
**Release build deletes for real**.

## Development

- The Xcode project is generated by [XcodeGen](https://github.com/yonaskolb/XcodeGen) from
  [`project.yml`](project.yml) and is not checked in. Edit `project.yml`, not the `.xcodeproj`.
- Tests: `swift test --no-parallel --package-path Core` (Core; in parallel, the ones that measure time can fail) and `scripts/test-app.sh` (app).
- Diagnostic CLI (read-only / dry run):

  ```sh
  swift run --package-path Core cym scan
  cym clean --dry-run
  cym apps [--json] [--no-network]
  cym performance [--json]
  cym spacelens [folder] [--json]
  cym clutter [folder] [--json]
  cym agents [--json]
  ```

- ASCII scenes: designed in 3D in `scripts/ascii/scenes.html` and recorded to `App/Resources/Ascii/` with
  `scripts/ascii/bake.py <module>`. The app plays the recordings natively, with no external libraries.
- Code layout:

  ```
  Core/      Swift package: scanners, scan and cleanup engines, helper client, cym CLI
  App/       SwiftUI app (Cleanup, Applications, Performance, SpaceLens, Clutter, Agents)
  Helper/    Privileged daemon
  docs/re/   Behavior specs for every group
  scripts/   Test, icon, ASCII scene and string generation scripts
  ```

## Contributing

Bug reports and pull requests are welcome. To add a new cleanup rule, start with a spec in
[`docs/re/specs/`](docs/re/specs/) and tests that run in temporary folders, never on the real
disk. For bugs, please attach the log from `~/Library/Logs/CleanYourMac/` and tell us your macOS
version.

## Roadmap

- [x] **v0.1 Cleanup**
- [x] **v0.2 Applications:** uninstaller, reset, updater (shows and opens), leftovers and installers
- [x] **v0.3 Performance:** maintenance tasks, login and background items, Time Machine snapshots
- [x] **v0.4 Space Lens:** bubble map of the disk or a folder, review and move to the Trash
- [x] **v0.5 My Clutter:** large and old files, duplicates, similar images and downloads
- [x] **v0.6 AI Agents:** `node_modules` and build folders in git worktrees, old agent sessions
- [x] **v0.7 Finished worktrees:** which ones are done and why, whole-folder removal, Trash or permanent
- [x] **ASCII redesign:** new icon, animated scenes, and one visual style across the whole app
- [ ] Updater, step 2: install apps from their own sites and from Homebrew, checking signatures
- [ ] Developer ID signing and notarization

## License

[MIT](LICENSE) © 2026 guigx7

Bundled fonts: [Geist Mono](App/Resources/Fonts/OFL-GeistMono.txt) and [Jersey 15](App/Resources/Fonts/OFL-Jersey15.txt),
under the SIL Open Font License.

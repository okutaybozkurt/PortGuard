# Changelog

🇬🇧 **English** · 🇹🇷 [Türkçe](CHANGELOG.tr.md)

All notable changes to this project will be documented in this file.

## [1.1.0] - 2026-12-22

### Added
- **Project names:** Each process shows the project it runs in, for example `node · my-shop`, or `node · my-shop/web` in a monorepo. You can search by project name. Names come from the working folder path; no project files are read.
- **AI coding sessions:** Claude Code, Codex and Gemini processes that hold a port are shown by default with their project, for example `claude · my-shop`.
- **Force Quit:** If a process ignores the normal stop request, you can force it to quit after a separate confirmation. It is never the default button and automatic rules never use it.
- **Update notice:** If you agree, PortGuard checks GitHub at most once a day and shows a small badge with the release notes when a new version is out.
- **Launch at Login:** Off by default. PortGuard starts in the menu bar without opening a window.

### Changed
- **Cleaner interface:** The menu bar list puts the project name first and keeps each row on one line; CPU and RAM columns line up; stat cards share one height; the stop button turns red only when you point at it.
- A progress indicator shows while a process is stopping.
- Services you cannot stop, such as a system MySQL, are no longer flagged red for running a long time.

### Fixed
- Processes that set their own title, such as `nginx` and `php-fpm`, show a readable name.
- The "Scan Project" button was missing its icon.
- "Stop and Restart" now works in folders with non-ASCII names, such as `dükkan`.
- "Show in Dock" is respected after relaunching the app.
- Settings shows the real build number.

## [1.0.5] - 2026-12-22

### Fixed
- **Busy ports are no longer reported as free.** Port checks now cover system services and other users' processes (for example MySQL on 3306 or AirPlay on 5000), in search, the quick search palette, pinned ports and the project scanner.
- Stopping a process now reports the real outcome: you are told when the signal could not be delivered or the process did not exit.
- Rule notifications and actions fire once per process instead of on every refresh.
- A process listening on several ports is counted once in the RAM and CPU totals.
- The developer filter matches whole words ("Google Chrome" no longer matches `go`) and recognizes `ollama`, `dotnet`, `puma`, `mongod` and others.
- The project scanner combines ports from `package.json`, `.env` files, Docker Compose and other recognized files instead of stopping at `package.json`.
- The first launch follows the macOS language; durations, rules and notifications are now translated.
- The app bundle is sealed with a valid ad-hoc signature.
- Opening Settings no longer contacts GitHub; updates are checked only when you click the button.

### Security
- Process IDs that would target more than one process (0, 1 and negative values) are rejected before `kill` is called.
- Right before stopping, PortGuard re-checks that the PID still belongs to the same process on the same port, so a reused PID is never stopped by mistake.

### Performance
- The list no longer waits several seconds for a bandwidth sample on each refresh, refreshes never overlap, and unresponsive helper commands (such as Docker) time out.

### Changed
- History is kept for 14 days, the longest range the app can show. **Older files in `~/.portguard/history` are deleted on first launch.**

### Removed
- Per-process bandwidth, which always reported zero.

## [1.0.4] - 2026-10-23

### Added
- **Port conflict resolver:** One-click "Stop and Restart" for a busy port. The command and working directory are shown in a confirmation dialog; arguments are launched without being re-interpreted by a shell, and the process is re-verified right before it is stopped (protection against PID reuse).
- **Process details panel:** Working directory, full command line, PID/PPID, and start time, with "Show in Finder" and copy actions.
- **Quick search palette (⌥⌘P):** Search by port or process name, stop with a second confirmation (↩), or restart with ⌘↩. Can be turned off in Settings.

### Changed
- Redesigned popover: Port / RAM / CPU cards and rows with an inline RAM bar.
- The menu bar icon stays the PortGuard shield; a small alert dot appears on its corner when a rule is violated.
- macOS-native touches: ⌘R refresh, ⌘F search, ⌘D dashboard, ⌘, settings; fixed-width digits, system selection color, accessibility labels, and a consistent translucent popover background.

### Fixed
- The kill (✕) button in the dashboard did not show a confirmation dialog because two SwiftUI `.alert` modifiers on the same view conflicted. Confirmation now uses `NSAlert`, and the ✕ in the menu bar popover asks for confirmation too.

### Performance
- While the window and popover are not visible, refreshes drop to once every 20 seconds and the `nettop` / connection scan is skipped. History is written at most once a minute, and timer tolerance lets the system coalesce wake-ups.

### Known limitations
- Restart only works for processes owned by the same user and does not reproduce the original shell environment (for example, a process started with `npm run dev` is restarted as `node ...`).

## [1.0.3] - 2026-09-15

### Added
- **Network Activity:** Live list of ESTABLISHED and other TCP connections per process (PID, local port, remote address/port, state), with explanations of TCP states and real per-process inbound/outbound bandwidth computed from `nettop` sample deltas.
- **History & trends:** Daily archive of system snapshots (`~/.portguard/history/YYYY-MM-DD.json`) with average/peak RAM, average CPU, and active port count.
- **Rule engine:** Threshold-based rules (RAM, CPU, uptime) with automatic notification or kill actions, full create/edit/enable/delete UI, and live violation tracking.
- **Project scanner:** Scans `package.json`, `.env`, `docker-compose.yml`, `Makefile`, `Dockerfile` and similar files for ports and warns about conflicts with running processes.

### Changed
- Bandwidth is now measured as the delta between two `nettop` samples (`nettop -l 2`) for accurate bytes per second.
- The "Check for Updates" button is bound to reactive state and links directly to the latest release.
- All new screens and messages are fully localized in Turkish and English.
- Docker: LISTEN ports and container names are matched correctly, and `ps` / `lsof` output filtering is more robust.

## [1.0.2] - 2026-08-04

### Added
- **Multi-select and batch kill:** Tick several processes in the dashboard and stop them at once with "Stop Selected".
- **Process info popover:** An (i) icon next to well-known services (node, electron, python, docker, dart, …) explains what they do.
- **Live language switching (Turkish/English):** A language picker in Settings that applies instantly, without restarting the app.
- **Update checker:** A new `UpdateManager` checks the GitHub API for the latest release and links to the installer.
- **Developer link:** The developer name in Settings now opens the personal website (orhankutaybozkurt.com).
- **Release automation:** A `bump_version.sh` script updates version and build numbers.

### Changed
- The version number is read dynamically from `Info.plist` instead of being hard-coded.
- README updated with the new features and security policy.
- Process termination now uses `kill -15` (SIGTERM) instead of `kill -9` (SIGKILL), which is safer and more stable.

## [1.0.1]

### Fixed
- Docker Desktop's shared system processes (`com.docker.backend`, `com.docker.vmnetd`, `com.docker.supervisor`) could be killed from the dashboard, taking down networking for every container. They are now on a protected list: still visible, but the kill button becomes a lock icon, with a second independent guard inside `PortMonitorEngine.killProcess()`.
- Correct detection of Docker-published ports (full, untruncated process names).
- Switched from `kill -9` to `kill -15` so processes can shut down gracefully.

## [1.0.0]

- Initial release: live port, PID, RAM and CPU tracking, one-click process kill, high-memory notifications, a developer-services filter with a custom whitelist, and 100% local operation with zero telemetry.

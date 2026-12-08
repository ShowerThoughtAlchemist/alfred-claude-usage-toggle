# Claude Usage Toggle for Alfred

An [Alfred](https://www.alfredapp.com) workflow that shows or hides the panel of [Usage Monitor for Claude AI](https://github.com/gaborvidovics76/ClaudeUsageMonitor) with one keyword. Type `cu` and press Return: the panel appears. Do it again: it's gone.

> **This workflow needs Usage Monitor for Claude AI.** It's a free, open-source Mac app by Gábor Vidovics that shows your Claude usage limits in a small always-on-top panel. Get it from the [Mac App Store](https://apps.apple.com/app/id6820559262), or see its [GitHub repo](https://github.com/gaborvidovics76/ClaudeUsageMonitor). This workflow is an independent add-on: it isn't made by that app's developer, and neither project is affiliated with Anthropic.

## What it does

- **`cu`:** shows the panel if it's hidden, hides it if it's showing.
- **Follows you:** with two or more displays, the panel opens on the display you're working on, in the same corner.
- **`cu refresh`:** finds the app's menu bar icon again, saves its position, then shows or hides the panel.
- **App not running:** `cu` opens it.
- **App not installed:** `cu` opens its App Store page.
- **Alfred Remote or a hotkey:** use the external trigger `toggle`.

## Requirements

- macOS 13 Ventura or later
- [Usage Monitor for Claude AI](https://apps.apple.com/app/id6820559262), with its menu bar icon showing
- [Alfred](https://www.alfredapp.com) 5 or later with the Powerpack
- Accessibility access for Alfred, unless your copy of the app has the URL scheme: System Settings › Privacy & Security › Accessibility › turn on Alfred
- With more than one display: **Displays have separate Spaces** turned on in System Settings › Desktop & Dock (the macOS default), so every display has its own menu bar
- Apple's Command Line Tools, to compile the tool on first run. If they're missing, the workflow tells you. To install them:

  ```
  xcode-select --install
  ```

## Install

1. Download `Claude-Usage-Toggle.alfredworkflow` from the [latest release](https://github.com/ShowerThoughtAlchemist/alfred-claude-usage-toggle/releases/latest).
2. Double-click it and click **Import** in Alfred.
3. Type `cu` and press Return. The first time takes a few seconds while the tool compiles. After that it's instant.

The workflow ships as Swift source, not a prebuilt program, so there's nothing unsigned to trust and you can read every line. Nothing is downloaded at run time. The compiled tool lives in Alfred's workflow data folder and is rebuilt only when the workflow is updated.

## Setting: Follow the display you're using

On by default. When `cu` shows the panel on a different display from the one you're working on (the display with your front window), the workflow moves it there and keeps it in the same corner. You may see it appear on the other display for a split second first.

This only works through `cu`. Clicking the app's menu bar icon yourself opens the panel wherever it was last, because the app itself doesn't follow displays yet.

Following costs about 20 ms per toggle, because the workflow has to check where your windows are first. If you only use one display, or don't want it, turn it off.

## Setting: Remember icon position

In Alfred Preferences › Workflows › Claude Usage Toggle › **Configure Workflow**.

- **On (the default):** the workflow saves where the app's menu bar icon is and clicks there straight away. Straight after the click, it checks where the icon really is. If the icon has moved, it closes anything the stray click opened, clicks the right spot and saves the new position.
- **Off:** it looks the position up every time. That's a little slower but never clicks the wrong spot.

**If your menu bar icons change order a lot, turn this off.** Icons shift when apps start or quit, when you change displays, or when a menu bar manager like Bartender or Ice rearranges them. The workflow corrects itself when that happens, but a stray click on another icon can briefly open that icon's menu first.

`cu refresh` forces a new check whichever way the setting is.

## How it works

The workflow checks the running copy of the app and picks the best of two ways.

**URL scheme (when the app supports it).** If the app registers `claudeusagemonitor://`, the workflow opens `claudeusagemonitor://toggle` in the background. Nothing moves, the app you're in stays in front, and Alfred doesn't need Accessibility access. The panel toggles about 18 ms after you press Return. To have the panel follow you between displays, turn on **Open on the display you're using** in the app's Settings; that also works when you click the menu bar icon yourself. The workflow's two settings don't apply to this way.

**Click (the current Mac App Store version, 2.9.x).** The app has no keyboard shortcut or URL scheme yet, and its menu bar icon ignores the Accessibility "press" that Alfred workflows usually use. So the workflow:

1. works out which display you're using (the one with your front window),
2. finds the app's icon in that display's menu bar (or uses the saved position),
3. sends a real mouse click to it and puts the pointer back where it was,
4. if the panel opened on a different display, moves it to yours.

The click lands about 70 ms after you press Return with the default settings, or about 50 ms with **Follow the display you're using** off. Most of that is macOS start-up work that happens either way.

## Fixes waiting on the app

The workflow works around two gaps in the app. I've sent a fix for each to Gábor's repo, and both are waiting for him to review and merge:

- **No way to toggle the panel without a click.** [PR #27](https://github.com/gaborvidovics76/ClaudeUsageMonitor/pull/27) adds a `claudeusagemonitor://` URL scheme (`toggle`, `show`, `hide`). Once it's in a Mac App Store release, this workflow will use it: no mouse click, and Alfred won't need Accessibility access. That version is ready on the [`url-scheme` branch](https://github.com/ShowerThoughtAlchemist/alfred-claude-usage-toggle/tree/url-scheme).
- **The panel doesn't follow you when you click the menu bar icon yourself.** [PR #28](https://github.com/gaborvidovics76/ClaudeUsageMonitor/pull/28) adds an "Open on the display you're using" setting to the app. Until then, following only works through `cu`.

Neither is in the App Store app yet. The workflow does both jobs itself in the meantime, so you don't need to wait.

## Troubleshooting

- **"Can't find the Usage Monitor icon in the menu bar":** the app's menu bar icon is hidden, often by Bartender or Ice. Let it show, then try again.
- **"Alfred needs Accessibility access":** turn on Alfred in System Settings › Privacy & Security › Accessibility.
- **The wrong thing opened:** a menu bar icon moved. The workflow fixes itself on the same run. If it keeps happening, turn off **Remember icon position**.
- **Compile failed:** see `compile.log` in `~/Library/Application Support/Alfred/Workflow Data/com.showerthoughtalchemist.claude-usage-toggle/`.

## Building from source

```
./build.sh          # builds dist/Claude-Usage-Toggle.alfredworkflow
./build.sh check    # compiles the Swift source (warnings fail it) and lints the plist
./build.sh clean    # removes dist/ and build/
```

## Support

Claude Usage Toggle is free. If it saves you time, you can [buy me a coffee on Ko-fi](https://ko-fi.com/showerthoughtalchemist). The panel itself is all Gábor's work, so if you like the app, star [his repo](https://github.com/gaborvidovics76/ClaudeUsageMonitor) too.

## Credits

- [Usage Monitor for Claude AI](https://github.com/gaborvidovics76/ClaudeUsageMonitor) by Gábor Vidovics (MIT licence)
- [Alfred](https://www.alfredapp.com) by Running with Crayons

"Claude" is a trademark of Anthropic PBC. This workflow isn't affiliated with or endorsed by Anthropic.

## Licence

MIT © ShowerThoughtAlchemist. See [LICENSE](LICENSE).

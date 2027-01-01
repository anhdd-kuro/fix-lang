# FixLang

FixLang is a native macOS menu-bar app for rewriting selected text. It uses Blood and AppKit. Connect OpenAI, OpenRouter, Anthropic, AWS Bedrock, Ollama or LM Studio in **Settings → General**.

## Install or upgrade

**Apple Silicon and macOS 15 or later are required for 0.40.1.** On older macOS versions, stay on [0.38.0](https://github.com/anhdd-kuro/fix-lang/releases/tag/v0.38.0).

For a new installation run `brew install --cask anhdd-kuro/tap/fixlang` or download the [latest DMG](https://github.com/anhdd-kuro/fix-lang/releases/latest). Releases are ad-hoc signed. macOS may ask you to approve the app.

If you already use the stable Homebrew cask, choose **About → Check for updates** or run the following commands after quitting FixLang.

```sh
brew update
brew upgrade --cask fixlang
open /Applications/FixLang.app
```

The first native launch copies your profiles, provider settings, presets, combos, shortcuts, history, daily logs, language, appearance and security preferences. Allow FixLang to access its Keychain items to transfer provider keys. **Reconnect later** skips only the keys that couldn't be transferred. Re-enter those keys in **Settings → General**. Check **System Settings → Privacy & Security → Accessibility** if shortcuts cannot read or paste text.

FixLang keeps the previous data under `~/Library/Application Support/fix-lang/` and uses its `native-v1/` subdirectory going forward. The separate `fixlang-blood` preview keeps its own data. Quit it to avoid shortcut conflicts. See [migration details and limitations](native/README.md#data-and-compatibility).

## Writing tools

Select text in another app and press a shortcut. Choose **Direct paste** to replace your selection or **Show popup** to review the result. You can override the model, prompt, shortcut and output for individual presets. Combos run two to five presets in order.

| Action              | Default shortcut |
| ------------------- | ---------------- |
| Correction          | Control+Shift+F  |
| Summarize           | Control+Shift+S  |
| Prompt optimization | Control+Shift+D  |
| Translate           | Control+Shift+T  |
| Business writing    | Control+Shift+B  |
| Structured text     | Control+Shift+R  |
| Ask AI              | Control+Shift+A  |
| Caveman             | Control+Shift+C  |
| Switch profile      | Control+Shift+P  |
| Cancel a combo      | Control+Esc      |

Ask AI accepts a question with optional selection or clipboard context. With autocomplete enabled, press Tab to accept a suggestion and Escape to dismiss it.

## Dashboard and privacy

The sidebar opens Overview, History, Models, Usage, Logs, Security, About and Settings. History and logs are shared across profiles. Settings opens in the main window. Choose English or Japanese and switch between the default wine-red Blood palette and 92 other themes.

Each connected provider receives the text you submit and its own credentials. Configure blocked apps, large-selection confirmation and secret detection in **Settings → Security**. Detection can miss secrets. History is stored locally in SQLite without encryption. Deleting a native entry leaves the pre-upgrade copy intact. See the [security policy](SECURITY.md).

## Development

See [native build, verification and packaging](native/README.md). The Electron source remains in this repository for migration tests and comparison with the [0.38.0 documentation](https://github.com/anhdd-kuro/fix-lang/blob/v0.38.0/README.md).

## License

MIT

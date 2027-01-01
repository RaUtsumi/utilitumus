# Assistant

Assistant is an optional command panel in the Utilitumus Center. This source build uses a local [Codex CLI](https://developers.openai.com/codex/cli/) signed in with ChatGPT. It requires an account with Codex access. Requests use that account’s Codex allowance.

## Open Assistant

- In the Center, press **⌘K** or click **Assistant** above **Store**.
- With the Center running, choose **Assistant…** from the Utilitumus menu bar icon, even after closing its window.
- To use **⌃⇧K** from other apps, enable **From any app** in Assistant. The shortcut is off by default. If registration fails, use the menu bar or ⌘K.

## First command

1. Install the current Codex CLI and run `codex login` in Terminal. Choose ChatGPT. Run `codex login status` to verify the sign-in. The Center checks the default CLI locations in ~/.local/bin, Homebrew, /usr/local/bin and Codex.app.
2. In **All commands**, choose an installed utility and select an action. You can also choose a theme or brightness level before selecting its action. **Open link** inserts an example HTTPS address. Replace it with yours. Switch to **Try a command** for examples or type your own request. Selecting an action only fills in the field.
3. Press **Return** to send the command to Codex. Review the proposed action and target. Edit the text to discard the proposal, press **Esc** to close the panel, or press **⌘Return** to confirm. Sending a command and applying it are separate steps.

## Commands

| Example | Effect after confirmation |
| --- | --- |
| Open Mixer | Show the installed utility in the Center. |
| Enable Windows | Use the same enabled setting as the utility’s switch. Check the returned state. |
| Disable Read Aloud | Disable the utility while keeping it installed. |
| Pin Fans to the menu bar | Save the icon preference. The menu bar limit still applies. |
| Remove the Fans icon from the menu bar | Clear the icon preference. |
| Open Settings / Open Store | Navigate to a Center page. |
| Use Graphite theme | Pick Graphite, Dusk, Calm, Vivid or Midnight. |
| Set all displays to 60% brightness | Request 10–100% on all displays, clear individual offsets and resume dimming. Review the levels reported by Brightness. |
| Open https://example.org/ | Hand the exact HTTPS link to the default macOS handler. |

The first five actions support all 14 utilities. Installed versions, availability, permissions and setup still matter. Assistant handles one action per request. Per-app audio, arbitrary utility settings, timers, browser choice and multi-step routines are outside this version.

## Data and control

The Center sends your typed command and supported command vocabulary to Codex. Avoid secrets and private URLs. It does not add clipboard history, screen captures, user files or device readings to the prompt. The CLI handles authentication. The Center does not read the ChatGPT token or ask for an API key.

The CLI runs in a temporary directory with ephemeral sessions, a read-only sandbox, shell and web search disabled, and a structured response schema. The Center validates the response locally and constructs the preview. It never runs a returned command line. A model can misunderstand your intent. Check the proposal every time. A lost connection after confirmation can leave a change unverified. Check the utility before repeating it.

## Checks

Run `Tests/run-assistant-check.sh` offline. Add `--live` to send three fixed test prompts through your ChatGPT sign-in. Neither mode applies actions. For a manual check, cancel a proposal, verify nothing changed, then confirm **Open Mixer**. Test a reversible icon change and restore it. Verify that a missing utility stays uninstalled.

## Direction · Set up a Mac for a task

A future version could start with a request such as “I use Bluetooth headphones for calls. Keep the MacBook microphone active and turn down my music when I join.” Assistant would suggest Sound and Mixer, identify missing utilities and permissions, and preview each proposed change. The user could skip individual steps and approve the rest. The Center would then verify the resulting settings and offer a way back to the previous configuration. This is a design goal. The current preview handles one action at a time.

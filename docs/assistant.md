# Assistant

Deferred until after the product video and the Codex for Open Source application. This is a proposal. No Assistant feature is available yet.

## First version

Open a compact command bar with a configurable shortcut. Type a request in English or Russian. Assistant shows the intended action and the utility that will perform it.

- “Enable Stay Awake for two hours.” Show the actual timer after the utility confirms the change.
- “Show Fans in the menu bar.” Pin the icon without changing fan speed.
- “Open this link in Chrome.” Preview the destination and use Browser for a one-time action. Leave routing rules unchanged.
- “Set both displays to 60% brightness.” Identify the displays and report any that could not be adjusted.

## Implementation notes

Start with the Center’s existing XPC clients. Inventory supported commands and settings before adding new ones. Keep older utility versions compatible. Offer only actions supported by the installed version. Show missing permissions or unavailable utilities without silently installing or granting access.

Map requests to a typed list of allowed actions. Validate arguments locally. Ask for clarification when the target is ambiguous and require confirmation for sensitive or persistent changes. Never execute model-generated shell commands. Read back the result and report partial failures. Test with isolated utilities before using real settings.

## Later options

Consider Voice input, multi-step routines, a local model and an opt-in MCP bridge for clients such as Codex. Choose a provider after verifying access, cost and privacy. Keep clipboard contents, browsing history and other private data out of model requests by default.

# Settings → Agent (claude-ds)

## What it is

The page that writes `~/.config/ummitos/claude-ds.conf`, which `script/misc/claude-ds.sh` runs Claude Code from. Code: `configs/quickshell/settings/AgentPage.qml`, `services/ClaudeProfile.qml`, `Select.qml`.

## Sub-features

- `agent-key`: a key saved with Enter; the field empties and "Remove the key" appears.
- `agent-model`: two dropdowns; a pick writes every model name it covers.
- `agent-provider`: a DeepSeek | GLM switch; each has its own file (`claude-ds.conf`, `claude-glm.conf`) and the rows below Provider sit one row lower than the positions below.

## How to get to it (user POV)

- Settings, Agent. `ipc.sh settings page 12`.

## Driving it with verify-ummitos

Steps (re-measured 2026-12-10, at 1920×1080, with no key saved):

- **Dropdown.** Click Model at (754, 380): the list opens with four items at y 422, 456, 490 and 524 (`deepseek-flash[1m]`, `deepseek-flash`, `deepseek-v4-pro[1m]`, `deepseek-v4-pro`). Click (754, 524) for `deepseek-v4-pro`; the three `*_MODEL` lines in the fake HOME's `claude-ds.conf` change.
- **Key.** Click (754, 267), `run.sh wtype fake-test-key-1234`, `run.sh wtype -k Return`. The file is mode 600.

## Gotchas

- Check that the list is open before testing a close: a second click on the field also closes it, which reads as a pass.
- Items are not reached by a press below their parent's height, so the page fills the settings area.

- The key row grows a "Remove the key" button below once saved, so the rows under it move down.
- Never type a real key in the stack.

# rangerz/dotfiles

[English](README.md) | **繁體中文**

我的個人 dotfiles，包含 shell、git、vim 與 ssh 設定。  
這些腳本可以在 macOS、Linux 與 Windows 上快速建立開發環境。

<p align="left">
  <img src="https://img.shields.io/badge/Config-Automation-green" />
  <img src="https://img.shields.io/badge/Shell-zsh%20%7C%20bash-blue" />
  <img src="https://img.shields.io/badge/OS-macOS%20%7C%20Linux%20%7C%20Windows-lightgrey" />
</p>

---

## 安裝設定

```bash
# 安裝
sh -c "$(curl -fsSL https://raw.githubusercontent.com/rangerz/dotfiles/main/install.sh)"

# 只安裝部分模組（依安裝順序執行；最後不會切換到 zsh）
sh -c "$(curl -fsSL https://raw.githubusercontent.com/rangerz/dotfiles/main/install.sh)" -- --only git,claude,codex

# 解除安裝
sh -c "$(curl -fsSL https://raw.githubusercontent.com/rangerz/dotfiles/main/uninstall.sh)"
```

repo 固定放在 `~/.dotfiles`；部分腳本與 `git/gitconfig` 會直接使用這個路徑。
Linux 支援 WSL 與其他發行版（Homebrew 的前置套件可透過 apt、dnf、yum、pacman、apk 安裝）。

## 目錄結構

```text
dotfiles/
├── brew/         # Homebrew 套件與腳本
├── agents/       # AI coding agent 設定
│   ├── claude/   # Claude Code 設定、ccstatusline、通知 hook、plugins
│   ├── agy/      # Antigravity CLI (agy)：設定、status line、全域指令、next steps hook、從 Claude 匯入的 plugins、MCPs
│   ├── codex/    # Codex：status line、feature flags、全域指令、next steps hook、plugins、MCPs
│   ├── global.md # Claude Code、Codex 與 agy 共用的全域指令
│   └── mcps.txt  # Claude Code、Codex 與 agy 共用的 MCP servers
├── docs/         # 筆記：macOS、WSL、winget、vscode 等
├── git/          # Git 設定、alias、workflow、commit 範本
├── macos/        # macOS 輔助腳本（例如修正 hostname）
├── mise/         # 語言 / runtime 管理工具設定
├── oh-my-zsh/    # Oh My Zsh plugins 與設定
├── scripts/      # repo 檢查（check.sh，CI 也會執行）
├── shell/        # 通用 shell 設定
├── ssh/          # SSH 設定與金鑰管理
├── topgrade/     # topgrade 設定（全系統更新）
├── vim/          # Vim 設定
├── windows/      # Windows 安裝腳本（winget、WSL）
├── wsl/          # WSL 專用套件與 Chrome 安裝
├── zsh/          # Zsh 安裝程式
├── install.sh    # 安裝入口
└── uninstall.sh  # 解除安裝入口
```

## 安裝後設定

安裝完成後，需要做一些個人設定：

- 編輯 `git/configs/personal.ini` 與 `git/configs/work.ini`，填入個人的 git 設定。

- 用不到的設定檔可以略過：

```bash
git skip git/configs/personal.ini

# 只用於 ~/Workspaces/
git skip git/configs/work.ini
```

## 全域 Agent 指令

`agents/global.md` 是 Claude Code、Codex 與 agy 共用的全域指令。安裝程式會把它連結到：

- `~/.claude/CLAUDE.md`（`agents/claude/install.sh`）
- `~/.codex/AGENTS.md`（`agents/codex/install.sh`）
- `~/.gemini/GEMINI.md`（`agents/agy/install.sh`）

要同時修改全部，編輯 `agents/global.md` 即可。如果這些路徑已經有一般檔案，或是指向其他位置的連結，安裝程式會先把它改名成 `.bak`。原本已經存在的 `.bak` 會改名成 `.bak.<時間戳記>` 保留下來，所以 `.bak` 永遠是最後一次被移開的檔案。解除安裝時會移除連結，並把 `.bak` 搬回原位。

有設定 `$CLAUDE_CONFIG_DIR` 和 `$CODEX_HOME` 時，Claude 和 Codex 的安裝程式會用它們取代 `~/.claude` 和 `~/.codex`，所以可以把同一份設定裝到第二個帳號：`CLAUDE_CONFIG_DIR=~/.claude-work agents/claude/install.sh`。解除安裝時也要帶同一個變數。[clausona](https://github.com/larcane97/clausona) 的 profile 已經和 `~/.claude`、`~/.codex` 共用這些檔案，不需要對它跑安裝程式。如果還是跑了，`settings.json`、`config.toml` 和 `hooks.json` 是 symlink 時會被跳過。

## Claude Code 設定

`agents/claude/install.sh` 不會用 symlink 連結 `agents/claude/settings.json`，因為 Claude Code 會自己改寫 `~/.claude/settings.json`。安裝時改用 `jq` 把 repo 裡的檔案合併進去：

- repo 檔案中的 key 會覆蓋 `~/.claude/settings.json` 中相同的 key。
- 只存在本機的 key（例如 `permissions.allow`）會保留。
- `permissions.deny` 會合併而不是取代：你在本機加的禁止規則會保留，再補上 repo 裡的規則。
- `hooks` 的每個 event（例如 `Stop`）也用同樣方式合併：本機的 hook 會保留，再補上 repo 裡的 hook。執行 `agents/claude/hooks/` 裡腳本的指令屬於 repo：安裝時會先從 `~/.claude/settings.json` 移除，再補上 repo 的版本，所以 repo hook 改了或改名後不會跑兩次。其他本機 hook 會保留。
- 從 repo 檔案刪除某個 key，不會連帶刪除本機的設定。

如果用 `/model` 或 `/config` 改了 repo 有追蹤的設定，下次安裝時會被改回來。請改為編輯 `agents/claude/settings.json`。

桌面通知（`agents/claude/hooks/notify.sh`）會在 Claude 完成或要求權限時跳出，預設開啟、沒有聲音。只在處理 background task 完成（`<task-notification>`）的那一輪不會通知，包括最後收尾的那一輪。要在某台機器上調整，在 `~/.claude/settings.json`（不是 repo 裡的檔案）的 `env` 加上下列設定，再開新的 session：

- `"CLAUDE_NOTIFY": "0"` 關閉通知。
- `"CLAUDE_NOTIFY_SOUND": "1"` 開啟聲音（macOS 和 WSL）。

## Antigravity CLI（agy）設定

`agents/agy/install.sh` 不會用 symlink 連結 `agents/agy/settings.json`，因為 agy 會自己改寫 `~/.gemini/antigravity-cli/settings.json`。安裝時改用 `jq` 把 repo 裡的檔案合併進去：

- repo 檔案中的 key 會覆蓋 `~/.gemini/antigravity-cli/settings.json` 中相同的 key。
- 只存在本機的 key（例如 `model` 或 `trustedWorkspaces`）會保留。
- `permissions.allow` 會被 repo 的清單取代，本機的允許規則不會保留。
- `permissions.deny` 會合併而不是取代：你在本機加的禁止規則會保留，再補上 repo 裡的規則。
- 從 repo 檔案刪除某個 key，不會連帶刪除本機的設定。

如果用 `/config` 或 `/settings` 改了 repo 有追蹤的設定，下次安裝時會被改回來。請改為編輯 `agents/agy/settings.json`。

## Antigravity CLI（agy）Plugins

agy 無法從 GitHub 加入 marketplace，所以沒有自己的 plugin 清單。`agents/agy/install.sh` 會執行 `agy plugin import claude`，把 Claude Code 依 `agents/claude/plugins.txt` 安裝的 plugins 複製過去。要幫 agy 加 plugin，就加到 `agents/claude/plugins.txt`。

- topgrade 負責同步：它更新完 Claude Code 的 plugins 後，會執行 `agy plugin import claude --force`（見 `topgrade/topgrade.toml`）。在 agy 裡停用的 plugin 會維持停用。
- 從 Claude Code 移除的 plugin，不會從 agy 移除。
- 只為 Claude Code 寫的 plugin 在 agy 裡沒有作用。例如 `next-steps` 只有一個 Claude Code hook（`hooks/register.tsx`），agy 匯入後不會有任何元件。`agents/agy/install.sh` 改在 `~/.gemini/config/hooks.json` 加一個 Stop hook 提供同樣的功能，重用 Codex 的 hook（`agents/codex/hooks/next_steps.sh`）。Codex 和 agy 的 next steps hook 遇到少於 200 字的回答不會觸發；Claude Code 的 plugin 沒有這個限制。

## 授權

[MIT](https://opensource.org/licenses/MIT)

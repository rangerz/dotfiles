# iTerm 2

## iTerm 2 Settings

- iTerm2
  - Make iTerm2 Default Term
  - Install Shell Integration
    - `curl -L https://iterm2.com/shell_integration/install_shell_integration_and_utilities.sh | bash`
- iTerm2 -> Settings
  - General
    - Closing
      - Select "Quit when all windows are closed"
    - Window
      - Unselect "Native full screen windows"
    - tmux (for `t`, see [remote-access.md](remote-access.md))
      - When attaching, restore windows as: "Tabs in the attaching window"
      - Select "Automatically bury the tmux client session after connecting"
  - Appearance
    - Dimming
      - Unselect all dimming
  - Profiles
    - General
      - Working Directory
        - Advanced Configuration
          - New Split Panes: Reuse previous session's directory
    - Color
      - Unselect "Use different colors for light mode and dark mode"
      - Theme: Dark Background
    - Text
      - Font
        - "JetBrainsMono Nerd Font Mono"
        - Size: 14 (px)
        - Use ligatures -> On
    - Window
      - Transparency: 30
    - Terminal
      - Scrollbar Buffer
        - Select "Unlimited scrollbar"
      - Terminal Emulation
        - Character encoding: Unicode (UTF-8)
        - Report terminal type: xterm-256color
      - Notifications
        - Select "Silence bell"

## iTerm2 CheatSheet and Tips

- <https://gist.github.com/squarism/ae3613daf5c01a98ba3a>
- <https://www.onejar99.com/iterm2-mac-terminal-usage/>
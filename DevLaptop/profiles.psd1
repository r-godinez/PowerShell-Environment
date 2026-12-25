# Settings that travel in the private bundle, never in git.
# Both scripts read this list, so add a line here to carry another file or folder.
@{
    Items = @(
        @{ Name = 'MobaXterm sessions and settings'; Bundle = 'MobaXterm\MobaXterm.ini'; Path = '%APPDATA%\MobaXterm\MobaXterm.ini'; CloseFirst = 'MobaXterm*' }
        @{ Name = 'VS Code settings'; Bundle = 'VSCode\settings.json'; Path = '%APPDATA%\Code\User\settings.json' }
        @{ Name = 'VS Code keybindings'; Bundle = 'VSCode\keybindings.json'; Path = '%APPDATA%\Code\User\keybindings.json' }
        @{ Name = 'Cursor settings'; Bundle = 'Cursor\settings.json'; Path = '%APPDATA%\Cursor\User\settings.json' }
        @{ Name = 'Windows Terminal settings'; Bundle = 'WindowsTerminal\settings.json'; Path = '%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json' }
        @{ Name = 'WezTerm config'; Bundle = 'WezTerm\.wezterm.lua'; Path = '%USERPROFILE%\.wezterm.lua' }
        @{ Name = 'Git config'; Bundle = 'Git\.gitconfig'; Path = '%USERPROFILE%\.gitconfig' }
        @{ Name = 'WSL limits'; Bundle = 'WSL\.wslconfig'; Path = '%USERPROFILE%\.wslconfig' }
        @{ Name = 'OpenVPN profiles'; Bundle = 'OpenVPN\config'; Path = '%USERPROFILE%\OpenVPN\config' }
    )
}

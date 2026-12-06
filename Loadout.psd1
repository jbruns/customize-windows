# The Loadout: the software a machine should have, installed by Install-Loadout.ps1 in this order.
#
#   Id            winget package identifier, exact casing.
#   Group         what it is for. machine.psd1 can limit a machine to some groups (LoadoutGroups).
#   Scope         Machine or User. Machine wherever the package offers it; User where that is the only option.
#   SelfUpdating  optional. The package updates itself, so -Upgrade leaves it alone.
#   ShellPatcher  optional. The package is a Shell patcher (see GLOSSARY.md); -SkipShellPatchers leaves it out.
#   Note          optional. A step left to the owner, printed after a new install. Licence keys are never stored here.
@{
    Packages = @(
        # Productivity
        @{ Id = 'Mozilla.Firefox'; Group = 'Productivity'; Scope = 'Machine'; SelfUpdating = $true }
        @{ Id = 'voidtools.Everything'; Group = 'Productivity'; Scope = 'Machine' }
        @{ Id = '7zip.7zip'; Group = 'Productivity'; Scope = 'Machine' }
        @{ Id = 'Notepad++.Notepad++'; Group = 'Productivity'; Scope = 'Machine' }
        @{ Id = 'Microsoft.PowerToys'; Group = 'Productivity'; Scope = 'Machine' }
        @{ Id = 'Bitwarden.Bitwarden'; Group = 'Productivity'; Scope = 'Machine' }
        @{ Id = 'SumatraPDF.SumatraPDF'; Group = 'Productivity'; Scope = 'Machine' }
        @{ Id = 'ShareX.ShareX'; Group = 'Productivity'; Scope = 'Machine' }
        @{ Id = 'GPSoftware.DirectoryOpus'; Group = 'Productivity'; Scope = 'Machine'; Note = 'Enter licence key.' }
        @{ Id = 'WinSCP.WinSCP'; Group = 'Productivity'; Scope = 'Machine' }
        @{ Id = 'Nextcloud.NextcloudDesktop'; Group = 'Productivity'; Scope = 'Machine' }

        # Development
        @{ Id = 'Microsoft.VisualStudioCode'; Group = 'Development'; Scope = 'Machine' }
        @{ Id = 'Git.Git'; Group = 'Development'; Scope = 'Machine' }
        # Packaged apps: winget installs these for the signed-in user.
        @{ Id = 'Microsoft.PowerShell'; Group = 'Development'; Scope = 'User' }
        @{ Id = 'Microsoft.WindowsTerminal'; Group = 'Development'; Scope = 'User' }

        # Communication
        @{ Id = 'Discord.Discord'; Group = 'Communication'; Scope = 'User'; SelfUpdating = $true }
        @{ Id = 'OpenWhisperSystems.Signal'; Group = 'Communication'; Scope = 'User'; SelfUpdating = $true }
        # If mIRC goes, squidowl.halloy is the replacement.
        @{ Id = 'mIRC.mIRC'; Group = 'Communication'; Scope = 'Machine'; Note = 'Enter licence key.' }

        # Media
        @{ Id = 'VideoLAN.VLC'; Group = 'Media'; Scope = 'Machine' }
        @{ Id = 'PeterPawlowski.foobar2000'; Group = 'Media'; Scope = 'Machine' }
        # Spotify's installer refuses to run elevated.
        @{ Id = 'Spotify.Spotify'; Group = 'Media'; Scope = 'User'; SelfUpdating = $true }
        @{ Id = 'IrfanSkiljan.IrfanView'; Group = 'Media'; Scope = 'Machine' }
        @{ Id = 'GIMP.GIMP.3'; Group = 'Media'; Scope = 'Machine' }

        # Games
        @{ Id = 'Valve.Steam'; Group = 'Games'; Scope = 'Machine'; SelfUpdating = $true }
        @{ Id = 'GOG.Galaxy'; Group = 'Games'; Scope = 'Machine'; SelfUpdating = $true }

        # Making
        @{ Id = 'SoftFever.OrcaSlicer'; Group = 'Making'; Scope = 'Machine' }

        # Personalisation
        @{ Id = 'StartIsBack.StartAllBack'; Group = 'Personalisation'; Scope = 'Machine'; ShellPatcher = $true; Note = 'Enter licence key.' }
    )
}

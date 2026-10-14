import AppPlugins
import BananaJam
import BananaBoat
import BananaDark
import BananaPeel
import BananaScope
import BananaWars
import BananaSky
import BananaTime
import BananaBlaster
import BananaVista
import FolderMusicPlayer
import ProfilePages

/// Compile-time built-ins. Third-party plugins can follow the same `AppPlugin` shape in their own packages.
enum BuiltInPlugins {
    static func make() -> [any AppPlugin] {
        [
            FolderMusicPlayerPlugin(),
            ProfilePagesPlugin(),
            BananaTimePlugin(),
            BananaSkyPlugin(),
            BananaScopePlugin(),
            BananaDarkPlugin(),
            BananaBlasterPlugin(),
            BananaVistaPlugin(),
            BananaWarsPlugin(),
            BananaJamPlugin(),
            BananaBoatPlugin(),
            BananaPeelPlugin(),
        ]
    }
}

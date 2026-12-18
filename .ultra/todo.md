## Attenol menu bar app

- [x] Scaffold the Xcode project (menu bar only, no Dock icon, no settings)
- [x] Status item menu: Start / Pause and Quit
- [x] Black desktop that hides the wallpaper and desktop icons, restored on Pause
- [x] Do Not Disturb on at Start, off at Pause
  - [x] Build and sign the "Attenol Focus" shortcut the app runs
- [x] Build and verify on this Mac
- [x] Thicker outline for the empty (paused) circle icon
- [x] Paused ring three times the regular outline
- [x] Paused ring outline 2.5 pt

## Release 1.0

- [x] Add the official app icon
- [x] Sign with Developer ID and notarize
- [x] Build the DMG
- [x] Publish the GitHub release

## Version 1.0.1

- [x] Left click switches Start / Pause, right click opens the menu
- [x] Show the version in the menu
- [x] Bump the version to 1.0.1
- [x] Commit and push to GitHub
- [x] Sign with Developer ID and notarize
- [x] Build the DMG
- [x] Publish the GitHub release

## Version 1.0.11

- [x] End the "Attenol Focus" shortcut with Nothing so it returns no result
- [x] Show "Attenol 1.0.11" in the menu instead of "Version …"
- [x] Bump the version to 1.0.11
- [x] Commit and push to GitHub
- [x] Sign with Developer ID and notarize
- [x] Build the DMG
- [x] Publish the GitHub release

## Version 1.1

- [x] Menu choice of what to hide: wallpaper and icons, icons only, or wallpaper only
  - [x] Icons only: cover the icons with a copy of the wallpaper
  - [x] Wallpaper only: black cover below the desktop icons
  - [x] Remember the choice between launches
  - [x] Hide the system pointer again whenever another app shows it, so two cursors never linger
  - [x] Give the system pointer the custom image too, so the Dock and other apps that force it visible still show the custom cursor
  - [x] While a password field has secure input, show the real pointer instead of the overlay, which password dialogs cover
- [x] Bump the version to 1.1
- [x] Build and install on this Mac
- [x] Commit and push to GitHub
- [x] Sign with Developer ID and notarize
- [x] Build the DMG
- [x] Publish the GitHub release

## Version 1.1.1

- [x] Hide Icons: repaint as soon as the wallpaper changes by watching the wallpaper store
- [x] Build and install on this Mac
- [x] Bump the version to 1.1.1
- [x] Commit and push to GitHub
- [x] Sign with Developer ID and notarize
- [x] Build the DMG
- [x] Publish the GitHub release

## Version 1.2

- [x] Hide Icons: cover the icons with a live picture of whatever is drawn beneath them, so wallpaper apps like Sunstill match
  - [x] Ask for Screen Recording only when another app draws the wallpaper; without it, fall back to the system wallpaper file
- [x] Build and install on this Mac
- [x] Bump the version to 1.2
- [x] Commit and push to GitHub

## Custom cursor

- [x] "Use Custom Cursor" menu option that swaps the pointer for the Attenol cursor
  - [x] Draw the cursor from the SVG path, black with a white outline
  - [x] Restore the system arrow when the option is turned off or the app quits
  - [x] Replace every pointer shape — arrow, text, links, move, resize — not only the arrow
  - [x] Remember the choice between launches
- [x] Build and install on this Mac

## Version 1.3

- [x] Bump the version to 1.3
- [x] Commit and push to GitHub
- [x] Sign with Developer ID and notarize
- [x] Build the DMG
- [x] Publish the GitHub release

## Version 1.3.1

- [x] Bump the version to 1.3.1
- [x] Commit and push to GitHub
- [x] Sign with Developer ID and notarize
- [x] Build the DMG
- [x] Publish the GitHub release

## Real pointer cursor

- [x] Make the custom cursor 15% smaller (20 pt to 17 pt)
- [x] Replace the real pointer instead of drawing an overlay, so a second cursor can never show
  - [x] Unregister the system cursors, then register the custom image under every system cursor name and number
  - [x] Keep it set over apps with their own cursors by watching the cursor seed on a background thread
  - [x] Hold it over the Dock with the Dock cursor override, and refresh after app switches, wake and display changes
  - [x] Save the system cursors before replacing them and put them back when the option is turned off or Attenol quits
- [x] Build and install on this Mac

## Version 1.3.2

- [x] Bump the version to 1.3.2
- [x] Commit and push to GitHub
- [x] Sign with Developer ID and notarize
- [x] Build the DMG
- [x] Publish the GitHub release
- [x] Trace why disabling the custom cursor can leave it active
- [x] Fix and verify cursor restoration in 1.3.3
- [x] Sign, notarize and install 1.3.3
- [x] Push main and publish the 1.3.3 release
- [x] Diagnose and fix the visible custom pointer with the preference off
- [x] Install the notarized 1.3.4 build and publish the correction

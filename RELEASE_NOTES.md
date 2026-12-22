# blockblockgo v1.2.6

The browser version is now smooth and bare-bones, and every version draws
lighter.

## Browser version

- **Fixed the lag and input problems.** The image is drawn in cached layers
  (background, locked stack, falling piece), and the locked stack is only
  repainted when a piece actually lands, so the frame rate stays at 60 fps even
  with a tall stack and over long sessions instead of collapsing as the board
  fills up.
- **Fixed pieces moving after a drop and the game fighting the controls.**
  Rotate, hold, hard drop and pause taps on the on-screen buttons are queued
  for the next game tick instead of being faked through held input; a tap
  aimed at a piece that just locked can no longer move or rotate the next
  piece. Held buttons are released cleanly on pause, game over, restart, line
  clears and when the layer hides, so nothing stays stuck.
- **Bare-bones music.** The browser version no longer has a track picker or
  preview buttons. Each place plays one fixed on-theme track:
  - Home menu — **Midnight Drive** (108 BPM 6/8 night cruise)
  - Champions Edition — **Turbo Stack** (140 BPM arcade anthem)
  - Classic Edition — **Bit Runner** (172 BPM 8-bit sprint)
  - Impossible Edition — **Meltdown** (176 BPM acid darksynth)

  Only those four tracks are packed into the web build, which makes the
  download smaller. Windows and Android keep all twelve tracks and the picker.

## Every version

- Playfield, Classic screen, preview panels and the background now use
  precomputed colours and cached layers, and the HUD only updates labels that
  changed, cutting drawing work on Windows and Android too.
- **https://trexcorcoran-design.github.io/blockblock-go/** — reload the page
  to get this update; saves, names and settings are kept.

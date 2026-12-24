# Santa Tracker

little widget to track santa. put it on your taskbar or desktop.

![Santa Tracker](docs/screenshot.png)

## Installing

Grab the RPM or Deb. If you're on NixOS please consider contributing a Nix package, if you're on Arch figure it out yourself.

Grab the packages [here](https://github.com/nothingneko/santatracker/actions/runs/51688958087). If you're not signed in try [nightly.link](https://nightly.link/nothingneko/santatracker/actions/runs/51688958087).

You NEED Plasma 6.2 or later, sorry Ubuntu 24.04 people.

## Building

You need Meson & PyGObject.

```sh
meson setup build --prefix="$HOME/.local" -Dsystemduserunitdir="$HOME/.local/share/systemd/user"
meson install -C build
systemctl --user daemon-reload
```
Lil cheatsheet for my Ultramarine folks
`sudo dnf install meson python3-gobject-base` then run that.

## Technical Notes

I didn't like that a lot of widgets touch the net from inside the Plasma process, so I built a service to do it.


## Credits

Santa data from [NORAD Tracks Santa](https://www.noradsanta.org/). This is an unofficial project. I am not affiliated with or endorsed by NORAD. The feed isn't a documented API, so it could change or disappear :(.

The sleigh icon is from [Font Awesome Free](https://fontawesome.com/), used under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) with tweaks. The map is from [Natural Earth](https://www.naturalearthdata.com/), which is public domain. The code is under the [GPL](LICENCE).

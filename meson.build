project('santatracker', version: '1.0.1', license: ['GPL-3.0-or-later', 'CC-BY-4.0'], meson_version: '>= 1.1.0')

prefix = get_option('prefix')
datadir = prefix / get_option('datadir')
libexecdir = prefix / get_option('libexecdir')
unitdir = get_option('systemduserunitdir')
if unitdir == ''
  unitdir = prefix / 'lib/systemd/user'
endif
applet = datadir / 'plasma/plasmoids/sh.jaiden.santatracker'

conf = configuration_data({
  'LIBEXECDIR': libexecdir,
  'VERSION': meson.project_version(),
})

# Service
install_data(
  'service/santatracker.py',
  rename: 'santatracker',
  install_dir: libexecdir,
  install_mode: 'rwxr-xr-x',
)
configure_file(
  input: 'service/sh.jaiden.SantaTracker.service.in',
  output: 'sh.jaiden.SantaTracker.service',
  configuration: conf,
  install_dir: datadir / 'dbus-1/services',
)
configure_file(
  input: 'service/santatracker.service.in',
  output: 'santatracker.service',
  configuration: conf,
  install_dir: unitdir,
)

# Widget
configure_file(
  input: 'plasmoid/metadata.json.in',
  output: 'metadata.json',
  configuration: conf,
  install_dir: applet,
)
install_subdir('plasmoid/contents', install_dir: applet)
install_data(
  'icons/sh.jaiden.santatracker-symbolic.svg',
  install_dir: datadir / 'icons/hicolor/scalable/apps',
)

%global plasmoid_id sh.jaiden.santatracker

Name:           plasma-applet-santatracker
Version:        1.0.1
Release:        1%{?dist}
Summary:        Plasma widget to track Santa Claus on his journey around the world
License:        GPL-3.0-or-later AND CC-BY-4.0
URL:            https://github.com/nothingneko/santatracker
Source0:        %{url}/archive/refs/tags/v%{version}/santatracker-%{version}.tar.gz
BuildArch:      noarch

BuildRequires:  meson python3-devel systemd-rpm-macros

Requires:       dbus-common hicolor-icon-theme plasma-workspace >= 6.2 python3-gobject-base

%description
Plasma widget to track Santa Claus on his journey around the world. Thank you to NORAD Tracks Santa, not affiliated.

%prep
%autosetup -n santatracker-%{version}

%build
%meson
%meson_build

%install
%meson_install

%post
%systemd_user_post santatracker.service

%preun
%systemd_user_preun santatracker.service

%files
%license LICENCE
%doc README.md
%{_libexecdir}/santatracker
%{_datadir}/dbus-1/services/sh.jaiden.SantaTracker.service
%{_userunitdir}/santatracker.service
%{_datadir}/icons/hicolor/scalable/apps/%{plasmoid_id}-symbolic.svg
%{_datadir}/plasma/plasmoids/%{plasmoid_id}/

%changelog
* Thu Dec 24 2026 Jaiden Riordan <jade@fyralabs.com> - 1.0.1-1
- Update to 1.0.1

* Thu Dec 24 2026 Jaiden Riordan <jade@fyralabs.com> - 1.0.0-1
- Initial package

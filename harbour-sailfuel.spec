Name: harbour-sailfuel
Version: 0.1.0
Release: 26
Summary: Native fuel log for Sailfish OS
License: GPL-3.0-or-later
BuildArch: noarch
AutoReqProv: no
Requires: libsailfishapp-launcher
Requires: sailfishsilica-qt5
Requires: sailfish-components-pickers-qt5
Requires: pyotherside-qml-plugin-python3-qt5
Requires: python3-base
Requires: qt5-qtdeclarative-import-multimedia
Requires: /usr/bin/ffmpeg

%description
Native Spritmonitor client for Sailfish OS.

%install
install -Dm 644 %{source_dir}/qml/harbour-sailfuel.qml %{buildroot}%{_datadir}/%{name}/qml/%{name}.qml
install -Dm 644 %{source_dir}/qml/ReceiptCamera.qml %{buildroot}%{_datadir}/%{name}/qml/ReceiptCamera.qml
install -Dm 644 %{source_dir}/qml/Translations.js %{buildroot}%{_datadir}/%{name}/qml/Translations.js
install -Dm 644 %{source_dir}/python/fuel.py %{buildroot}%{_datadir}/%{name}/python/fuel.py
install -Dm 644 %{source_dir}/harbour-sailfuel.desktop %{buildroot}%{_datadir}/applications/%{name}.desktop

install -Dm 644 %{source_dir}/sailfuel.png %{buildroot}%{_datadir}/icons/hicolor/172x172/apps/%{name}.png

if [ -f "%{_topdir}/client.dat" ]; then
    install -Dm 644 "%{_topdir}/client.dat" %{buildroot}%{_datadir}/%{name}/python/client.dat
fi

install -Dm 644 %{source_dir}/LICENSE %{buildroot}%{_licensedir}/%{name}/LICENSE

%files
%license %{_licensedir}/%{name}/LICENSE
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/172x172/apps/%{name}.png

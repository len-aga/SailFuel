# SailFuel

SailFuel is a native Sailfish OS client for Spritmonitor. It is an independent project.

- View vehicles, fill-up history and statistics.
- Add, edit and delete fill-ups, expenses, notes and reminders.
- Reuse saved fuel stations and enter driving conditions.
- Photograph, rotate and crop receipts before uploading them. Attachment uploads require an eligible Spritmonitor subscription.

The interface is available in English and German. Fresh installations start in English.

## Installation

Download the RPM from [GitHub Releases](https://github.com/len-aga/SailFuel/releases) and install it on Sailfish OS. The app uses Sailfish Silica, Sailfish Pickers, Qt Multimedia, PyOtherSide, Python 3 and FFmpeg. The RPM declares these dependencies.

Open **Settings** from the vehicle overview's pull-down menu, enter your personal Spritmonitor API token and save it. The release RPM includes the SailFuel Application-ID. Your personal token is stored locally and sent to Spritmonitor over HTTPS. SailFuel also accepts a legacy token file at `~/Downloads/Spritmonitor_User_Token.txt`. [Manage your Spritmonitor tokens](https://www.spritmonitor.de/en/my_account/password.html).

## Build from source

Run `./build.sh` with `rpmbuild` available. The noarch RPM is written to `dist/`. For a standard build, place your Application-ID in `~/Downloads/Spritmonitor_API_Key.txt` on the device.

To embed an Application-ID in a build, run `./build.sh --with-app-id < /path/to/application-id.txt`. The ID is encoded as a package resource and can be extracted from the RPM. See the [official Spritmonitor API examples](https://github.com/FundF/Spritmonitor-API-sample-code).

## License

SailFuel is released under the GNU General Public License, version 3 or later (GPL-3.0-or-later). See [LICENSE](LICENSE).

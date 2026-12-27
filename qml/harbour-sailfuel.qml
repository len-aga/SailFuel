import QtQuick 2.6
import Sailfish.Silica 1.0
import Sailfish.Pickers 1.0
import io.thp.pyotherside 1.5
import "Translations.js" as Translations

ApplicationWindow {
    id: app
    property var vehicles: []
    property string language: "en"
    property bool hasToken: false
    property bool settingsReady: false
    readonly property var locale: Qt.locale(language === "de" ? "de_DE" : "en_GB")

    readonly property var tr: {
        var currentLanguage = language
        return function(text) {
            var http = /^Spritmonitor meldet HTTP (\d+)\.$/.exec(text)
            if (http && currentLanguage === "en") return "Spritmonitor returned HTTP " + http[1] + "."
            return Translations.translate(currentLanguage, text)
        }
    }

    function applySettings(result) {
        language = result.language
        hasToken = result.hasToken
        settingsReady = true
        backend.call("fuel.load_account", [], app.apply)
    }
    property string errorText: ""
    property bool saving: false
    property var kinds: ["full", "notfull", "first", "invalid"]
    property var kindLabels: [app.tr("Vollbetankung"), app.tr("Teilbetankung"), app.tr("Erstbetankung"), app.tr("Nicht auswerten")]

    // Array positions are the numeric country IDs used by the Spritmonitor API.
    readonly property var countryCodes: ["", "D", "A", "CH", "F", "B", "CDN", "CZ", "DK", "E", "FIN",
        "FL", "GB", "GR", "H", "I", "IRL", "IS", "L", "LT", "LV", "M", "MA", "MC", "N", "NL",
        "P", "PL", "RO", "RUS", "S", "SK", "SLO", "HR", "UA", "AND", "BiH", "SRB", "EST", "BG",
        "USA", "TR", "RA", "AUS"]
    readonly property var countryNames: [app.tr("Keine Angabe"), app.tr("Deutschland"), app.tr("Österreich"), app.tr("Schweiz"),
        app.tr("Frankreich"), app.tr("Belgien"), app.tr("Kanada"), app.tr("Tschechien"), app.tr("Dänemark"), app.tr("Spanien"), app.tr("Finnland"),
        app.tr("Liechtenstein"), app.tr("Vereinigtes Königreich"), app.tr("Griechenland"), app.tr("Ungarn"), app.tr("Italien"), app.tr("Irland"),
        app.tr("Island"), app.tr("Luxemburg"), app.tr("Litauen"), app.tr("Lettland"), app.tr("Malta"), app.tr("Marokko"), app.tr("Monaco"), app.tr("Norwegen"),
        app.tr("Niederlande"), app.tr("Portugal"), app.tr("Polen"), app.tr("Rumänien"), app.tr("Russland"), app.tr("Schweden"), app.tr("Slowakei"),
        app.tr("Slowenien"), app.tr("Kroatien"), app.tr("Ukraine"), app.tr("Andorra"), app.tr("Bosnien und Herzegowina"), app.tr("Serbien"),
        app.tr("Estland"), app.tr("Bulgarien"), "USA", app.tr("Türkei"), app.tr("Argentinien"), app.tr("Australien")]

    function prefer(rows, id) {
        for (var i = 0; i < rows.length; i++) {
            if (String(rows[i].id) === String(id)) {
                rows.unshift(rows.splice(i, 1)[0])
                break
            }
        }
        return rows
    }

    function apply(result) {
        vehicles = result && result.vehicles || []
        errorText = result && result.error && app.tr(result.error) || (vehicles.length ? "" : app.tr("Keine Fahrzeuge vorhanden."))
    }

    function formatted(value, decimals) {
        return Number(value).toLocaleString(app.locale, "f", decimals)
    }

    function dateLabel(iso) {
        var parts = iso.split("-")
        return new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2])).toLocaleDateString(app.locale, Locale.ShortFormat)
    }

    function save(values, dialog) {
        saving = true
        backend.call("fuel.save_entry", [values], function(result) {
            saving = false
            if (result && result.ok) {
                dialog.historyPage.refresh(false, result.warning ? app.tr(result.warning) : "")
                pageStack.pop()
            } else {
                dialog.validation = result && result.error && app.tr(result.error) || app.tr("Speichern fehlgeschlagen.")
            }
        })
    }

    Python {
        id: backend
        Component.onCompleted: {
            addImportPath(Qt.resolvedUrl("../python"))
            importModule("fuel", function() { call("fuel.get_settings", [], app.applySettings) })
        }
        onError: {
            saving = false
            errorText = app.tr("Die Spritmonitor-Daten konnten nicht verarbeitet werden.")
        }
    }

    cover: Component {
        CoverBackground { Label { anchors.centerIn: parent; text: "SailFuel" } }
    }

    initialPage: Component {
        Page {
            SilicaListView {
                anchors.fill: parent
                model: app.vehicles
                PullDownMenu {
                    MenuItem {
                        text: app.tr("Einstellungen")
                        enabled: app.settingsReady
                        onClicked: pageStack.push(settingsPage)
                    }
                }
                header: Column {
                    width: parent.width
                    PageHeader { title: "SailFuel"; description: app.tr("Spritmonitor-Fahrzeuge") }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: app.tr("Aktualisieren")
                        onClicked: backend.call("fuel.load_account", [], app.apply)
                    }
                    Label {
                        visible: !!app.errorText
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.Wrap
                        text: app.errorText
                    }
                }
                delegate: ListItem {
                    contentHeight: Theme.itemSizeLarge
                    onClicked: pageStack.push(vehiclePage, { vehicle: modelData })
                    Column {
                        x: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        Label { text: modelData.name }
                        Label {
                            text: modelData.fuel
                            color: Theme.secondaryColor
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                }
            }
        }
    }

    Component {
        id: settingsPage
        Page {
            id: settings
            property bool busy: false
            property string message: ""

            function save(language, token, closePage) {
                busy = true
                message = ""
                backend.call("fuel.save_settings", [language, token], function(result) {
                    busy = false
                    if (!result || result.error) {
                        message = app.tr(result && result.error || "Einstellungen konnten nicht gespeichert werden.")
                        return
                    }
                    app.applySettings(result)
                    if (closePage) {
                        userToken.text = ""
                        pageStack.pop()
                    }
                })
            }

            SilicaFlickable {
                anchors.fill: parent
                contentHeight: settingsForm.height + Theme.paddingLarge
                Column {
                    id: settingsForm
                    width: parent.width
                    PageHeader { title: app.tr("Einstellungen") }
                    ComboBox {
                        enabled: !settings.busy
                        width: parent.width
                        label: app.tr("Sprache")
                        currentIndex: app.language === "de" ? 1 : 0
                        menu: ContextMenu {
                            MenuItem { text: "English"; onClicked: settings.save("en", "", false) }
                            MenuItem { text: "Deutsch"; onClicked: settings.save("de", "", false) }
                        }
                    }
                    TextField {
                        id: userToken
                        width: parent.width
                        label: app.tr("Persönlicher API-Zugriffstoken")
                        placeholderText: app.tr("Neuen Token eingeben")
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                        description: app.hasToken ? app.tr("Leer lassen, um den bisherigen Token zu behalten.") : ""
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.Wrap
                        visible: !!settings.message
                        text: settings.message
                    }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: app.tr("Speichern")
                        enabled: !settings.busy
                        onClicked: settings.save(app.language, userToken.text, true)
                    }
                }
                VerticalScrollDecorator {}
            }
        }
    }

    Component {
        id: vehiclePage
        Page {
            id: vehicleView
            property var vehicle
            property var entries: []
            property bool more: false
            property bool loading: false
            property string statusText: ""
            Component.onCompleted: refresh(false)

            function refresh(append, warning) {
                loading = true
                backend.call("fuel.load_history", [vehicle.id, append ? entries.length : 0], function(result) {
                    loading = false
                    statusText = result && result.error && app.tr(result.error) || warning || ""
                    if (!result || result.error) return
                    entries = (append ? entries : []).concat(result.entries)
                    more = result.more
                    if (!entries.length) statusText = app.tr("Noch keine Betankungen.")
                })
            }
            SilicaListView {
                anchors.fill: parent
                model: vehicleView.entries
                PullDownMenu {
                    MenuItem { text: app.tr("Statistik"); onClicked: pageStack.push(statisticsPage, {vehicle: vehicleView.vehicle}) }
                    MenuItem { text: app.tr("Tankstellen"); onClicked: pageStack.push(recordsPage, {vehicle: vehicleView.vehicle, section: "station"}) }
                    MenuItem { text: app.tr("Erinnerungen"); onClicked: pageStack.push(recordsPage, {vehicle: vehicleView.vehicle, section: "reminder"}) }
                    MenuItem { text: app.tr("Kosten und Notizen"); onClicked: pageStack.push(recordsPage, {vehicle: vehicleView.vehicle, section: "costnote"}) }
                }
                header: Column {
                    width: parent.width
                    PageHeader { title: vehicleView.vehicle.name; description: vehicleView.loading ? app.tr("Wird geladen …") : vehicleView.statusText || app.tr("Tankhistorie") }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: app.tr("Betankung hinzufügen")
                        onClicked: pageStack.push(entryPage, { vehicle: vehicleView.vehicle, historyPage: vehicleView, firstEntry: vehicleView.statusText === app.tr("Noch keine Betankungen.") })
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.Wrap
                        visible: vehicleView.entries.length > 0
                        font.italic: true
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.secondaryColor
                        text: app.tr("Zum Bearbeiten antippen, zum Löschen gedrückt halten.")
                    }
                }
                delegate: ListItem {
                    contentHeight: detail.height + 2 * Theme.paddingMedium
                    Separator {
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        color: Theme.secondaryColor
                        horizontalAlignment: Qt.AlignHCenter
                    }
                    onClicked: {
                        if (modelData.tankid)
                            pageStack.push(entryPage, { vehicle: vehicleView.vehicle, historyPage: vehicleView, entry: modelData })
                    }
                    onPressAndHold: {
                        if (!modelData.tankid) return
                        var entry = modelData
                        remorseAction(app.tr("Betankung löschen"), function() {
                            backend.call("fuel.delete_entry", [vehicleView.vehicle.id, entry.tankid, entry.id], function(result) {
                                if (result && result.ok) vehicleView.refresh(false)
                                else vehicleView.statusText = result && result.error && app.tr(result.error) || app.tr("Löschen fehlgeschlagen.")
                            })
                        })
                    }
                    Column {
                        id: detail
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        anchors.centerIn: parent
                        spacing: Theme.paddingSmall
                        Row {
                            width: parent.width
                            Label { width: parent.width / 2; text: app.dateLabel(modelData.date) }
                            Label {
                                width: parent.width / 2
                                horizontalAlignment: Text.AlignRight
                                text: app.formatted(modelData.quantity, 2) + " " + ({1:"l",2:"kg",3:"US gal",4:"imp gal",5:"kWh"})[modelData.quantityunitid]
                            }
                        }
                        Label {
                            width: parent.width
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.secondaryColor
                            text: app.formatted(modelData.odometer, 0) + " km · " + app.formatted(modelData.cost, 2) + (modelData.currencyid === 0 ? " €" : "")
                                  + (modelData.distance > 0 ? " · " + app.formatted(modelData.distance, 1) + app.tr(" km gefahren") : "")
                            wrapMode: Text.Wrap
                        }
                        Label { visible: !!modelData.note; width: parent.width; text: modelData.note; wrapMode: Text.Wrap }
                    }
                }
                footer: Item {
                    width: parent.width
                    height: vehicleView.more ? Theme.itemSizeLarge : 0
                    Button {
                        anchors.centerIn: parent
                        visible: vehicleView.more
                        enabled: !vehicleView.loading
                        text: app.tr("Weitere Einträge laden")
                        onClicked: vehicleView.refresh(true)
                    }
                }
                VerticalScrollDecorator {}
            }
        }
    }

    Component {
        id: entryPage
        Page {
            id: formPage
            property var vehicle
            property var historyPage
            property bool firstEntry: false
            property var entry: null
            property var selectedStation: null
            function chooseStation(station) {
                selectedStation = station
                stationName.text = station.stationname || ""
                stationLocation.text = station.location || ""
                stationRegion.text = ""
                var country = Number(station.countryid)
                stationCountry.currentIndex = country > 0 && country < app.countryNames.length ? country :
                    Math.max(0, app.countryCodes.indexOf(station.country || ""))
            }
            readonly property var tireCodes: ["summertires", "wintertires", "allyeartires"]
            readonly property var styleCodes: ["slow", "normal", "fast"]

            function conditionIndex(codes) {
                var attributes = entryText("attributes").split(",")
                for (var i = 0; i < codes.length; ++i) {
                    if (attributes.indexOf(codes[i]) !== -1) return i + 1
                }
                return 0
            }

            function selectedConditions(field, controls) {
                var codes = entryText(field).split(",").filter(function(code) { return !!code })
                for (var i = 0; i < controls.count; ++i) {
                    var toggle = controls.itemAt(i)
                    var index = codes.indexOf(toggle.code)
                    if (toggle.checked && index === -1) codes.push(toggle.code)
                    if (!toggle.checked && index !== -1) codes.splice(index, 1)
                }
                return codes
            }

            function entryText(key) {
                return entry && entry[key] !== null && entry[key] !== undefined ? String(entry[key]) : ""
            }
            property var options: null
            readonly property var tank: options && options.tanks[entry ? 0 : tankPicker.currentIndex]
            readonly property int unitId: entry ? entry.quantityunitid : tank ? ({1:1, 2:2, 3:5})[tank.quantityunittype] || 1 : 1
            readonly property string unit: ({1:"l", 2:"kg", 3:"US gal", 4:"imp gal", 5:"kWh"})[unitId]
            Component.onCompleted: backend.call("fuel.form_options", [vehicle.id], function(result) {
                if (result && !result.error && result.tanks.length && result.currencies.length) {
                    var defaults = result.defaults || {}
                    var existing = formPage.entry
                    // Populate each menu with its preferred option first, before Silica selects an item.
                    if (existing) {
                        result.tanks = result.tanks.filter(function(tank) {
                            return String(tank.id) === String(existing.tankid)
                        })
                        if (!result.tanks.length) {
                            formPage.validation = app.tr("Der Tank dieser Betankung ist nicht verfügbar.")
                            return
                        }
                    } else {
                        app.prefer(result.tanks, defaults.tank)
                    }
                    result.tanks.forEach(function(tank) {
                        app.prefer(tank.fuels, existing ? existing.fuelsortid : defaults.fuel)
                        if (existing && (!tank.fuels.length || String(tank.fuels[0].id) !== String(existing.fuelsortid)))
                            tank.fuels.unshift({id: existing.fuelsortid, name: app.tr("Bisherige Kraftstoffsorte")})
                    })
                    app.prefer(result.currencies, 0)
                    app.prefer(result.currencies, existing ? existing.currencyid : defaults.currency)
                    typePicker.currentIndex = formPage.firstEntry ? 2 : Math.max(0, app.kinds.indexOf(
                        existing ? existing.type : defaults.kind === "first" ? "full" : defaults.kind))
                    formPage.options = result
                } else {
                    formPage.validation = result && result.error && app.tr(result.error) || app.tr("Keine Tankdaten verfügbar.")
                }
            })
            property date selectedDate: entry ? new Date(entry.date + "T12:00:00") : new Date()
            property string validation: ""
            SilicaFlickable {
                anchors.fill: parent
                contentHeight: form.height + Theme.paddingLarge
                Column {
                    id: form
                    width: parent.width
                    PageHeader { title: formPage.entry ? app.tr("Betankung bearbeiten") : app.tr("Neuer Eintrag"); description: formPage.vehicle.name }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: formPage.selectedDate.toLocaleDateString(app.locale, Locale.LongFormat)
                        onClicked: {
                            var picker = pageStack.push("Sailfish.Silica.DatePickerDialog", {date: formPage.selectedDate})
                            picker.accepted.connect(function() { formPage.selectedDate = picker.date })
                        }
                    }
                    ComboBox {
                        id: typePicker
                        width: parent.width
                        label: app.tr("Art")
                        currentIndex: 0
                        menu: ContextMenu {
                            Repeater { model: app.kindLabels; MenuItem { text: modelData } }
                        }
                    }
                    ComboBox {
                        id: tankPicker
                        label: "Tank"
                        currentIndex: 0
                        visible: !formPage.entry && formPage.options && formPage.options.tanks.length > 1
                        menu: ContextMenu {
                            Repeater {
                                model: formPage.options ? formPage.options.tanks : []
                                MenuItem { text: modelData.name }
                            }
                        }
                    }
                    ComboBox {
                        id: fuelPicker
                        label: app.tr("Kraftstoffsorte")
                        currentIndex: 0
                        menu: ContextMenu {
                            Repeater {
                                model: formPage.tank ? formPage.tank.fuels : []
                                MenuItem { text: modelData.name }
                            }
                        }
                    }
                    ComboBox {
                        id: currencyPicker
                        label: app.tr("Währung")
                        currentIndex: 0
                        menu: ContextMenu {
                            Repeater {
                                model: formPage.options ? formPage.options.currencies : []
                                MenuItem { text: modelData.name }
                            }
                        }
                    }
                    TextField { id: odometer; text: formPage.entryText("odometer").replace(/[.,]0+$/, ""); width: parent.width; label: app.tr("Tachostand (km)"); placeholderText: label; inputMethodHints: Qt.ImhDigitsOnly }
                    TextField { id: distance; text: formPage.entryText("trip"); width: parent.width; label: app.tr("Strecke (km)"); placeholderText: label; inputMethodHints: Qt.ImhFormattedNumbersOnly }
                    TextField { id: quantity; text: formPage.entryText("quantity"); width: parent.width; label: app.tr("Menge (") + formPage.unit + ")"; placeholderText: label; inputMethodHints: Qt.ImhFormattedNumbersOnly }
                    TextField { id: cost; text: formPage.entryText("cost"); width: parent.width; label: app.tr("Gesamtpreis"); placeholderText: label; inputMethodHints: Qt.ImhFormattedNumbersOnly }
                    SectionHeader { text: app.tr("Tankstelle") }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: app.tr("Gespeicherte Tankstelle auswählen")
                        onClicked: pageStack.push(recordsPage, {vehicle: formPage.vehicle, section: "station", stationTarget: formPage})
                    }
                    TextField { id: stationName; width: parent.width; label: app.tr("Tankstelle"); placeholderText: label; text: formPage.entryText("stationname") }
                    ComboBox {
                        id: stationCountry
                        width: parent.width
                        label: app.tr("Land")
                        currentIndex: Math.max(0, app.countryCodes.indexOf(formPage.entryText("country")))
                        menu: ContextMenu {
                            Repeater { model: app.countryNames; MenuItem { text: modelData } }
                        }
                    }
                    TextField {
                        id: stationRegion
                        width: parent.width
                        label: app.tr("Großraum (optional)")
                        placeholderText: label
                        description: app.tr("Wird bei Spritmonitor zusammen mit dem Ort gespeichert.")
                    }
                    TextField { id: stationLocation; width: parent.width; label: app.tr("Ort"); placeholderText: label; text: formPage.entryText("location") }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: !!formPage.entry
                        text: app.tr("Anhänge verwalten")
                        onClicked: pageStack.push(attachmentsPage, {
                            vehicle: formPage.vehicle, kind: "fueling", record: formPage.entry,
                            sourcePage: formPage.historyPage
                        })
                    }
                    SectionHeader { text: app.tr("Fahrbedingungen") }
                    ComboBox {
                        id: tirePicker
                        width: parent.width
                        label: app.tr("Reifen")
                        currentIndex: formPage.conditionIndex(formPage.tireCodes)
                        menu: ContextMenu {
                            Repeater {
                                model: [app.tr("Keine Angabe"), app.tr("Sommerreifen"), app.tr("Winterreifen"), app.tr("Ganzjahresreifen")]
                                MenuItem { text: modelData }
                            }
                        }
                    }
                    ComboBox {
                        id: stylePicker
                        width: parent.width
                        label: app.tr("Fahrweise")
                        currentIndex: formPage.conditionIndex(formPage.styleCodes)
                        menu: ContextMenu {
                            Repeater {
                                model: [app.tr("Keine Angabe"), app.tr("Bewusst sparsam"), "Normal", app.tr("Flott")]
                                MenuItem { text: modelData }
                            }
                        }
                    }
                    SectionHeader { text: app.tr("Strecken") }
                    Repeater {
                        id: streetSwitches
                        model: [
                            {code: "autobahn", title: app.tr("Autobahn")},
                            {code: "city", title: app.tr("Stadt")},
                            {code: "land", title: app.tr("Landstraße")}
                        ]
                        TextSwitch {
                            property string code: modelData.code
                            text: modelData.title
                            checked: formPage.entryText("streets").split(",").indexOf(code) !== -1
                        }
                    }
                    SectionHeader { text: "Extras" }
                    Repeater {
                        id: extraSwitches
                        model: [
                            {code: "ac", title: app.tr("Klimaanlage")},
                            {code: "trailer", title: app.tr("Anhänger")},
                            {code: "heating", title: app.tr("Standheizung")}
                        ]
                        TextSwitch {
                            property string code: modelData.code
                            text: modelData.title
                            checked: formPage.entryText("attributes").split(",").indexOf(code) !== -1
                        }
                    }
                    TextArea { id: note; text: formPage.entryText("note"); width: parent.width; label: app.tr("Bemerkung"); placeholderText: label }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        visible: !!formPage.validation || !!app.errorText
                        wrapMode: Text.Wrap
                        text: formPage.validation || app.errorText
                    }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: app.tr("Speichern")
                        enabled: !app.saving && !!formPage.tank && !!formPage.tank.fuels[fuelPicker.currentIndex] && !!formPage.options.currencies[currencyPicker.currentIndex] && !!odometer.text.trim() && !!quantity.text.trim()
                        onClicked: {
                            formPage.validation = ""
                            var values = {
                                entry: formPage.entry ? formPage.entry.id : 0,
                                vehicle: formPage.vehicle.id, tank: formPage.tank.id, unit: formPage.unitId,
                                fuel: formPage.tank.fuels[fuelPicker.currentIndex].id,
                                currency: formPage.options.currencies[currencyPicker.currentIndex].id,
                                clientid: formPage.options.clientid, date: Qt.formatDate(formPage.selectedDate, "yyyy-MM-dd"),
                                kind: app.kinds[typePicker.currentIndex], odometer: odometer.text, distance: distance.text,
                                quantity: quantity.text, cost: cost.text, note: note.text
                            }
                            if (formPage.selectedStation) {
                                values.position = formPage.selectedStation.position || ""
                            }
                            var initialCountry = Math.max(0, app.countryCodes.indexOf(formPage.entryText("country")))
                            if (stationCountry.currentIndex >= 0 &&
                                    (formPage.selectedStation || stationCountry.currentIndex !== initialCountry)) {
                                values.country = stationCountry.currentIndex
                            }
                            if (formPage.selectedStation || stationRegion.text.trim() || stationName.text !== formPage.entryText("stationname") ||
                                    stationLocation.text !== formPage.entryText("location")) {
                                values.stationname = stationName.text
                                var region = stationRegion.text.trim()
                                var location = stationLocation.text.trim()
                                values.location = region && location ? region + " · " + location : region || location
                            }
                            var attributes = formPage.selectedConditions("attributes", extraSwitches).filter(function(code) {
                                return formPage.tireCodes.indexOf(code) === -1 && formPage.styleCodes.indexOf(code) === -1
                            })
                            if (tirePicker.currentIndex > 0) attributes.push(formPage.tireCodes[tirePicker.currentIndex - 1])
                            if (stylePicker.currentIndex > 0) attributes.push(formPage.styleCodes[stylePicker.currentIndex - 1])
                            values.attributes = attributes.join(",")
                            values.streets = formPage.selectedConditions("streets", streetSwitches).join(",")
                            app.save(values, formPage)
                        }
                    }
                }
                VerticalScrollDecorator {}
            }
        }
    }
    Component {
        id: recordsPage
        Page {
            id: records
            property var vehicle
            property string section
            property var stationTarget: null
            property var rows: []
            property bool more: false
            property bool busy: false
            property string message: ""
            property string heading: ({costnote: app.tr("Kosten und Notizen"), reminder: app.tr("Erinnerungen"), station: app.tr("Tankstellen")})[section] || ""

            Component.onCompleted: refresh(false)

            function refresh(append) {
                busy = true
                backend.call("fuel.load_section", [section, vehicle.id, append ? rows.length : 0], function(result) {
                    busy = false
                    message = app.tr(result.error) || ""
                    if (!result.error) {
                        rows = (append ? rows : []).concat(result.rows)
                        more = !!result.more
                        if (!rows.length) message = app.tr("Noch keine Einträge.")
                    }
                })
            }

            function openEditor(record) {
                pageStack.push(recordEditor, {sourcePage: records, vehicle: vehicle, section: section, record: record})
            }

            SilicaListView {
                anchors.fill: parent
                model: records.rows
                PullDownMenu {
                    MenuItem { enabled: !records.busy; text: app.tr("Aktualisieren"); onClicked: records.refresh(false) }
                    MenuItem { visible: records.section !== "station"; text: app.tr("Hinzufügen"); onClicked: records.openEditor(null) }
                }
                header: Column {
                    width: parent.width
                    PageHeader { title: records.heading; description: records.busy ? app.tr("Wird geladen …") : records.message }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: records.section !== "station"
                        text: app.tr("Hinzufügen")
                        onClicked: records.openEditor(null)
                    }
                }
                delegate: ListItem {
                    contentHeight: recordSummary.height + 2 * Theme.paddingSmall
                    onClicked: {
                        if (records.stationTarget) {
                            records.stationTarget.chooseStation(modelData)
                            pageStack.pop()
                        } else if (records.section !== "station") {
                            records.openEditor(modelData)
                        }
                    }
                    Column {
                        id: recordSummary
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        anchors.centerIn: parent
                        Label { width: parent.width; text: records.section === "costnote" ? app.tr(modelData.title) : modelData.title; wrapMode: Text.Wrap; textFormat: Text.PlainText }
                        Label { width: parent.width; text: records.section === "reminder" ? app.tr(modelData.subtitle) : modelData.subtitle; wrapMode: Text.Wrap; color: Theme.secondaryColor; textFormat: Text.PlainText }
                        Label {
                            visible: records.section === "costnote" && !!modelData.note
                            width: parent.width
                            text: modelData.note || ""
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                        }
                    }
                }
                footer: Button {
                    x: (records.width - width) / 2
                    visible: records.more
                    enabled: !records.busy
                    text: app.tr("Weitere Einträge laden")
                    onClicked: records.refresh(true)
                }
                VerticalScrollDecorator {}
            }
        }
    }

    Component {
        id: recordEditor
        Page {
            id: editor
            property var sourcePage
            property var vehicle
            property string section
            property var record: null
            readonly property bool isCost: section === "costnote"
            property bool busy: false
            property string message: ""
            property var options: null

            function field(key) {
                return record && record[key] !== undefined && record[key] !== null ? String(record[key]) : ""
            }

            function iso(value) {
                var parts = value.split(".")
                return parts.length === 3 ? parts[2] + "-" + parts[1] + "-" + parts[0] : value
            }

            Component.onCompleted: {
                if (!isCost) return
                backend.call("fuel.editor_options", [], function(result) {
                    if (result.error) {
                        message = app.tr(result.error)
                        return
                    }
                    app.prefer(result.types, record ? record.costtype : 0)
                    app.prefer(result.currencies, record ? record.currencyid : 0)
                    options = result
                })
            }

            function send(action) {
                var values = {}
                if (action === "save") {
                    values = {note: recordNote.text, clientid: options ? options.clientid : reminderToken}
                    if (isCost) {
                        values.date = recordDate.text
                        values.costtype = options.types[costType.currentIndex].id
                        values.currencyid = options.currencies[costCurrency.currentIndex].id
                        values.price = price.text
                        values.odometer = costOdometer.text
                        values.repeatinterval = repeatMonths.text
                    } else {
                        values.nextdate = recordDate.text
                        values.next_odometer = dueOdometer.text
                        values.days_before = advanceDays.text
                        values.interval_months = repeatMonths.text
                        values.odo_interval = repeatDistance.text
                        values.mail_notification = emailReminder.checked ? 1 : 0
                    }
                }
                busy = true
                message = ""
                backend.call("fuel.update_record", [section, vehicle.id, record ? record.id : 0, action, values], function(result) {
                    busy = false
                    if (result.ok) {
                        sourcePage.refresh(false)
                        pageStack.pop()
                    } else {
                        message = app.tr(result.error)
                    }
                })
            }

            property string reminderToken: ""
            onStatusChanged: {
                if (status === PageStatus.Active && !isCost && !record && !reminderToken)
                    backend.call("fuel.new_client_id", [], function(token) { reminderToken = token })
            }

            RemorsePopup { id: recordRemorse }

            SilicaFlickable {
                anchors.fill: parent
                contentHeight: recordForm.height + Theme.paddingLarge
                Column {
                    id: recordForm
                    width: parent.width
                    PageHeader { title: editor.isCost ? app.tr("Kosten / Notiz") : app.tr("Erinnerung"); description: editor.vehicle.name }
                    ComboBox {
                        id: costType
                        visible: editor.isCost
                        label: app.tr("Kategorie")
                        currentIndex: 0
                        menu: ContextMenu {
                            Repeater { model: editor.options ? editor.options.types : []; MenuItem { text: modelData.name } }
                        }
                    }
                    TextField {
                        id: recordDate
                        width: parent.width
                        label: editor.isCost ? app.tr("Datum (JJJJ-MM-TT)") : app.tr("Fällig am (JJJJ-MM-TT)")
                        placeholderText: label
                        text: editor.record ? editor.iso(editor.field(editor.isCost ? "date" : "nextdate")) :
                            editor.isCost ? Qt.formatDate(new Date(), "yyyy-MM-dd") : ""
                    }
                    ComboBox {
                        id: costCurrency
                        visible: editor.isCost
                        label: app.tr("Währung")
                        currentIndex: 0
                        menu: ContextMenu {
                            Repeater { model: editor.options ? editor.options.currencies : []; MenuItem { text: modelData.name } }
                        }
                    }
                    TextField { id: price; visible: editor.isCost; width: parent.width; label: app.tr("Betrag"); placeholderText: label; text: editor.field("cost"); inputMethodHints: Qt.ImhFormattedNumbersOnly }
                    TextField { id: costOdometer; visible: editor.isCost; width: parent.width; label: app.tr("Tachostand"); placeholderText: label; text: editor.field("odometer").replace(/[.,]0+$/, ""); inputMethodHints: Qt.ImhDigitsOnly }
                    TextField { id: dueOdometer; visible: !editor.isCost; width: parent.width; label: app.tr("Fällig bei (km)"); placeholderText: label; text: editor.field("next_odometer"); inputMethodHints: Qt.ImhDigitsOnly }
                    TextField { id: advanceDays; visible: !editor.isCost; width: parent.width; label: app.tr("Vorlauf (Tage)"); placeholderText: label; text: editor.record ? editor.field("days_before") : "1"; inputMethodHints: Qt.ImhDigitsOnly }
                    TextField { id: repeatMonths; width: parent.width; label: app.tr("Wiederholung (Monate)"); placeholderText: label; text: editor.field(editor.isCost ? "repeatinterval" : "interval_months"); inputMethodHints: Qt.ImhDigitsOnly }
                    TextField { id: repeatDistance; visible: !editor.isCost; width: parent.width; label: app.tr("Wiederholung (km)"); placeholderText: label; text: editor.field("odo_interval"); inputMethodHints: Qt.ImhDigitsOnly }
                    TextSwitch { id: emailReminder; visible: !editor.isCost; text: app.tr("Per E-Mail erinnern"); checked: editor.field("mail_notification") === "1" }
                    TextArea { id: recordNote; width: parent.width; label: app.tr("Notiz"); placeholderText: label; text: editor.field("note") }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        visible: !!editor.message
                        wrapMode: Text.Wrap
                        text: editor.message
                    }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: app.tr("Speichern")
                        enabled: !editor.busy && (editor.isCost ? !!editor.options &&
                            !!editor.options.types[costType.currentIndex] && !!editor.options.currencies[costCurrency.currentIndex] :
                            (!!editor.record || !!editor.reminderToken))
                        onClicked: editor.send("save")
                    }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: editor.isCost && !!editor.record
                        text: app.tr("Anhänge verwalten")
                        onClicked: pageStack.push(attachmentsPage, {vehicle: editor.vehicle, kind: "costnote", record: editor.record, sourcePage: editor.sourcePage})
                    }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: !editor.isCost && !!editor.record && editor.field("completed") !== "1"
                        enabled: !editor.busy
                        text: app.tr("Als erledigt markieren")
                        onClicked: editor.send("complete")
                    }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: !!editor.record
                        enabled: !editor.busy
                        text: app.tr("Eintrag löschen")
                        onClicked: recordRemorse.execute(app.tr("Eintrag löschen"), function() { editor.send("delete") })
                    }
                }
                VerticalScrollDecorator {}
            }
        }
    }

    Component {
        id: statisticsPage
        Page {
            id: stats
            property var vehicle
            property var data: null
            property bool busy: false
            property string message: ""

            Component.onCompleted: refresh()

            function refresh() {
                busy = true
                message = ""
                backend.call("fuel.statistics", [vehicle.id, startDate.text.trim(), endDate.text.trim()], function(result) {
                    busy = false
                    message = app.tr(result.error) || ""
                    data = result.error ? null : result
                })
            }

            SilicaFlickable {
                anchors.fill: parent
                contentHeight: statsForm.height + Theme.paddingLarge
                Column {
                    id: statsForm
                    width: parent.width
                    PageHeader { title: app.tr("Statistik"); description: stats.vehicle.name }
                    TextField { id: startDate; width: parent.width; label: app.tr("Von (JJJJ-MM-TT)"); placeholderText: label }
                    TextField { id: endDate; width: parent.width; label: app.tr("Bis (JJJJ-MM-TT)"); placeholderText: label }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: app.tr("Auswerten")
                        enabled: !stats.busy
                        onClicked: stats.refresh()
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.Wrap
                        text: stats.busy ? app.tr("Wird geladen …") : stats.message || (stats.data ?
                            app.tr("Gefahrene Strecke: ") + app.formatted(stats.data.distance, 1) + " " + stats.data.distanceUnit : "")
                    }
                    Repeater {
                        model: stats.data ? [
                            {title: app.tr("Ausgaben"), rows: stats.data.costs.expenses || []},
                            {title: app.tr("Erstattungen"), rows: stats.data.costs.refunds || []}
                        ] : []
                        Column {
                            width: parent.width
                            SectionHeader { text: modelData.title }
                            Repeater {
                                model: modelData.rows
                                Label {
                                    x: Theme.horizontalPageMargin
                                    width: parent.width - 2 * x
                                    wrapMode: Text.Wrap
                                    text: modelData.name + " · " + app.formatted(modelData.costsum, 2) + " " + modelData.curname
                                    textFormat: Text.PlainText
                                }
                            }
                        }
                    }
                    SectionHeader { visible: !!stats.data; text: app.tr("Verbrauch nach Kalendermonat · gesamt") }
                    Repeater {
                        model: stats.data ? stats.data.months : []
                        Label {
                            x: Theme.horizontalPageMargin
                            width: parent.width - 2 * x
                            text: app.locale.standaloneMonthName(Number(modelData.month) - 1) + " · " +
                                (Number(modelData.consumption) ? app.formatted(modelData.consumption, 2) + " " + stats.data.consumptionUnit : "—")
                        }
                    }
                    Repeater {
                        model: stats.data ? stats.data.tanks : []
                        Column {
                            width: parent.width
                            SectionHeader { text: modelData.name }
                            Repeater {
                                model: modelData.groups
                                Column {
                                    width: parent.width
                                    SectionHeader {
                                        text: ({tires: app.tr("Reifen"), driving_style: app.tr("Fahrweise"), roads: app.tr("Strecken"), extras: "Extras", fuelsorts: app.tr("Kraftstoffe")})[modelData.name] || modelData.name
                                    }
                                    Repeater {
                                        model: modelData.content || []
                                        Label {
                                            x: Theme.horizontalPageMargin
                                            width: parent.width - 2 * x
                                            wrapMode: Text.Wrap
                                            textFormat: Text.PlainText
                                            text: modelData.name + " · " + app.formatted(modelData.consumption, 2) + " " + modelData.consumptionunit
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                VerticalScrollDecorator {}
            }
        }
    }

    Component {
        id: attachmentsPage
        Page {
            id: attachments
            readonly property var backendBridge: backend
            property var vehicle
            property string kind
            property var record
            property var sourcePage
            property var items: []
            property var quota: null
            property bool busy: false
            property string message: ""

            Component.onCompleted: {
                items = record.attachments || []
                refreshQuota()
            }

            function refreshQuota() {
                backend.call("fuel.attachment", ["quota", vehicle.id, kind, record.id], function(result) {
                    quota = result.quota || null
                    if (result.error) message = app.tr(result.error)
                })
            }

            readonly property bool canUpload: !busy && items.length < 2 &&
                                              !!quota && quota.subscription && quota.free > 0

            function act(action, item, path, edits) {
                var photo = action === "photo"
                if (busy || ((photo || action === "upload") && !canUpload)) {
                    if (photo) backend.call("fuel.clear_receipt", [path])
                    return
                }
                busy = true
                message = ""
                var method = photo ? "fuel.upload_receipt" : "fuel.attachment"
                var args = photo ? [vehicle.id, kind, record.id, path, edits] :
                    [action, vehicle.id, kind, record.id, item ? item.id : 0, path || (item ? item.filename : "")]
                backend.call(method, args, function(result) {
                    if (photo) backend.call("fuel.clear_receipt", [path])
                    busy = false
                    if (!result || !result.ok) {
                        message = result && result.error && app.tr(result.error) || app.tr("Anhang konnte nicht verarbeitet werden.")
                        return
                    }
                    if (action === "download") {
                        message = app.tr("Gespeichert in Downloads: ") + result.filename
                        return
                    }
                    items = action === "delete" ? items.filter(function(row) {
                        return row.id !== item.id
                    }) : items.concat([result.item])
                    record.attachments = items
                    sourcePage.refresh(false)
                    quota = null
                    refreshQuota()
                })
            }

            function openCamera() {
                var component = Qt.createComponent("ReceiptCamera.qml")
                if (component.status !== Component.Ready) {
                    message = app.tr("Kameraseite konnte nicht geladen werden.")
                    console.warn(component.errorString())
                    return
                }
                var day = String(record.date || "")
                var parts = day.split("-")
                if (parts.length === 3) day = parts.reverse().join(".")
                if (!/^\d{2}\.\d{2}\.\d{4}$/.test(day)) day = Qt.formatDate(new Date(), "dd.MM.yyyy")
                var cameraPage = pageStack.push(component, {
                    suggestedName: day + "_" + app.tr("Tankbeleg") + ".jpg",
                    backend: attachments.backendBridge, language: app.language
                })
                if (cameraPage)
                    cameraPage.photoAccepted.connect(function(path, edits) {
                        attachments.act("photo", null, path, edits)
                    })
            }

            Component {
                id: receiptPicker
                FilePickerPage {
                    onSelectedContentPropertiesChanged: {
                        if (selectedContentProperties.filePath)
                            attachments.act("upload", null, selectedContentProperties.filePath)
                    }
                }
            }

            SilicaListView {
                anchors.fill: parent
                model: attachments.items
                header: Column {
                    width: parent.width
                    PageHeader { title: app.tr("Anhänge"); description: attachments.vehicle.name }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.Wrap
                        text: attachments.busy ? app.tr("Wird verarbeitet …") : attachments.message ||
                            (attachments.quota ? (attachments.quota.subscription ?
                             app.tr("Freie Plätze im Konto: ") + attachments.quota.free :
                             app.tr("Für Uploads brauchst du ein Spritmonitor-Abo.")) : app.tr("Kontingent wird geladen …"))
                    }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: app.tr("Datei hinzufügen")
                        enabled: attachments.canUpload
                        onClicked: pageStack.push(receiptPicker)
                    }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: app.tr("Kassenbeleg fotografieren")
                        enabled: attachments.canUpload
                        onClicked: attachments.openCamera()
                    }
                }
                delegate: ListItem {
                    enabled: !attachments.busy
                    contentHeight: Theme.itemSizeMedium
                    onClicked: attachments.act("download", modelData, "")
                    menu: ContextMenu {
                        MenuItem { text: app.tr("In Downloads speichern"); onClicked: attachments.act("download", modelData, "") }
                        MenuItem {
                            text: app.tr("Anhang löschen")
                            onClicked: {
                                var item = modelData
                                remorseAction(app.tr("Anhang löschen"), function() { attachments.act("delete", item, "") })
                            }
                        }
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        truncationMode: TruncationMode.Fade
                        text: modelData.filename
                        textFormat: Text.PlainText
                    }
                }
                VerticalScrollDecorator {}
            }
        }
    }
}

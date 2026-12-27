"""SailFuel Spritmonitor access."""
import base64
import json
import re
import os
import tempfile
from datetime import date, datetime
from decimal import Decimal, InvalidOperation
from functools import lru_cache
from pathlib import Path
from urllib.error import URLError
from urllib.parse import unquote, urlencode, urlsplit
from uuid import uuid4

PREFERENCES = Path(os.environ.get("XDG_CONFIG_HOME", str(Path.home() / ".config"))) / "harbour-sailfuel" / "defaults.json"


def preferences():
    try:
        data = json.loads(PREFERENCES.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def remember(values):
    data = preferences()
    data[str(int(values["vehicle"]))] = {
        key: values[key] for key in ("tank", "kind", "fuel", "currency")
    }
    PREFERENCES.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=PREFERENCES.parent, delete=False) as file:
        pending = Path(file.name)
        try:
            json.dump(data, file)
            file.flush()
            pending.replace(PREFERENCES)
        finally:
            pending.unlink(missing_ok=True)


SETTINGS = PREFERENCES.with_name("settings.json")
DOWNLOAD_TOKEN = "Spritmonitor_User_Token.txt"


def read_settings():
    try:
        data = json.loads(SETTINGS.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def valid_credential(value):
    return bool(value) and value.isascii() and all(33 <= ord(c) <= 126 for c in value)


def user_token(settings):
    token = settings.get("token")
    if token:
        return token
    try:
        return (Path.home() / "Downloads" / DOWNLOAD_TOKEN).read_text(encoding="utf-8-sig").strip()
    except (OSError, ValueError):
        return ""


def get_settings():
    settings = read_settings()
    return {"language": "de" if settings.get("language") == "de" else "en",
            "hasToken": valid_credential(user_token(settings))}


def save_settings(language, token):
    token = token.strip()
    if language not in ("en", "de") or (token and not valid_credential(token)):
        return {"error": "Token ist ungültig."}
    settings = read_settings()
    settings["language"] = language
    if token:
        settings["token"] = token
    try:
        SETTINGS.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(mode="w", dir=SETTINGS.parent, delete=False) as file:
            pending = Path(file.name)
            try:
                json.dump(settings, file)
                file.flush()
                pending.replace(SETTINGS)
            finally:
                pending.unlink(missing_ok=True)
        fuel_types.cache_clear()
        return get_settings()
    except OSError:
        return {"error": "Einstellungen konnten nicht gespeichert werden."}


def number(value, maximum):
    result = Decimal(value.strip().replace(",", "."))
    if not result.is_finite() or not 0 <= result <= maximum:
        raise ValueError()
    return result


def request_api(path, body=None, content_type=None, download=False):
    from urllib.error import HTTPError
    from urllib.request import HTTPRedirectHandler, Request, build_opener

    class NoRedirect(HTTPRedirectHandler):
        def redirect_request(self, *args, **kwargs):
            return None

    settings = read_settings()
    token = user_token(settings)
    if not valid_credential(token):
        raise ValueError("Bitte persönlichen Spritmonitor-Token in den Einstellungen eingeben.")
    resource = Path(__file__).with_name("client.dat")
    try:
        try:
            app_id = base64.b64decode(resource.read_bytes(), validate=True).decode("ascii")
        except FileNotFoundError:
            app_id = (Path.home() / "Downloads" / "Spritmonitor_API_Key.txt").read_text(encoding="utf-8-sig").strip()
        if not valid_credential(app_id):
            raise ValueError()
    except (OSError, ValueError):
        message = ("Die Spritmonitor-Konfiguration im Paket ist ungültig." if resource.is_file()
                   else "Bitte Spritmonitor-App-Schlüssel im Download-Ordner prüfen.")
        raise ValueError(message) from None
    headers = {
        "Accept-Language": "de" if settings.get("language") == "de" else "en",
        "Application-ID": app_id, "Authorization": "Bearer " + token, "User-Agent": "SailFuel/0.1",
    }
    if content_type:
        headers["Content-Type"] = content_type
    request = Request("https://api.spritmonitor.de/v1" + path, data=body, headers=headers)
    try:
        with build_opener(NoRedirect()).open(request, timeout=75 if body is not None else 15) as response:
            if download:
                return response.headers.get_content_type(), response.read(2_000_001)
            rows = json.loads(response.read(4 * 1024 * 1024))
        return rows
    except HTTPError as error:
        raise ValueError(f"Spritmonitor meldet HTTP {error.code}.") from None


def load_account():
    try:
        rows = request_api("/vehicles.json")
        if not isinstance(rows, list):
            raise ValueError
        vehicles = [{"id": row["id"], "name": row.get("name") or
                     " ".join(str(row.get(key) or "") for key in ("make", "model")).strip()
                     or "Fahrzeug", "fuel": str(row.get("fueltype") or "")}
                    for row in rows]
        return {"vehicles": vehicles}
    except ValueError as error:
        return {"error": str(error) or "Ungültige Fahrzeugliste."}
    except (OSError, KeyError, TypeError):
        return {"error": "Die Fahrzeugliste konnte nicht geladen werden."}


@lru_cache(maxsize=1)
def fuel_types():
    return request_api("/fuelsorts.json")


def load_history(vehicle_id, offset=0):
    try:
        path = f"/vehicle/{int(vehicle_id)}"
        rows = request_api(path + "/fuelings.json?" + urlencode({"limit": 25, "offset": int(offset)}))
        if not isinstance(rows, list):
            raise ValueError("Spritmonitor konnte die Tankhistorie nicht liefern.")
        entries = [dict(row, date=datetime.strptime(row["date"], "%d.%m.%Y").date().isoformat(),
                        distance=row.get("trip") or 0) for row in rows]
        return {"entries": entries, "more": len(rows) == 25}
    except (ValueError, KeyError, TypeError, OSError):
        return {"error": "Die Tankhistorie konnte nicht geladen werden."}


def form_options(vehicle_id):
    try:
        tanks = request_api(f"/vehicle/{int(vehicle_id)}/tanks.json")
        currencies = request_api("/currencies.json")
        options = [dict(tank, fuels=[fuel for fuel in fuel_types()
                                    if int(fuel["type"]) == int(tank["fuelsorttype"])])
                   for tank in tanks]
        return {"tanks": options, "currencies": currencies, "clientid": uuid4().hex,
                "defaults": preferences().get(str(int(vehicle_id)), {})}
    except (ValueError, KeyError, TypeError, OSError):
        return {"error": "Tanks und Kraftstoffsorten konnten nicht geladen werden."}


def save_entry(values):
    try:
        day = date.fromisoformat(values["date"])
        odometer = number(values["odometer"], 10_000_000)
        quantity = number(values["quantity"], 10_000)
        if odometer != int(odometer) or quantity <= 0 or values["kind"] not in ("full", "notfull", "first", "invalid"):
            raise ValueError
        params = dict(date=day.strftime("%d.%m.%Y"), odometer=int(odometer),
                      quantity=quantity, type=values["kind"], pricetype=0,
                      fuelsortid=int(values["fuel"]), quantityunitid=int(values["unit"]),
                      currencyid=int(values["currency"]), note=values["note"].strip())
        for field, key in (("cost", "price"), ("distance", "trip")):
            if values[field].strip():
                params[key] = number(values[field], 10_000_000)
        for key in ("stationname", "location", "position", "country", "attributes", "streets"):
            if key in values:
                params[key] = values[key]
        path = f'/vehicle/{int(values["vehicle"])}/tank/{int(values["tank"])}/fueling'
        editing = bool(values.get("entry"))
        if editing:
            path += f'/{int(values["entry"])}'
        else:
            params["clientid"] = values["clientid"]
    except (KeyError, ValueError, TypeError, InvalidOperation):
        return {"error": "Bitte Datum, Tachostand, Strecke, Menge und Kosten prüfen."}
    try:
        result = request_api(path + ".json?" + urlencode(params))
    except (OSError, ValueError):
        return {"error": "Speicherstatus unklar. In diesem Formular erneut versuchen."}
    confirmed = isinstance(result, dict) and (result.get("errors") == 0 if editing else
                                              not result.get("errors") and result.get("id"))
    if not confirmed:
        return {"error": "Spritmonitor hat die Betankung nicht bestätigt. Bitte Eingaben prüfen."}
    if editing:
        return {"ok": True}
    try:
        remember(values)
    except OSError:
        return {"ok": True, "warning": "Betankung gespeichert. Vorgaben konnten nicht gespeichert werden."}
    return {"ok": True}


def delete_entry(vehicle, tank, entry):
    try:
        path = f"/vehicle/{int(vehicle)}/tank/{int(tank)}/fueling/{int(entry)}.delete"
        result = request_api(path)
    except (OSError, ValueError, TypeError):
        return {"error": "Löschen konnte nicht bestätigt werden. Bitte Verlauf aktualisieren."}
    if not isinstance(result, dict) or result.get("errors") != 0:
        return {"error": "Spritmonitor hat das Löschen nicht bestätigt."}
    return {"ok": True}


def load_section(section, vehicle, offset=0):
    try:
        base = f"/vehicle/{int(vehicle)}"
        if section == "costnote":
            rows = request_api(base + "/costsnotes.json?" + urlencode({"limit": 25, "offset": int(offset)}))
            types = {str(item["id"]): item["name"] for item in request_api("/costtypes.json")}
            currencies = {str(item["id"]): item["name"] for item in request_api("/currencies.json")}
            return {"rows": [dict(row, title=types.get(str(row["costtype"]), "Kosten / Notiz"),
                                  subtitle=f'{row["date"]} · {row.get("cost") or 0} {currencies.get(str(row.get("currencyid")), "")}')
                             for row in rows], "more": len(rows) == 25}
        if section == "reminder":
            rows = request_api("/reminders.json")
            return {"rows": [dict(row, title=row.get("note") or "Erinnerung",
                                  subtitle="Erledigt" if int(row.get("completed") or 0) else
                                  " · ".join(filter(None, (row.get("nextdate"), f'{row["next_odometer"]} km' if row.get("next_odometer") else ""))))
                             for row in rows if int(row["vehicle"]) == int(vehicle)]}
        if section == "station":
            return {"rows": [dict(row, title=row.get("stationname") or row.get("location") or "Tankstelle",
                                  subtitle=" · ".join(filter(None, (row.get("location"), row.get("country")))))
                             for row in request_api("/stations.json")]}
        raise ValueError()
    except (OSError, ValueError, TypeError, KeyError) as error:
        return {"error": str(error) or "Liste konnte nicht geladen werden."}


def editor_options():
    try:
        return {"types": request_api("/costtypes.json"), "currencies": request_api("/currencies.json"),
                "clientid": uuid4().hex}
    except (OSError, ValueError):
        return {"error": "Auswahllisten konnten nicht geladen werden."}


def update_record(section, vehicle, entry, action, values):
    try:
        if section not in ("costnote", "reminder") or action not in ("save", "delete", "complete"):
            raise ValueError()
        path = f"/vehicle/{int(vehicle)}/{section}"
        if entry:
            path += f"/{int(entry)}"
        if action != "save":
            if not entry or (action == "complete" and section != "reminder"):
                raise ValueError()
            result = request_api(path + "." + action)
        else:
            params = {"note": values.get("note", "").strip()}
            if not entry:
                params["clientid"] = values["clientid"]
            if section == "costnote":
                params.update(date=date.fromisoformat(values["date"]).strftime("%d.%m.%Y"),
                              costtype=int(values["costtype"]), currencyid=int(values["currencyid"]))
                if values.get("price", "").strip():
                    price = Decimal(values["price"].strip().replace(",", "."))
                    if not price.is_finite() or abs(price) > 10_000_000:
                        raise ValueError()
                    params["price"] = price
                if values.get("odometer", "").strip():
                    params["odometer"] = int(values["odometer"])
                params["repeatinterval"] = int(values.get("repeatinterval") or 0)
            else:
                nextdate = values.get("nextdate", "").strip()
                next_odometer = int(values.get("next_odometer") or 0)
                if not nextdate and next_odometer <= 0:
                    return {"error": "Bitte ein Fälligkeitsdatum oder einen Kilometerstand eingeben."}
                params.update(nextdate=date.fromisoformat(nextdate).strftime("%d.%m.%Y") if nextdate else "",
                              next_odometer=next_odometer)
                for key in ("interval_months", "odo_interval", "mail_notification"):
                    params[key] = int(values.get(key) or 0)
                params["days_before"] = int(values.get("days_before") or 1) if nextdate else 0
            result = request_api(path + ".json?" + urlencode(params))
        if isinstance(result, dict) and (result.get("errors") == 0 or
                                       (action == "save" and not entry and result.get("id") and not result.get("errors"))):
            return {"ok": True}
        return {"error": "Spritmonitor hat die Änderung abgelehnt."}
    except (ValueError, KeyError, TypeError, InvalidOperation) as error:
        if str(error).startswith("Spritmonitor meldet HTTP"):
            return {"error": str(error)}
        return {"error": "Bitte Eingaben prüfen. Das Datumsformat ist JJJJ-MM-TT."}
    except OSError:
        return {"error": "Spritmonitor hat die Änderung nicht bestätigt. Bitte Liste aktualisieren."}


def statistics(vehicle, start, end):
    try:
        query = ""
        if start or end:
            first, last = date.fromisoformat(start), date.fromisoformat(end)
            if first > last:
                raise ValueError("Das Startdatum liegt nach dem Enddatum.")
            query = "?" + urlencode({"sdate": first.strftime("%d.%m.%Y"), "edate": last.strftime("%d.%m.%Y")})
        base = f"/vehicle/{int(vehicle)}"
        months = request_api(base + "/monthlyconsumption.json")
        costs = request_api(base + "/expensesandrefundsdistribution.json" + query)
        distance = request_api(base + "/drivendistancebetweendates.json" + query)
        tanks = [dict(name=tank.get("name", "Tank"),
                      groups=request_api(base + f'/tank/{int(tank["id"])}/details.json' + query))
                 for tank in request_api(base + "/tanks.json")]
        details = next((row for row in request_api("/vehicles.json") if int(row["id"]) == int(vehicle)), {})
        return {"months": months, "costs": costs, "distance": distance["distance"], "tanks": tanks,
                "distanceUnit": details.get("tripunit") or "", "consumptionUnit": details.get("consumptionunit") or ""}
    except (OSError, ValueError, KeyError, TypeError) as error:
        return {"error": str(error) or "Statistik konnte nicht geladen werden."}


ATTACHMENT_TYPES = {".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".png": "image/png", ".pdf": "application/pdf"}


def attachment(action, vehicle, kind, entry, attachment_id=0, filename="", upload_name=""):
    try:
        if action == "quota":
            return {"quota": request_api("/attachmentquota.json")}
        if action == "upload" and kind in ("fueling", "costnote"):
            source = Path(unquote(urlsplit(filename).path) if filename.startswith("file:") else filename)
            content_type = ATTACHMENT_TYPES.get(source.suffix.lower())
            if not content_type or not source.is_file() or source.stat().st_size > 2_000_000:
                return {"error": "Bitte JPG, PNG oder PDF bis 2 MB auswählen."}
            with source.open("rb") as file:
                data = file.read(2_000_001)
            if len(data) > 2_000_000:
                return {"error": "Die Datei ist größer als 2 MB."}
            boundary = uuid4().hex
            name = re.sub(r'[\x00-\x1f"\\/]', "_", upload_name or source.name)
            header = (f'--{boundary}\r\nContent-Disposition: form-data; name="attachments[]"; filename="{name}"\r\n'
                      f'Content-Type: {content_type}\r\n\r\n').encode()
            result = request_api(f"/vehicle/{int(vehicle)}/{kind}/{int(entry)}/attachment.json",
                                 header + data + f"\r\n--{boundary}--\r\n".encode(),
                                 "multipart/form-data; boundary=" + boundary)
            if result.get("status") == "ok" and result.get("id"):
                return {"ok": True, "item": {"id": result["id"], "filename": name}}
        if action == "download":
            content_type, data = request_api(f"/attachment/{int(attachment_id)}", download=True)
            extension = {"image/jpeg": ".jpg", "image/png": ".png", "application/pdf": ".pdf"}.get(content_type)
            if extension and len(data) <= 2_000_000:
                folder = Path.home() / "Downloads"
                folder.mkdir(exist_ok=True)
                name = re.sub(r"[^\w.-]", "_", Path(filename).stem)[:80] or "Beleg"
                with tempfile.NamedTemporaryFile(dir=folder, prefix=name + "-", suffix=extension, delete=False) as file:
                    file.write(data)
                return {"ok": True, "filename": Path(file.name).name}
        if action == "delete":
            result = request_api(f"/attachment/{int(attachment_id)}.delete")
            if result.get("errors") == 0:
                return {"ok": True}
        return {"error": "Spritmonitor hat die Anhangsaktion abgelehnt."}
    except (TimeoutError, URLError) as error:
        if action == "upload" and (isinstance(error, TimeoutError) or isinstance(error.reason, TimeoutError)):
            return {"error": "Zeitüberschreitung beim Upload. Prüfe die Anhänge vor einem erneuten Versuch."}
        return {"error": "Verbindung zu Spritmonitor fehlgeschlagen."}
    except (OSError, ValueError, TypeError, AttributeError) as error:
        return {"error": str(error) or "Anhang konnte nicht verarbeitet werden."}


def new_client_id():
    return uuid4().hex


def receipt_capture_path():
    try:
        folder = Path(tempfile.mkdtemp(prefix="sailfuel-receipt-"))
        return {"path": str(folder / "Kassenbeleg.jpg")}
    except OSError:
        return {"error": "Temporärer Fotoordner konnte nicht erstellt werden."}


def clear_receipt(path):
    source = Path(path)
    if (source.name == "Kassenbeleg.jpg" and source.parent.name.startswith("sailfuel-receipt-")
            and source.parent.parent == Path(tempfile.gettempdir())):
        for name in ("Kassenbeleg.jpg", "Kassenbeleg-komprimiert.jpg"):
            (source.parent / name).unlink(missing_ok=True)
        source.parent.rmdir()


def upload_receipt(vehicle, kind, entry, path, edits=None):
    import subprocess

    source = Path(path)
    if not source.is_file():
        return {"error": "Kassenbelegfoto wurde nicht gefunden."}
    filters = []
    if edits:
        try:
            turns = int(edits["turns"])
            left, top, right, bottom = (float(edits[key]) for key in ("left", "top", "right", "bottom"))
            if not (0 <= turns < 4 and 0 <= left < right <= 1 and 0 <= top < bottom <= 1
                    and right - left >= 0.14 and bottom - top >= 0.14):
                raise ValueError()
        except (KeyError, ValueError, TypeError, OverflowError):
            return {"error": "Das Kassenbelegfoto konnte nicht komprimiert werden."}
        filters.extend(["transpose=clock"] * turns)
        if (left, top, right, bottom) != (0, 0, 1, 1):
            filters.append(f"crop=iw*{right-left}:ih*{bottom-top}:iw*{left}:ih*{top}")
    output = source.with_name("Kassenbeleg-komprimiert.jpg")
    for size, quality in ((2000, 5), (1800, 7), (1600, 8), (1400, 10), (1000, 12)):
        try:
            scale = f"scale=w='min({size},iw)':h='min({size},ih)':force_original_aspect_ratio=decrease"
            subprocess.run(
                ["/usr/bin/ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-i", str(source),
                 "-map_metadata", "-1", "-vf", ",".join(filters + [scale]),
                 "-frames:v", "1", "-c:v", "mjpeg", "-q:v", str(quality), "-threads", "1", str(output)],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True, timeout=20)
            if 0 < output.stat().st_size < 600_000:
                name = str(edits.get("filename") or "Kassenbeleg.jpg") if edits else "Kassenbeleg.jpg"
                stem = re.sub(r"\.(?:jpe?g)$", "", name.strip(), flags=re.IGNORECASE).strip()[:120]
                return attachment("upload", vehicle, kind, entry, 0, str(output), (stem or "Receipt") + ".jpg")
        except (OSError, subprocess.SubprocessError):
            return {"error": "Das Kassenbelegfoto konnte nicht komprimiert werden."}
    return {"error": "Das Kassenbelegfoto konnte nicht auf die Uploadgröße verkleinert werden."}

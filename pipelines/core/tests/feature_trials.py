"""Ten releases against a loopback Management API test double. Python 3, pwsh 7.
No network target parameter, DW installation, credentials, or site data.
Run in Azure as well as locally. The test double records actual HTTP calls.
"""
import io
import json
import os
import subprocess
import sys
import tempfile
import threading
import zipfile
from email import policy
from email.parser import BytesParser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

core = Path(__file__).resolve().parents[1]
files = {"Templates/Pickup.cshtml": b"Pickup", "Images/branch.jpg": b"local"}
records = {"Paragraph": {"hours": {"heading": "Local Saturday hours", "tip": ""}},
           "Schedule": {"stock": {"lastRun": "11:35"}}, "Label": {"local": {"nl": "Winkel"}}}
calls = []
fail_table = None
package = {}
release = ""


class Target(BaseHTTPRequestHandler):
    serializer = "1.1.0-beta"
    posts = 0

    def log_message(self, *args):
        pass

    def answer(self, data, code=200):
        body = json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path.startswith("/Admin/Api/DirectoryAll?"):
            return self.answer({"model":{"directories":[{"name":f"Truvio.Commerce.Serializer.{self.serializer}"}]}})
        if self.path.endswith("/SerializerSettings"):
            return self.answer({"model": {"needsSetup": False}})
        self.answer({}, 404)

    def do_POST(self):
        global fail_table
        Target.posts += 1
        uri = urlsplit(self.path)
        raw = self.rfile.read(int(self.headers["Content-Length"]))
        if uri.path.endswith("/Upload"):
            header = "Content-Type: " + self.headers["Content-Type"] + "\r\n\r\n"
            parts = list(BytesParser(policy=policy.default).parsebytes(header.encode()+raw).iter_parts())
            folder = next(p.get_content() for p in parts if p.get_param("name", header="content-disposition") == "path")
            names = []
            for part in parts:
                if part.get_filename():
                    name = part.get_filename()
                    files[(folder.strip("/")+"/"+name).lstrip("/")] = part.get_payload(decode=True)
                    names.append(name)
            return self.answer({"model": names})
        body = json.loads(raw)
        if uri.path.endswith("/PackageUnzip"):
            with zipfile.ZipFile(io.BytesIO(files[body["FilePath"].removeprefix("/Files/")])) as z:
                package.clear()
                package.update({p: json.loads(z.read(p)) for p in z.namelist() if not p.endswith("/")})
            return self.answer({"status": "ok"})
        if uri.path.endswith("/Deserialize"):
            scope = body.get("Scope", {})
            if scope:
                assert json.loads(parse_qs(uri.query)["scope"][0]) == scope
            for unit in package["merge-manifest.json"]["entries"]:
                table = unit["table"]
                if scope and table != scope["table"]:
                    continue
                if body.get("IsDryRun"):
                    if table == fail_table:
                        fail_table = None
                        return self.answer({"status": "failed", "message": "1 failed during preflight"}, 409)
                    continue
                calls.append([release, table])
                # Deliberately non-idempotent request log. This small model fills empty
                # fields only. It does not implement DW's content or SQL providers.
                for name in unit["files"]:
                    doc = package[name]
                    row = records.setdefault(table, {}).setdefault(Path(name).stem, {})
                    for k, v in doc.items():
                        if not row.get(k):
                            row[k] = v
            return self.answer({"status": "ok", "message": "0 failed"})
        self.answer({}, 404)


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(data if isinstance(data, str) else json.dumps(data), encoding="utf8")


def run(out):
    global release, fail_table
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp, ThreadingHTTPServer(("127.0.0.1", 0), Target) as site:
        threading.Thread(target=site.serve_forever, daemon=True).start()
        url = "http://127.0.0.1:" + str(site.server_port)
        dist = Path(tmp)
        solution = dist / "solution"
        journal = dist / "journal.json"
        write(dist/"editions/trial.json", {"name":"trial","from":"base@1.0.0"})
        write(dist/"layers/base/layer.json", {"name":"base","version":"1.0.0","kind":"base"})
        write(dist/"layers/INDEX.json", {"gateProven":{"apps":[],"editions":{}}})
        write(dist/"layers/base/base.contract.json", {"compat":{"dw":{"min":"10.30.0"},"apps":[]},
            "deliveryTarget":{"hostFiles":{"swiftRelease":{},"globalSettings":{"required":[]}}},
            "sampleData":{"guaranteedRows":{}}})
        env = dict(os.environ, DW_API_KEY="loopback-placeholder", TRIAL_URL=url, TRIAL_JOURNAL=str(journal),
                   TRIAL_MODULE=str(core/"DeployCore.psm1"))
        subprocess.run(["pwsh","-NoProfile","-Command",
                        "Import-Module $env:TRIAL_MODULE -DisableNameChecking; Initialize-MergeJournal $env:TRIAL_JOURNAL $env:TRIAL_URL"],
                       env=env, check=True)
        changes = [
          ("Templates/Pickup.cshtml", "<strong>Ready in two hours</strong>"),
          ("System/Items/ItemType_Locker.xml", '<items><item name="Locker"><field name="Door"/></item></items>'),
          ("System/Items/ItemType_Locker.xml", '<items><item name="Locker"><field name="Door" maxlength="60"/></item></items>'),
          ("Settings/branch.json", '{"cutoff":16}'),
          ("Templates/Hours.cshtml", "<small>@Model.Tip</small>"),
          ("Scripts/locker.js", "export const canCollect = (n) => n > 0;"),
          ("Integration/Jobs/pickup.xml", '<job name="Pickup" enabled="false"/>'),
          ("Translations/locker.xml", '<label lang="nl">Afhaalkluis</label>'),
          (None, None),
          ("Templates/Pickup.cshtml", "<strong>Collect at the locker</strong>")]
        rows = {"Label":{"pickup":{"en":"Pickup"}}}
        results = []
        for n, (path, payload) in enumerate(changes, 1):
            release = f"pickup-{n:02}"
            if path:
                write(solution/"files"/path, payload)
            if n == 2:
                write(solution/"files/Templates/Locker.cshtml", "<p>@Model.Door</p>")
            if n == 5:
                rows["Paragraph"] = {"hours":{"heading":"Standard hours","tip":"Bring your code"}}
            if n == 7:
                rows["Schedule"] = {"pickup":{"enabled":"false"}}
            if n == 8:
                rows["Label"]["locker"] = {"nl":"Afhaalkluis"}
            if n == 9:
                (solution/"files/Templates/Hours.cshtml").unlink()
                del rows["Label"]["pickup"]
            if n == 10:
                rows["Label"]["locker"]["nl"] = "Kluis"
                rows["Label"]["returns"] = {"en":"Return"}
                write(solution/"files/Settings/branch.json", '{"cutoff":17}')
                write(solution/"files/Scripts/locker.js", "export const canCollect = (n) => n >= 2;")
                fail_table = "Paragraph"
            unit = solution/"serializer/merge.pickup"
            entries = []
            for table, docs in rows.items():
                paths = []
                for name, data in docs.items():
                    rel = f"_sql/{table}/{name}.yml"
                    write(unit/rel, data)
                    paths.append(rel)
                entries.append({"providerType":"SqlTable","table":table,"entryId":f"sql/{table}","files":paths})
            if n == 9:
                (unit/"_sql/Label/pickup.yml").unlink()
            write(unit/"merge-manifest.json", {"schemaVersion":2,"mode":"merge","complete":True,"entries":entries})
            work = out/release
            def deploy(attempt, expected=0):
                args = ["pwsh","-NoProfile","-File",str(core/"Deploy-Edition.ps1"),"-Edition","trial",
                        "-HostUrl",url,"-SolutionRoot",str(solution),"-DistributionRoot",tmp,
                        "-Stage","plan,changes,layerfiles,content","-Review","off","-HostFiles","none",
                        "-MergeJournal",str(journal),"-ReleaseId",release,"-WorkDir",str(work),"-RunName",attempt]
                result = subprocess.run(args, env=env)
                assert result.returncode == expected, (release, attempt, result.returncode)
            if n == 10:
                deploy("interrupted", 1)
                assert [t for r,t in calls if r==release] == ["Label"]
                deploy("retry")
            else:
                deploy("apply")
            if n == 5:
                assert records["Paragraph"]["hours"]["heading"] == "Local Saturday hours"
            if n in (5,10):
                records["Paragraph"]["hours"]["heading"] = "Edited after delivery"
                deploy("rerun")
            expected_files = {p.relative_to(solution/"files").as_posix():p.read_bytes()
                              for p in (solution/"files").rglob("*") if p.is_file()}
            assert all(files.get(k)==v for k,v in expected_files.items())
            assert files["Images/branch.jpg"] == b"local"
            assert records["Schedule"]["stock"] == {"lastRun":"11:35"}
            assert records["Label"]["local"] == {"nl":"Winkel"}
            if n >= 5:
                assert records["Paragraph"]["hours"] == {"heading":"Edited after delivery","tip":"Bring your code"}
            if n >= 7:
                assert records["Schedule"]["pickup"]["enabled"] == "false"
            if n >= 9:
                assert "Templates/Hours.cshtml" in files and records["Label"]["pickup"]["en"]=="Pickup"
            if n == 10:
                assert records["Label"]["returns"]["en"]=="Return" and records["Label"]["locker"]["nl"]=="Afhaalkluis"
            sent = [t for r,t in calls if r==release]
            assert sent == list(rows), (sent, list(rows))
            results.append({"release":release,"verifiedFiles":len(expected_files),"mergeRequests":sent,
                            "records":json.loads(json.dumps(records))})
            write(out/"observations.json",results)
            print(f"{release} passed: {sent}", flush=True)
        # Regression for #226. A linked tree is only one unit, but older
        # Serializers can overwrite the editor's title and heading. Even when
        # review is off, reject it before the first POST (including Upload).
        Target.serializer = "1.0.8-beta"
        posts = Target.posts
        entries.append({"providerType":"Content","areaId":1,"entryId":"content/area-1","files":[]})
        write(unit/"merge-manifest.json", {"schemaVersion":2,"mode":"merge","complete":True,"entries":entries})
        contract = dist/"layers/base/base.contract.json"
        metadata = json.loads(contract.read_text())
        metadata["compat"]["apps"] = [{"id":"Truvio.Commerce.Serializer","required":True,"min":Target.serializer}]
        write(contract,metadata)
        for stage, reason in [("content","require a verified Serializer"),("apps","must pin Serializer")]:
            work = out/f"refused-{stage}"
            result = subprocess.run(["pwsh","-NoProfile","-File",str(core/"Deploy-Edition.ps1"),"-Edition","trial",
                                     "-HostUrl",url,"-SolutionRoot",str(solution),"-DistributionRoot",tmp,
                                     "-Stage",stage,"-Review","off","-HostFiles","none","-MergeJournal",str(journal),
                                     "-ReleaseId","refuse-legacy","-WorkDir",str(work)], env=env)
            assert result.returncode == 1 and reason in (work/"deploy-report.json").read_text(encoding="utf8")
            assert Target.posts == posts
        print("Legacy Serializer blocked before staging with review off", flush=True)
        site.shutdown()


if __name__ == "__main__":
    run(Path(sys.argv[1]).resolve())

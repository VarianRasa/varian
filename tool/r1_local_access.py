"""Run against local Supabase only. Never supply remote keys."""

import base64
import json
import secrets
import shutil
import subprocess
from urllib.parse import urlencode
from http.client import HTTPConnection
from contextlib import ExitStack


def local_api():
    if not __debug__:
        raise RuntimeError("Assertions required")
    status = json.loads(
        subprocess.check_output(
            [shutil.which("supabase") or "supabase", "status", "-o", "json"],
            stderr=subprocess.DEVNULL,
        )
    )
    if status["API_URL"] != "http://127.0.0.1:54331":
        raise RuntimeError("Expected local Supabase on port 54331")
    admin = status["SERVICE_ROLE_KEY"]
    anon = status["ANON_KEY"]

    def call(method, path, data=None, key=admin, status=(200, 201, 204), *, returning=False):
        headers = {"apikey": admin if key == admin else anon, "Authorization": "Bearer " + key}
        if returning:
            headers["Prefer"] = "return=representation"
        if isinstance(data, bytes):
            headers["Content-Type"] = "image/png"
        elif data is not None:
            headers["Content-Type"] = "application/json"
            data = json.dumps(data).encode()
        conn = HTTPConnection("127.0.0.1", 54331, timeout=12)
        try:
            conn.request(method, path, data, headers)
            resp = conn.getresponse()
            body = resp.read()
        finally:
            conn.close()
        if resp.status not in status:
            raise RuntimeError(method, path.split("?")[0], resp.status)
        if resp.status >= 400:
            return None
        if body and body[:4] != b"\x89PNG":
            return json.loads(body)
        return body

    return status, call


def main():
    status, call = local_api()
    anon = status["ANON_KEY"]
    p = "r1-" + secrets.token_hex(10)
    users = []
    tokens = []
    assets = []
    pr = "/rest/v1/projects"
    members = "/rest/v1/workspace_members"
    bucket = "/storage/v1/object/assets"
    png = base64.b64decode(
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
    )
    with ExitStack() as cleanup:
        for n in range(4):
            cred = dict(email=f"{p}-{n}@example.com", password=secrets.token_urlsafe(22))
            users.append(
                call("POST", "/auth/v1/admin/users", dict(**cred, email_confirm=True))["id"]
            )
            cleanup.callback(call, "DELETE", "/auth/v1/admin/users/" + users[-1])
            tokens.append(
                call("POST", "/auth/v1/token?grant_type=password", cred, anon)["access_token"]
            )
        call("POST", pr, dict(id=p, owner_id=users[0]))
        cleanup.callback(call, "DELETE", pr + "?id=eq." + p)
        cleanup.callback(call, "DELETE", bucket, {"prefixes": assets})
        for n, role in [(1, "editor"), (2, "viewer")]:
            call("POST", members, dict(project_id=p, user_id=users[n], role=role))
        # Two independently authenticated clients read the same revision.
        table = "/rest/v1/canvas_snapshots"
        row = table + "?project_id=eq." + p
        initial = {"projectId": p, "nodes": [{"id": "title", "text": "R1"}]}
        call(
            "POST",
            table,
            dict(project_id=p, user_id=users[0], document_data=initial, revision=0),
            tokens[0],
        )

        def read(token):
            (snapshot,) = call("GET", row, None, token)
            return snapshot

        def save(token, base, doc):
            query = urlencode(
                dict(revision="eq." + str(base["revision"]), updated_at="eq." + base["updated_at"])
            )
            return call(
                "PATCH",
                row + "&" + query,
                dict(revision=base["revision"] + 1, document_data=doc),
                token,
                returning=True,
            )

        a, b = tokens[:2]
        first, second = read(a), read(b)
        assert first == second
        left = {**initial, "nodes": initial["nodes"] + [{"id": "left", "text": "Owner"}]}
        right = {**initial, "nodes": initial["nodes"] + [{"id": "right", "text": "Editor"}]}
        assert len(save(a, first, left)) == 1
        assert save(b, second, right) == []
        latest = read(b)
        assert latest["document_data"] == left
        # Simulate explicit review of non-overlapping edits, never blind retry.
        combined = {**left, "nodes": left["nodes"] + right["nodes"][1:]}
        assert len(save(b, latest, combined)) == 1
        for token in (a, b):
            result = read(token)
            assert result["revision"] == 2 and result["document_data"] == combined
        print("Concurrent snapshots and reviewed recovery OK")

        # Terminate a real Storage request before the declared body is complete.
        assets.append(p + "/interrupted.png")
        target = bucket + "/" + assets[-1]
        conn = HTTPConnection("127.0.0.1", 54331, timeout=12)
        try:
            conn.request(
                "POST",
                target,
                png[: len(png) // 2],
                {
                    "apikey": anon,
                    "Authorization": "Bearer " + a,
                    "Content-Type": "image/png",
                    "Content-Length": str(len(png)),
                },
            )
        finally:
            conn.close()
        call("GET", target, None, a, (400, 404))
        call("POST", target, png, a)
        assert call("GET", target, None, b) == png
        print("Interrupted upload and byte-identical retry OK")
        for label, t, read, edit in [
            ("owner", tokens[0], True, True),
            ("editor", tokens[1], True, True),
            ("viewer", tokens[2], True, False),
            ("outsider", tokens[3], False, False),
            ("guest", anon, False, False),
            ("revoked", tokens[1], False, False),
        ]:
            if label == "revoked":
                call("DELETE", members + "?project_id=eq." + p + "&user_id=eq." + users[1])
            allowed_status = (200, 401, 403) if label == "guest" else (200,)
            for action, expected in [("read", read), ("edit", edit)]:
                result = call(
                    "POST",
                    "/rest/v1/rpc/can_" + action + "_project",
                    {"p_project_id": p},
                    t,
                    allowed_status,
                )
                assert result is expected or (label == "guest" and result is None), (label, action)
            projects = call(
                "GET",
                pr + "?id=eq." + p + "&select=id",
                None,
                t,
                allowed_status,
            )
            assert bool(projects) == read
            assets.append(p + "/" + label + ".png")
            call("POST", bucket + "/" + assets[-1], png, t, (200, 201) if edit else (400, 401, 403))
            got = call(
                "GET", bucket + "/" + assets[0], None, t, (200,) if read else (400, 401, 403, 404)
            )
            assert got == (png if read else None), label
            print(label, "OK")
        assert sorted(
            x["name"] for x in call("POST", "/storage/v1/object/list/assets", {"prefix": p + "/"})
        ) == ["editor.png", "interrupted.png", "owner.png"]


if __name__ == "__main__":
    main()

"""Local integration checks. Run only against a disposable HeartLake database."""
from concurrent.futures import ThreadPoolExecutor
import argparse
import secrets
import uuid

import requests


def check(port):
    def call(path, session=None, data=None, files=None, expected=200):
        headers = {"Authorization": "Bearer " + session["token"]} if session else {}
        r = requests.request("POST" if files or data else "GET",
                             f"http://127.0.0.1:{port}/api/{path}", headers=headers,
                             json=data, files=files, timeout=12)
        assert r.status_code == expected, (path, r.status_code, r.json().get("message"))
        return r.json().get("data")

    def binding():
        return {"device_id": str(uuid.uuid4()), "device_secret": secrets.token_hex(32)}

    device = binding()
    with ThreadPoolExecutor(4) as pool:
        sessions = list(pool.map(lambda _: call("auth/anonymous", data=device), range(4)))
    assert len({u["user_id"] for u in sessions}) == 1
    assert sum(bool(u.get("recovery_key")) for u in sessions) == 1
    a, b = sessions[0], call("auth/anonymous", data=binding())
    print("Concurrent device login OK")

    def peers():
        return [f["friend_id"] for f in call("friends", a)["items"]]

    stone = call("stones", a, {"content": "今天湖面很安静", "stone_type": "medium"})
    assert call("vip/status", a)["is_vip"] is False
    ripple_path = "stones/" + stone["stone_id"] + "/ripples"
    with ThreadPoolExecutor(8) as pool:
        ripples = list(pool.map(lambda _: call(ripple_path, b, {"source": "test"}), range(8)))
    assert len({r["ripple_id"] for r in ripples}) == 1
    assert sum(not r.get("already_rippled", False) for r in ripples) == 1
    assert all(r["ripple_count"] == 1 for r in ripples)
    inbox = call("notifications", a)
    assert "unread_count" not in inbox
    notices = inbox["items"]
    assert all("is_read" not in n for n in notices)
    assert call("guardian/stats", b)["resonance_points"] == 2
    assert len([n for n in notices if n["type"] == "ripple"]) == 1
    print("First post and concurrent ripple delivery OK")
    path = "stones/" + stone["stone_id"] + "/boats"
    call(path, b, {"content": "一起看看晚霞吧"})
    assert call(path, a)["items"]
    assert b["user_id"] not in peers()
    chat = "friends/" + b["user_id"] + "/messages"
    msg = {"client_message_id": str(uuid.uuid4()), "content": "你好"}
    with ThreadPoolExecutor(4) as pool:
        replies = list(pool.map(lambda _: call(chat, a, msg), range(4)))
    assert len({m["message_id"] for m in replies}) == 1
    notices = call("notifications", b)["items"]
    private = [n for n in notices if n["type"] == "message"]
    assert len(private) == 1 and private[0]["related_id"] == a["user_id"]
    assert private[0]["created_at"] and not private[0]["created_at"].startswith("1970")
    assert msg["content"] not in private[0]["content"]
    history = call(chat, a)["items"]
    assert len(history) == 1 and history[0]["message_id"] == replies[0]["message_id"]
    call(chat, a, dict(msg, content="不同内容"), expected=409)
    assert b["user_id"] in peers()
    print("Friend gate, concurrent retries and history OK")

    call("media/upload", a, files={"file": ("bad.png", b"invalid")}, expected=400)
    media = []
    for name, kind, sample in [("a.png", "image", b"\x89PNG\r\n\x1a\n"),
                               ("a.m4a", "audio", b"\0\0\0\x18ftypM4A "),
                               ("a.mp4", "video", b"\0\0\0\x18ftypisom")]:
        upload = call("media/upload", a, files={"file": (name, sample)})
        media.append(upload["media_id"])
        download = requests.get(upload["url"], timeout=5)
        assert download.status_code == 200 and download.content == sample
        part = requests.get(upload["url"], headers={"Range": "bytes=1-3"}, timeout=5)
        assert part.status_code == 206 and part.content == sample[1:4]
        assert requests.get(upload["url"], headers={"Range": "bytes=99-"}, timeout=5).status_code == 416
        attachment = {"media_id": media[-1], "client_message_id": str(uuid.uuid4())}
        saved = call(chat, a, attachment)
        assert saved["message_type"] == kind and saved["media_url"] == upload["path"]
        call("friends/" + a["user_id"] + "/messages", b, attachment, expected=400)
    assert [m["media_id"] for m in call(chat, a)["items"][1:]] == media
    post = {"content": "湖面与晚霞", "media_ids": media}
    call("stones", b, post, expected=400)
    published = call("stones", a, post)
    assert published["media_ids"] == media
    assert call("stones/" + published["stone_id"], a)["media_ids"] == media
    assert any(s["stone_id"] == published["stone_id"] and s["media_ids"] == media
               for s in call("lake/stones", a)["items"])
    print("Media ownership and message round trip OK")
    history = call(chat, a)["items"]
    for page, expected in [(1, history[2:]), (2, history[:2]), (3, [])]:
        batch = call(f"{chat}?page={page}&page_size=2", a)
        assert batch["total"] == 4
        assert [m["message_id"] for m in batch["items"]] == [m["message_id"] for m in expected]
    call("account/delete-permanent", b, {"confirmation": "DELETE"})
    remaining = call("stones/" + stone["stone_id"], a)
    assert remaining["ripple_count"] == remaining["boat_count"] == 0
    print("History pagination and counters after account deletion OK")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8080)
    check(parser.parse_args().port)

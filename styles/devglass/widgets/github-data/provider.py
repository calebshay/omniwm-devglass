#!/usr/bin/env python3
"""OmniWM provider: GitHub pull-request data for any widget (bar, island, ...).

One GraphQL call every `interval` seconds through the gh CLI (its keyring login; no token lives in this config) runs
every query at once. Queries come from github-data.toml in the OmniWM config folder (an array of [[queries]]; see
that file). It is re-read on every poll and whenever it changes, so edits apply within seconds with no restart and
no change to this widget's approval hash. Results go out as shell vars (`omniwmctl shell set`), which any widget reads
from `ctx.data.vars`:

  github_meta        {"ts": epoch, "queries": [{"key", "title"}, ...], "err": message or absent}
  github_q_<key>     {"key", "title", "total", "ts", "items": [...]}  one per query; key is a slug of the title
                     item: t title, r owner/repo, n number, d draft (only when true), u updated (epoch),
                           ci CI rollup state, rv review decision, a author, ad/de lines added/deleted,
                           ap approvals (omitted when 0), cr changes requested (only when true),
                           ck one character per check: s passed, f failed, p pending, n skipped,
                           x id of the github_ck_<id> detail var
  github_ck_<id>     {"g": [[app, [[check name, state], ...]], ...], "m": checks left out}  details of one pull
                     request's checks; <id> is the item's `x`. States: s passed, f failed, p pending, n skipped.
  github_alerts      {"seq", "rev", "fail", "items": [events]}  events for the island's github-alerts widget, built
                     from queries with `alerts` set: a PR newly appears in a "review" query, or a PR in a "ci"
                     query turns failing.

A shell var holds at most 4096 bytes, so each github_q_<key> keeps as many items as fit and reports the full `total`.
Event history and the PR baseline persist in ~/Library/Caches/omniwm-github/state.json so a restart does not
re-announce things. Protocol with OmniWM is JSON Lines on stdin/stdout; we only exit when stdin closes.

Between the slow GraphQL polls, a cheap conditional request to the notifications API (`/notifications?per_page=1`, sent
with If-None-Match) watches for activity: an unchanged answer is a free 304, and a new ETag (a review request, CI
activity, a comment...) brings the next GraphQL poll forward. GitHub asks for at least X-Poll-Interval (60s) between checks.
"""
import calendar
import hashlib
import json
import os
import re
import select
import shutil
import subprocess
import sys
import time

try:
    import tomllib
except ImportError:  # Python < 3.11 (the stock macOS python3 is 3.9): fall back to the built-in queries
    tomllib = None


def find_tool(name, extra=()):
    """PATH first, then the usual install spots; None when the tool is not installed."""
    found = shutil.which(name)
    if found:
        return found
    for folder in ("/opt/homebrew/bin", "/usr/local/bin", os.path.expanduser("~/.local/bin"), *extra):
        path = os.path.join(folder, name)
        if os.path.isfile(path) and os.access(path, os.X_OK):
            return path
    return None


OMNIWMCTL = find_tool("omniwmctl", ("/Applications/OmniWM.app/Contents/MacOS", os.path.expanduser("~/Applications/OmniWM.app/Contents/MacOS"))) or "omniwmctl"
GH = find_tool("gh")  # None when the GitHub CLI is not installed
CACHE = os.path.expanduser("~/Library/Caches/omniwm-github")
STATE_FILE = os.path.join(CACHE, "state.json")
LEGACY_STATE_FILE = os.path.expanduser("~/Library/Caches/omniwm-island/state.json")  # island-data used to own pr state
CONFIG = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "github-data.toml"))
POLL = 120.0
NOTIFY_EVERY = 60.0  # floor; the server's X-Poll-Interval raises it
EARLY_GAP = 15.0  # never start an early poll closer than this to the previous one
MIN_POLL = 30.0
MAX_QUERIES = 10
MAX_EVENTS = 8
TITLE_MAX = 70
VAR_MAX = 4000  # bytes; OmniWM rejects shell var values over 4096
FAIL = ("FAILURE", "ERROR")
PER_PAGE = 20  # more than fit in a 4 KB var anyway; keeps the response (and its check details) small
MAX_CHECKS = 16  # check dots kept per pull request
DETAIL_CHECKS = 50  # checks fetched per pull request for the detail list
NAME_MAX = 48
ALERT_KINDS = ("review", "ci")
STATE_QUALIFIER = re.compile(r"^(state:|-?is:(open|closed|merged)$)")

# Used when github-data.toml does not exist.
DEFAULT_QUERIES = [
    {"title": "Review requested", "search": "review-requested:@me draft:false", "alerts": ["review", "ci"]},
    {"title": "Authored by me", "search": "author:@me draft:false", "alerts": ["ci"]},
    {"title": "Assigned to me", "search": "assignee:@me draft:false", "alerts": []},
]

NODE = ("... on PullRequest{number title isDraft updatedAt reviewDecision additions deletions author{login} "
        "repository{nameWithOwner} latestOpinionatedReviews(first:30){nodes{state}} "
        "commits(last:1){nodes{commit{statusCheckRollup{state contexts(first:%d){nodes{... on CheckRun{name status conclusion "
        "checkSuite{app{name}}} ... on StatusContext{context state}}}}}}}}" % DETAIL_CHECKS)

state = {"init": False, "seen": {}, "seq": 0, "events": [], "cks": []}
published = {}


def log(*parts):
    print(*parts, file=sys.stderr, flush=True)


def load_state():
    for path in (STATE_FILE, LEGACY_STATE_FILE):
        try:
            with open(path) as fh:
                saved = json.load(fh)
            saved = saved if path == STATE_FILE else saved.get("pr")
            if isinstance(saved, dict):
                state.update({k: saved[k] for k in state if k in saved})
                return
        except (OSError, ValueError, AttributeError):
            continue
    # No history: start the event counter at the clock so it is always above any sequence a widget remembers.
    state["seq"] = int(time.time())


def save_state():
    try:
        os.makedirs(CACHE, exist_ok=True)
        tmp = STATE_FILE + ".tmp"
        with open(tmp, "w") as fh:
            json.dump(state, fh)
        os.replace(tmp, STATE_FILE)
    except OSError as exc:
        log("could not save state:", exc)


def run(argv, timeout):
    return subprocess.run(argv, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)


def encode(value):
    return json.dumps(value, separators=(",", ":"), ensure_ascii=False)


def publish(key, value):
    """Publish value as JSON; drop trailing items until it fits in a shell var."""
    text = encode(value)
    while len(text.encode()) > VAR_MAX and value.get("items"):
        value["items"].pop()
        text = encode(value)
    if published.get(key) == text:
        return
    try:
        r = run([OMNIWMCTL, "shell", "set", key, text], 10)
        if r.returncode != 0:
            log("shell set", key, "failed:", (r.stderr or r.stdout).strip()[:120])
            return
        published[key] = text
    except Exception as exc:  # noqa: BLE001
        log("shell set failed:", exc)


def parse_time(iso):
    try:
        return calendar.timegm(time.strptime(iso, "%Y-%m-%dT%H:%M:%SZ"))
    except (TypeError, ValueError):
        return None


def slug(title):
    return re.sub(r"[^a-z0-9]+", "_", title.lower()).strip("_") or "query"


def load_config():
    """Returns (queries, interval, error). Queries are dicts with key, title, search, alerts."""
    try:
        if tomllib is None:
            if os.path.exists(CONFIG):
                return None, None, "github-data.toml needs Python 3.11+ (using the built-in queries)"
            raise FileNotFoundError
        with open(CONFIG, "rb") as fh:
            data = tomllib.load(fh)
    except FileNotFoundError:
        raw, interval = DEFAULT_QUERIES, POLL
    except (OSError, tomllib.TOMLDecodeError) as exc:
        return None, None, "github-data.toml: %s" % str(exc)[:120]
    else:
        raw, interval = data.get("queries"), data.get("interval", POLL)
        if not isinstance(raw, list) or not raw:
            return None, None, "github-data.toml: add at least one [[queries]] table"
        if isinstance(interval, bool) or not isinstance(interval, (int, float)):
            return None, None, "github-data.toml: interval must be a number of seconds"
    if len(raw) > MAX_QUERIES:
        return None, None, "github-data.toml: at most %d queries" % MAX_QUERIES
    queries, used = [], set()
    for index, entry in enumerate(raw, start=1):
        where = "github-data.toml query %d" % index
        if not isinstance(entry, dict) or not isinstance(entry.get("title"), str) or not entry["title"].strip():
            return None, None, "%s: needs a title" % where
        if not isinstance(entry.get("search"), str) or not entry["search"].strip():
            return None, None, "%s (%s): needs a search" % (where, entry["title"][:30])
        alerts = entry.get("alerts", [])
        if not isinstance(alerts, list) or any(a not in ALERT_KINDS for a in alerts):
            return None, None, "%s (%s): alerts may contain %s" % (where, entry["title"][:30], " and ".join(ALERT_KINDS))
        key, n = slug(entry["title"]), 2
        while key in used:
            key, n = "%s_%d" % (slug(entry["title"]), n), n + 1
        used.add(key)
        queries.append({"key": key, "title": entry["title"].strip(), "search": entry["search"].strip(), "alerts": alerts})
    return queries, max(MIN_POLL, float(interval)), None


def search_string(search):
    parts = ["is:pr"] + search.split()
    if not any(STATE_QUALIFIER.match(part) for part in parts):
        parts.append("is:open")
    return " ".join(parts) + " sort:updated-desc"


BAD_CONCLUSIONS = ("FAILURE", "TIMED_OUT", "CANCELLED", "ACTION_REQUIRED", "STARTUP_FAILURE")


def check_state(check):
    """s passed, f failed, p pending/running, n skipped or neutral."""
    if "conclusion" in check or "status" in check:  # CheckRun
        if check.get("status") != "COMPLETED":
            return "p"
        conclusion = check.get("conclusion")
        return "f" if conclusion in BAD_CONCLUSIONS else "n" if conclusion in ("NEUTRAL", "SKIPPED") else "s"
    state = check.get("state")  # StatusContext
    return "f" if state in FAIL else "p" if state in ("PENDING", "EXPECTED") else "s"


def check_details(rollup):
    """Returns (dots, groups): one state character per check, and [[app, [[name, state], ...]], ...] for the detail list."""
    dots, groups = [], {}
    for check in ((rollup.get("contexts") or {}).get("nodes") or []):
        if not isinstance(check, dict) or not check:
            continue
        state = check_state(check)
        if "conclusion" in check or "status" in check:
            name = check.get("name") or "check"
            app = (((check.get("checkSuite") or {}).get("app")) or {}).get("name") or "Checks"
        else:
            name, app = check.get("context") or "status", "Commit status"
        dots.append(state)
        groups.setdefault(app, []).append([name[:NAME_MAX], state])
    return "".join(dots)[:MAX_CHECKS], [[app, checks] for app, checks in groups.items()]


def fit_details(groups):
    """Detail payload that fits a shell var: drops trailing passed checks first, then any trailing check."""
    omitted = 0
    payload = {"g": groups}
    while len(encode(payload).encode()) > VAR_MAX:
        victim = None
        for want_passed in (True, False):
            for group in reversed(groups):
                for check in reversed(group[1]):
                    if (check[1] in "sn") == want_passed:
                        victim = (group, check)
                        break
                if victim:
                    break
            if victim:
                break
        if not victim:
            break
        victim[0][1].remove(victim[1])
        omitted += 1
        payload = {"g": [g for g in groups if g[1]], "m": omitted}
    return payload


def fetch(queries):
    """Run every query in one GraphQL call; returns {key: {"total": n, "items": [...]}}."""
    if not GH:
        raise RuntimeError("gh not found - install the GitHub CLI (brew install gh) and run: gh auth login")
    variables = ",".join("$q%d:String!" % i for i in range(len(queries)))
    body = " ".join("s%d:search(query:$q%d,type:ISSUE,first:%d){issueCount nodes{%s}}" % (i, i, PER_PAGE, NODE)
                    for i in range(len(queries)))
    argv = [GH, "api", "graphql", "-f", "query=query(%s){%s}" % (variables, body)]
    for i, query in enumerate(queries):
        argv += ["-f", "q%d=%s" % (i, search_string(query["search"]))]
    r = run(argv, 60)
    text = (r.stderr or r.stdout).strip()
    if r.returncode != 0:
        if "gh auth login" in text:
            raise RuntimeError("gh is not logged in - run: gh auth login")
        raise RuntimeError(text.splitlines()[0][:160] if text else "gh failed")
    payload = json.loads(r.stdout)
    if payload.get("errors"):
        raise RuntimeError(str(payload["errors"][0].get("message", "GraphQL error")).splitlines()[0][:160])
    results = {}
    details = {}
    for i, query in enumerate(queries):
        found = payload["data"]["s%d" % i]
        items = []
        for node in found.get("nodes") or []:
            if not isinstance(node, dict) or "number" not in node:
                continue
            commits = (node.get("commits") or {}).get("nodes") or []
            rollup = ((commits[0].get("commit") or {}).get("statusCheckRollup") or {}) if commits else {}
            reviews = [(r or {}).get("state") for r in ((node.get("latestOpinionatedReviews") or {}).get("nodes") or [])]
            approvals = reviews.count("APPROVED")
            item = {"t": (node.get("title") or "")[:TITLE_MAX], "r": node["repository"]["nameWithOwner"], "n": node["number"],
                    "u": parse_time(node.get("updatedAt")), "ci": rollup.get("state"), "rv": node.get("reviewDecision"),
                    "a": (node.get("author") or {}).get("login"), "ad": node.get("additions"), "de": node.get("deletions"),
                    "ap": approvals or None}
            dots, groups = check_details(rollup)
            item["ck"] = dots or None
            if groups:
                item["x"] = hashlib.md5(("%s#%d" % (item["r"], item["n"])).encode()).hexdigest()[:10]
                details[item["x"]] = groups
            if "CHANGES_REQUESTED" in reviews or node.get("reviewDecision") == "CHANGES_REQUESTED":
                item["cr"] = True
            if node.get("isDraft"):
                item["d"] = True
            items.append({k: v for k, v in item.items() if v is not None})
        results[query["key"]] = {"total": found.get("issueCount", len(items)), "items": items}
    return results, details


def update_alerts(queries, results):
    current = {}
    review_total = 0
    for query in queries:
        if not query["alerts"]:
            continue
        result = results[query["key"]]
        if "review" in query["alerts"]:
            review_total += result["total"]
        for pr in result["items"]:
            entry = current.setdefault("%s#%d" % (pr["r"], pr["n"]), {"pr": pr, "rev": False})
            entry["rev"] = entry["rev"] or "review" in query["alerts"]
    seen = state["seen"]
    events = []
    if state["init"]:
        for key, entry in current.items():
            prev = seen.get(key)
            ci = entry["pr"].get("ci")
            if entry["rev"] and (prev is None or not prev.get("rev")):
                events.append(("review", entry["pr"]))
            elif prev is not None and ci in FAIL and prev.get("ci") not in FAIL:
                events.append(("fail", entry["pr"]))
    for kind, pr in events:
        state["seq"] += 1
        state["events"].insert(0, {"i": state["seq"], "k": kind, "t": pr["t"], "r": pr["r"], "n": pr["n"], "ts": int(time.time())})
    # An event stays listed only while its PR is still open and in an alerting query; merged, closed or reassigned
    # PRs drop out, so the island agrees with the bar. (A failed poll never reaches here, so errors prune nothing.)
    state["events"] = [e for e in state["events"] if "%s#%d" % (e["r"], e["n"]) in current][:MAX_EVENTS]
    state["init"] = True
    state["seen"] = {key: {"ci": e["pr"].get("ci"), "rev": e["rev"]} for key, e in current.items()}
    failing = sum(1 for e in current.values() if e["pr"].get("ci") in FAIL and not e["rev"])
    # The island's expanded list: every PR that currently needs you (review requested, or CI failing), newest event first.
    when = {"%s#%d" % (e["r"], e["n"]): e for e in reversed(state["events"])}
    pending = []
    for key, entry in current.items():
        kind = "review" if entry["rev"] else "fail" if entry["pr"].get("ci") in FAIL else None
        if kind:
            pr, event = entry["pr"], when.get(key)
            pending.append({"i": event["i"] if event else 0, "k": kind, "t": pr["t"], "r": pr["r"], "n": pr["n"],
                            "ts": event["ts"] if event else None})
    pending.sort(key=lambda p: -p["i"])
    save_state()
    publish("github_alerts", {"seq": state["seq"], "rev": review_total, "fail": failing, "items": list(state["events"]),
                              "open": pending[:MAX_EVENTS]})


def unset(key):
    published.pop(key, None)
    try:
        run([OMNIWMCTL, "shell", "unset", key], 10)
    except Exception as exc:  # noqa: BLE001
        log("shell unset failed:", exc)


def publish_details(kept, details):
    """Publish a github_ck_<id> var for every listed pull request, and unset the ones no longer listed."""
    current = set()
    for item in kept:
        key = item.get("x")
        if key and key in details:
            current.add(key)
            publish("github_ck_" + key, fit_details(details[key]))
    for stale in set(state["cks"]) - current:
        unset("github_ck_" + stale)
    state["cks"] = sorted(current)


def poll(queries, config_error):
    """One fetch + publish cycle. A config error keeps the last good queries running and rides along in the meta var."""
    now = int(time.time())
    listing = [{"key": q["key"], "title": q["title"]} for q in queries]
    error = config_error
    try:
        results, details = fetch(queries)
    except Exception as exc:  # noqa: BLE001
        log("github poll failed:", exc)
        # Keep the last good data on screen; the error rides along in the meta var.
        publish("github_meta", {"ts": now, "queries": listing, "err": (config_error or str(exc))[:160]})
        return
    kept = []
    for query in queries:
        payload = {"key": query["key"], "title": query["title"], "total": results[query["key"]]["total"], "ts": now,
                   "items": results[query["key"]]["items"]}
        publish("github_q_" + query["key"], payload)
        kept += payload["items"]  # publish() trimmed this to what fits
    publish_details(kept, details)
    meta = {"ts": now, "queries": listing}
    if error:
        meta["err"] = error[:160]
    publish("github_meta", meta)
    for stale in [k for k in published if k.startswith("github_q_") and k[len("github_q_"):] not in {q["key"] for q in queries}]:
        unset(stale)
    update_alerts(queries, results)


notify_etag = None


def notifications_changed():
    """True when GitHub's notifications changed since the last check. Returns (changed, seconds until next check)."""
    global notify_etag
    if not GH:
        return False, NOTIFY_EVERY  # fetch() already reports the missing gh in github_meta
    argv = [GH, "api", "/notifications?per_page=1", "--include"]
    if notify_etag:
        argv += ["-H", "If-None-Match: " + notify_etag]
    r = run(argv, 20)  # gh exits non-zero on a 304; the headers are still printed
    head = r.stdout.replace("\r\n", "\n").split("\n\n", 1)[0].splitlines()
    if not head or " " not in head[0]:
        raise RuntimeError((r.stderr or "no response").strip()[:120])
    status = head[0].split()[1]
    headers = {}
    for line in head[1:]:
        key, _, value = line.partition(":")
        headers[key.strip().lower()] = value.strip()
    try:
        wait = max(NOTIFY_EVERY, float(headers.get("x-poll-interval", NOTIFY_EVERY)))
    except ValueError:
        wait = NOTIFY_EVERY
    if status == "304":
        return False, wait
    if status != "200":
        raise RuntimeError("notifications: HTTP " + status)
    previous, notify_etag = notify_etag, headers.get("etag")
    return previous is not None and notify_etag != previous, wait


def config_stamp():
    try:
        return os.stat(CONFIG).st_mtime
    except OSError:
        return None


def main():
    load_state()
    publish("github_alerts", {"seq": state["seq"], "rev": 0, "fail": 0, "items": list(state["events"])})
    queries, interval, error = load_config()
    if queries is None:
        queries, interval = [dict(q, key=slug(q["title"])) for q in DEFAULT_QUERIES], POLL
    stamp = config_stamp()
    next_poll = 0.0
    last_poll = 0.0
    next_notify = time.time() + NOTIFY_EVERY
    while True:
        changed = config_stamp() != stamp
        if changed or time.time() >= next_poll:
            if changed:
                stamp = config_stamp()
            loaded, new_interval, new_error = load_config()
            if loaded is not None:
                queries, interval, error = loaded, new_interval, None
            else:
                error = new_error  # keep the last good queries
            poll(queries, error)
            last_poll = time.time()
            next_poll = last_poll + interval
        if time.time() >= next_notify:
            wait = NOTIFY_EVERY
            try:
                moved, wait = notifications_changed()
                if moved:
                    log("notifications changed; polling early")
                    next_poll = min(next_poll, max(time.time(), last_poll + EARLY_GAP))
            except Exception as exc:  # noqa: BLE001
                log("notification check failed:", exc)
            next_notify = time.time() + wait
        ready, _, _ = select.select([sys.stdin], [], [], 3.0)
        if ready and sys.stdin.readline() == "":
            save_state()
            return  # stdin closed: OmniWM is shutting us down


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass

"""Measure a disposable loopback notebook. Never print cookies or note text."""
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from getpass import getpass, GetPassWarning
from http.client import HTTPConnection
from http.cookies import SimpleCookie
import re
import sys
import warnings
from time import monotonic
from urllib.parse import urlencode


def request(method, path, cookie="", fields=None):
    conn = HTTPConnection("127.0.0.1", port, timeout=8)
    try:
        headers = {"Cookie": cookie, "Origin": f"http://127.0.0.1:{port}"}
        if fields:
            headers["Content-Type"] = "application/x-www-form-urlencoded"
        conn.request(method, path, urlencode(fields) if fields else None, headers)
        response = conn.getresponse()
        cookies = SimpleCookie()
        for name, value in response.getheaders():
            if name.lower() == "set-cookie":
                cookies.load(value)
        return response.status, response.read(), "; ".join(f"{key}={item.coded_value}" for key, item in cookies.items())
    finally:
        conn.close()


def read(_):
    start = monotonic()
    try:
        status, _, _ = request("GET", "/", session)
    except Exception:
        status = 0
    return status, (monotonic() - start) * 1000


if __name__ == "__main__":
    try:
        warnings.simplefilter('error', GetPassWarning)
        port = int(sys.argv[1])
        status, body, cookie = request("GET", "/login")
        csrf = re.search(rb'name="csrf" value="([^"]+)"', body)[1].decode()
        status, _, session = request("POST", "/login", cookie, {
            "username": "owner", "password": getpass("Test owner password: "), "csrf": csrf})
        if status != 303 or not session:
            sys.exit("Sign-in failed.")
        with ThreadPoolExecutor(max_workers=8) as workers:
            results = list(workers.map(read, range(80)))
        codes = Counter(code for code, _ in results)
        times = sorted(ms for _, ms in results)
        print(f"80 reads, 8 threads, status counts {dict(codes)}, p95 {times[75]:.1f} ms")
        if codes[200] != 80:
            sys.exit(1)
    except Exception:
        sys.exit("Probe failed. Check the port, application and database.")

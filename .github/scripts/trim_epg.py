#!/usr/bin/env python3
"""Trim a (gunzipped) XMLTV guide down to what the Viu Roku channel's
EpgFill matcher actually consumes.

Design:
  * Python 3, standard library only.
  * Streaming via xml.etree.ElementTree.iterparse -- the ~78 MB source is
    never loaded into a DOM. Two streaming passes are made over the input
    (channels, then programmes) so the output is always channels-first
    even if a source ever interleaves them.
  * Trimming only removes data; it never invents or alters programme data.
    Kept element text/attributes are copied verbatim (aside from the XML
    re-escaping any serializer performs).

Rules:
  * Channels: keep ALL of them, but only the `id` attribute and the
    <display-name> child elements (the channel-side matcher decides matches
    at runtime by normalized name / epg_channel_id). <icon>, <url> and any
    other channel children are dropped.
  * Programmes: keep only programmes that OVERLAP the window
    [now-12h, now+72h]. Inside a kept programme keep only the
    start/stop/channel attributes and the child elements <title>, <desc>,
    <sub-title>, <category>, <episode-num> and <date>.

Fail-safe contract:
  * On ANY error (bad input, zero channels, zero programmes, unparseable
    timestamp, bad --now) the script exits non-zero and does NOT write or
    replace the output file. Output is written to a temp file in the same
    directory, verified with a full parse pass, and only then moved into
    place with os.replace().

Usage:
  trim_epg.py INPUT.xml OUTPUT.xml [--now 2026-11-29T01:47:00Z]

--now accepts ISO 8601 (with 'Z' or a numeric offset; a naive value is
treated as UTC). Default: current UTC time.
"""

import argparse
import copy
import os
import re
import sys
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta, timezone

WINDOW_BEFORE = timedelta(hours=12)
WINDOW_AFTER = timedelta(hours=72)

PROGRAMME_KEEP_CHILDREN = ("title", "desc", "sub-title", "category",
                           "episode-num", "date")
PROGRAMME_KEEP_ATTRS = ("start", "stop", "channel")

_XMLTV_STAMP_RE = re.compile(
    r"^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})?"
    r"(?:\s*([+-])(\d{2})(\d{2}))?$"
)


def fail(message):
    print(f"trim_epg: error: {message}", file=sys.stderr)
    sys.exit(1)


def parse_xmltv_stamp(value, context):
    """Parse an XMLTV timestamp like '20261128060000 +0000' to an aware
    datetime in UTC. Missing seconds default to 0; a missing offset is
    treated as UTC (XMLTV sources for this pipeline always carry one)."""
    if value is None:
        fail(f"{context}: missing timestamp")
    m = _XMLTV_STAMP_RE.match(value.strip())
    if not m:
        fail(f"{context}: unparseable XMLTV timestamp {value!r}")
    year, mon, day, hh, mm = (int(m.group(i)) for i in range(1, 6))
    sec = int(m.group(6)) if m.group(6) else 0
    if m.group(7):
        sign = 1 if m.group(7) == "+" else -1
        offset = sign * timedelta(hours=int(m.group(8)),
                                  minutes=int(m.group(9)))
        tz = timezone(offset)
    else:
        tz = timezone.utc
    try:
        dt = datetime(year, mon, day, hh, mm, sec, tzinfo=tz)
    except ValueError as exc:
        fail(f"{context}: invalid XMLTV timestamp {value!r}: {exc}")
    return dt.astimezone(timezone.utc)


def parse_now(value):
    """Parse the --now ISO 8601 argument to an aware UTC datetime."""
    if value is None:
        return datetime.now(timezone.utc)
    text = value.strip()
    if text.endswith(("Z", "z")):
        text = text[:-1] + "+00:00"
    try:
        dt = datetime.fromisoformat(text)
    except ValueError:
        fail(f"--now: unparseable ISO 8601 value {value!r}")
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def elem_to_bytes(elem):
    return ET.tostring(elem, encoding="utf-8")


def root_attrs(input_path):
    """Stream just far enough to capture the <tv> root attributes."""
    try:
        context = ET.iterparse(input_path, events=("start",))
        for _event, elem in context:
            if elem.tag == "tv":
                return dict(elem.attrib)
            return {}
    except (ET.ParseError, OSError) as exc:
        fail(f"cannot read input {input_path!r}: {exc}")
    return {}


def write_channels(input_path, out):
    """Pass 1: write every <channel>, stripped to id + <display-name>."""
    count = 0
    try:
        for _event, elem in ET.iterparse(input_path, events=("end",)):
            if elem.tag == "channel":
                channel_id = elem.get("id")
                if channel_id is None:
                    fail("channel element without an id attribute")
                new = ET.Element("channel", {"id": channel_id})
                for child in elem:
                    if child.tag == "display-name":
                        new.append(copy.deepcopy(child))
                out.write(elem_to_bytes(new) + b"\n")
                count += 1
                elem.clear()
            elif elem.tag == "programme":
                elem.clear()
    except ET.ParseError as exc:
        fail(f"input is not well-formed XML: {exc}")
    except OSError as exc:
        fail(f"cannot read input {input_path!r}: {exc}")
    return count


def write_programmes(input_path, out, win_start, win_end):
    """Pass 2: write programmes overlapping [win_start, win_end], trimmed
    to the whitelisted attributes/children. Returns (count, min_dt, max_dt)
    where min/max are over kept programmes' start/stop respectively."""
    count = 0
    min_dt = None
    max_dt = None
    try:
        for _event, elem in ET.iterparse(input_path, events=("end",)):
            if elem.tag == "programme":
                start_raw = elem.get("start")
                stop_raw = elem.get("stop")
                start = parse_xmltv_stamp(start_raw, "programme start")
                # A programme with no stop cannot be shown to overlap;
                # treat its end as its start (a zero-length programme
                # still overlaps if its start is inside the window).
                stop = (parse_xmltv_stamp(stop_raw, "programme stop")
                        if stop_raw else start)
                if stop >= win_start and start <= win_end:
                    new = ET.Element("programme")
                    for attr in PROGRAMME_KEEP_ATTRS:
                        val = elem.get(attr)
                        if val is not None:
                            new.set(attr, val)
                    if new.get("start") is None or new.get("channel") is None:
                        fail("programme missing required start/channel attribute")
                    for child in elem:
                        if child.tag in PROGRAMME_KEEP_CHILDREN:
                            new.append(copy.deepcopy(child))
                    out.write(elem_to_bytes(new) + b"\n")
                    count += 1
                    if min_dt is None or start < min_dt:
                        min_dt = start
                    if max_dt is None or stop > max_dt:
                        max_dt = stop
                elem.clear()
            elif elem.tag == "channel":
                elem.clear()
    except ET.ParseError as exc:
        fail(f"input is not well-formed XML: {exc}")
    except OSError as exc:
        fail(f"cannot read input {input_path!r}: {exc}")
    return count, min_dt, max_dt


def verify_output(path):
    """Full parse pass over the produced file; returns (channels, programmes).
    Raises/fails on any problem so a bad guide is never published."""
    channels = 0
    programmes = 0
    try:
        for _event, elem in ET.iterparse(path, events=("end",)):
            if elem.tag == "channel":
                channels += 1
            elif elem.tag == "programme":
                programmes += 1
            elem.clear()
    except ET.ParseError as exc:
        fail(f"verification failed: output is not well-formed XML: {exc}")
    except OSError as exc:
        fail(f"verification failed: cannot re-read output: {exc}")
    return channels, programmes


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Trim an XMLTV guide for the Viu Roku EPG fill.")
    parser.add_argument("input", help="path to uncompressed XMLTV input")
    parser.add_argument("output", help="path for trimmed XMLTV output")
    parser.add_argument("--now", default=None,
                        help="ISO 8601 anchor time (default: current UTC)")
    args = parser.parse_args(argv)

    if not os.path.isfile(args.input):
        fail(f"input file not found: {args.input!r}")
    if os.path.abspath(args.input) == os.path.abspath(args.output):
        fail("input and output paths must differ")

    now = parse_now(args.now)
    win_start = now - WINDOW_BEFORE
    win_end = now + WINDOW_AFTER

    attrs = root_attrs(args.input)
    tv_open = ET.Element("tv", attrs)
    tv_open_bytes = ET.tostring(tv_open, encoding="utf-8")
    # ET serializes an empty element as <tv ... />; turn it into an open tag.
    assert tv_open_bytes.endswith(b" />")
    tv_open_bytes = tv_open_bytes[:-3] + b">"

    out_dir = os.path.dirname(os.path.abspath(args.output))
    tmp_path = os.path.join(
        out_dir, f".{os.path.basename(args.output)}.tmp.{os.getpid()}")
    channels = programmes = 0
    min_dt = max_dt = None
    try:
        with open(tmp_path, "wb") as out:
            out.write(b'<?xml version="1.0" encoding="UTF-8"?>\n')
            out.write(tv_open_bytes + b"\n")
            channels = write_channels(args.input, out)
            if channels == 0:
                fail("zero channels in input -- refusing to publish")
            programmes, min_dt, max_dt = write_programmes(
                args.input, out, win_start, win_end)
            if programmes == 0:
                fail("zero programmes overlap the window -- refusing to publish")
            out.write(b"</tv>\n")
        v_channels, v_programmes = verify_output(tmp_path)
        if v_channels != channels or v_programmes != programmes:
            fail("verification failed: element counts changed on re-parse "
                 f"({v_channels}/{v_programmes} vs {channels}/{programmes})")
        os.replace(tmp_path, args.output)
    except SystemExit:
        # fail() already reported; make sure no partial temp file remains
        # and the real output was never touched.
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise
    except OSError as exc:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        fail(f"cannot write output {args.output!r}: {exc}")

    size = os.path.getsize(args.output)
    fmt = "%Y-%m-%dT%H:%M:%SZ"
    print(f"channels={channels} programmes={programmes} bytes={size} "
          f"programme_min={min_dt.strftime(fmt)} "
          f"programme_max={max_dt.strftime(fmt)} "
          f"window={win_start.strftime(fmt)}..{win_end.strftime(fmt)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Walks an out-of-box installation through every stage on a disk image
with the J473's factory table, reading it the way `aura oobe-install status`
does (oobe-status-tool, the same Swift reading and planner) and running the
disk stage itself (aurora-fresh-install built for tests).
fresh_fake_diskutil.py plays diskutil and bless; the APFS users, the startup
container's receipt and the startup volume are set in its STATE per stage.

Checks: a macOS with no users is deleted first; a macOS with any APFS user
(owner or not) refuses before anything changes; after the disk stage the
steps go fillStub -> createOwner (only with a named mechanism) ->
awaitOwnership -> publishOwner -> makeStartupDisk -> setupInStubRecovery ->
finished; a foreign user in the startup container, a receipt from another
kind of installation, a startup disk set with no owner, and unread users
refuse; iSC and System Recovery are untouched.

usage: oobe-image-test.py STATUS-TOOL FRESH-INSTALL-TOOL GPT WORKDIR
"""

import hashlib
import importlib.util
import json
import os
import stat
import subprocess
import sys
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("fin", os.path.join(HERE, "fresh-install-test.py"))
fin = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fin)
fit, wd = fin.fit, fin.wd

lines = []


def fail(msg):
    print("FAIL:", msg)
    sys.exit(1)


def u5(*parts):
    return str(uuid.uuid5(uuid.NAMESPACE_OID, "/".join(parts))).upper()


def main():
    status_tool, install_tool, gpt, workdir = sys.argv[1:]
    d, disk = fin.setup(workdir, "oobe", fit.table_bytes(gpt))
    req = os.path.join(d, "request.json")
    account = os.path.join(d, "account.json")
    tools = os.path.join(d, "tools")
    p = os.path.join(tools, "bless")
    with open(p, "w") as f:
        f.write(f"#!/bin/sh\nexec python3 -I {HERE}/fresh_fake_diskutil.py "
                f"{disk.path} {d}/state.json bless \"$@\"\n")
    os.chmod(p, stat.S_IRWXU)

    def st():
        return json.load(open(os.path.join(d, "state.json")))

    def put(**kv):
        s = st()
        s.update(kv)
        json.dump(s, open(os.path.join(d, "state.json"), "w"))

    def status(mechanism=None, acct=None):
        if acct is None:
            if os.path.exists(account):
                os.unlink(account)
        else:
            json.dump(acct, open(account, "w"))
        cmd = [status_tool, "--request", req, "--test-tools", tools, "--test-account", account]
        if mechanism:
            cmd += ["--owner-mechanism", mechanism]
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
        try:
            out = json.loads(r.stdout)
        except ValueError:
            fail(f"status printed {r.stdout!r} {r.stderr!r}")
        return r.returncode, out

    def expect(label, want, why=None, **kw):
        rc, out = status(**kw)
        if want == "refused":
            if rc != 2 or "refused" not in out:
                fail(f"{label}: expected a refusal, got {rc} {out}")
            if why and why not in out["refused"]:
                fail(f"{label}: refused for another reason: {out['refused']}")
            lines.append(f"{label}: refused")
        else:
            if rc != 0 or out.get("step") != want:
                fail(f"{label}: expected {want}, got {rc} {out}")
            lines.append(f"{label}: {want}")

    def gpt_sha():
        return hashlib.sha256(bytes(b"".join(bytes(e) for e in disk.table()["entries"]))).hexdigest()

    mac_data = u5("data", disk.macos_uuid)
    owner = str(uuid.uuid4()).upper()
    user = {"APFSCryptoUserUUID": owner, "APFSCryptoUserType": "LocalOpenDirectory",
            "VolumeOwner": True}

    # Stage 1, refused: someone set this Mac up.
    before = gpt_sha()
    put(users={mac_data: [user]})
    expect("macOS with its owner", "refused", why="has been set up")
    put(users={mac_data: [dict(user, VolumeOwner=False)]})
    expect("macOS with a non-owner APFS user", "refused", why="has been set up")
    if gpt_sha() != before:
        fail("a refusal changed the partition table")
    put(users={})
    expect("out-of-box macOS (no users)", "removeMacOS")

    # The disk stage.
    r = fin.install(install_tool, d, disk)
    if r.returncode != 0:
        fail(f"disk stage: {r.returncode} {r.stdout} {r.stderr}")
    fin.check_done(disk, "after the disk stage")
    lines.append("disk stage: laid out (aurora-fresh-install)")

    stub_part = [x for _, x in disk.entries()
                 if x["type"] == wd.APFS and st()["kinds"].get(x["uuid"]) == "stub"]
    if len(stub_part) != 1:
        fail("no startup container after the disk stage")
    sp = stub_part[0]["uuid"]
    stub_data, stub_system = u5("data", sp), u5("Aurora", sp)

    # Stage 2: no receipt yet.
    expect("laid out, startup container empty", "fillStub", mechanism="first-token")
    mount = os.path.join(d, "stub-system")
    rdir = os.path.join(mount, "Aurora/Recovery/State")
    os.makedirs(rdir, exist_ok=True)

    def receipt(status_value):
        json.dump({"status": status_value}, open(os.path.join(rdir, "installation.json"), "w"))

    put(mounts={stub_system: mount})
    receipt("awaiting-owner")

    # Stage 3: the first owner.
    expect("filled, no mechanism named", "refused", why="chosen mechanism")
    expect("filled, first-token", "createOwner", mechanism="first-token")
    expect("filled, startup-disk", "createOwner", mechanism="startup-disk")
    put(users={stub_data: [user]})
    expect("a user nobody recorded in the startup container", "refused", why="has been set up", mechanism="first-token")
    put(users={})
    acct = {"uuid": owner, "finalized": False}
    expect("account, no credential", "awaitOwnership", mechanism="startup-disk", acct=acct)
    put(users={stub_data: [dict(user, VolumeOwner=False)]})
    expect("credential, not the owner", "awaitOwnership", mechanism="first-token", acct=acct)
    put(users={stub_data: [user]})
    expect("owner, not published", "publishOwner", acct=acct)
    acct["finalized"] = True
    expect("published", "makeStartupDisk", acct=acct)
    put(users={stub_data: [user, dict(user, APFSCryptoUserUUID=str(uuid.uuid4()).upper(),
                                      VolumeOwner=False)]})
    expect("a second user beside the owner", "refused", why="has been set up", acct=acct)
    put(users={stub_data: [user]})

    # Stage 4/5.
    put(boot=stub_system)
    expect("startup disk set", "setupInStubRecovery", acct=acct)
    put(users={})
    expect("startup disk set, owner gone", "refused", why="owner is gone", mechanism="first-token", acct=acct)
    put(users={stub_data: [user]})
    receipt("installed")
    expect("enrolled in the startup container's Recovery", "finished", acct=acct)
    receipt("upgrade-pending")
    expect("a receipt from another kind of installation", "refused", why="receipt says", acct=acct)
    receipt("installed")

    fin.check_done(disk, "at the end")
    lines.append("iSC and System Recovery unchanged throughout")
    for line in lines:
        print(line)
    print(f"oobe-image-test: PASS ({len(lines)} lines)")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Resolve only the credentials required by the command and replace this process."""
import json
import os
import subprocess
import sys

profile, command, *args = sys.argv[1:]
github = {"GH_TOKEN": os.environ.get("GH_TOKEN_BWS_KEY", "GH_TOKEN_TERASTARLABS")}
profiles = {
    "github": github,
    "apple-sign": {key: key for key in
                   ("APPLE_TEAM_ID", "ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_PRIVATE_KEY")},
    "apple": {**github, **{key: key for key in
              ("APPLE_TEAM_ID", "ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_PRIVATE_KEY")}},

}
names = profiles[profile]
binary = os.environ.get("BWS_BIN", "bws")
records = json.loads(subprocess.check_output([binary, "secret", "list", "--output", "json"]))
env = os.environ.copy()
del env["BWS_ACCESS_TOKEN"]
for target, key in names.items():
    values = [r["value"] for r in records if r["key"] == key]
    if len(values) != 1 or not values[0]:
        sys.exit("Missing or ambiguous Bitwarden secret " + key)
    env[target] = values[0]
os.execvpe(command, [command, *args], env)

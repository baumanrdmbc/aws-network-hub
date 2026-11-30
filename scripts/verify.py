"""Verify the deployed topology using EC2 metadata and SSM Run Command."""
import ipaddress
import json
import subprocess
import time


def aws(lab, source, *args):
    command = ["aws", "--no-cli-pager", "--region", lab["region"]]
    profile = lab["profiles"][source]
    if profile:
        command.extend(["--profile", profile])
    result = subprocess.run(command + list(args) + ["--output", "json"],
                            capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError(result.stderr.strip())
    return json.loads(result.stdout)


def allows_ssh(permission):
    protocol = permission["IpProtocol"]
    return protocol == "-1" or (
        protocol in ("tcp", "6") and permission["FromPort"] <= 22 <= permission["ToPort"]
    )


def verify_instance(lab, name):
    node = lab["probes"][name]["id"]
    reservations = aws(lab, name, "ec2", "describe-instances", "--instance-ids", node)
    instance = reservations["Reservations"][0]["Instances"][0]
    if instance.get("PublicIpAddress"):
        raise RuntimeError(f"{name} has a public address")
    groups = [group["GroupId"] for group in instance["SecurityGroups"]]
    response = aws(lab, name, "ec2", "describe-security-groups", "--group-ids", *groups)
    if any(allows_ssh(rule) for sg in response["SecurityGroups"] for rule in sg["IpPermissions"]):
        raise RuntimeError(f"{name} permits inbound SSH")
    deadline = time.monotonic() + 180
    while time.monotonic() < deadline:
        response = aws(lab, name, "ssm", "get-connection-status", "--target", node)
        if response["Status"] == "connected":
            print(f"PASS {name}: private address, no inbound SSH, SSM connected", flush=True)
            return
        time.sleep(5)
    raise RuntimeError(f"{name}: SSM did not register; inspect the role and HTTPS return path")


def check_path(lab, source, dest, allowed):
    node = lab["probes"][source]["id"]
    ip = ipaddress.IPv4Address(lab["probes"][dest]["ip"])
    # iputils ping returns 1 for no replies and 2 for a local or command error.
    command = f"ping -n -c 2 -W 2 {ip}; rc=$?; echo ping_rc=$rc; exit 0"
    sent = aws(lab, source, "ssm", "send-command", "--instance-ids", node,
               "--document-name", "AWS-RunShellScript", "--parameters",
               json.dumps({"commands": [command]}))
    command_id = sent["Command"]["CommandId"]
    for _ in range(45):
        time.sleep(2)
        try:
            result = aws(lab, source, "ssm", "get-command-invocation",
                         "--command-id", command_id, "--instance-id", node)
        except RuntimeError as exc:
            if "InvocationDoesNotExist" in str(exc):
                continue
            raise
        if result["Status"] in ("Pending", "InProgress", "Delayed"):
            continue
        expected = "ping_rc=0" if allowed else "ping_rc=1"
        if result["Status"] != "Success" or expected not in result["StandardOutputContent"].splitlines():
            raise RuntimeError(f"{source} -> {dest}: expected {expected}, got {result}")
        print(f"PASS {source} -> {dest}: {expected} (SSM {command_id})", flush=True)
        return
    raise RuntimeError(f"{source} -> {dest}: SSM command timed out")


def expected_paths(fault):
    return [(src, dst, {src, dst} == {"hub", "stage"} or
             ({src, dst} == {"hub", "prod"} and not fault))
            for src in ("hub", "prod", "stage") for dst in ("hub", "prod", "stage")
            if src != dst]


def main():
    lab = json.loads(subprocess.check_output(["terraform", "output", "-json", "lab"]))
    for name in lab["probes"]:
        verify_instance(lab, name)
    for source, dest, allowed in expected_paths(lab["fault_enabled"]):
        check_path(lab, source, dest, allowed)


if __name__ == "__main__":
    main()

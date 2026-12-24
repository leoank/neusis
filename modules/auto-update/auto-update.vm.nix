# T3: auto-updates end to end. One node runs comin through
# nixosModules.auto-update against a local bare repo on `deploy/canary`,
# trusting the TEST-ONLY signing key, and reads it as a private one: over ssh, with a
# TEST-ONLY deploy key that may run git-upload-pack on it and nothing else. Local stub servers stand in for ntfy
# and Postmark. The repo flake (_auto-update-repo/) has a fake toplevel
# whose switch writes a marker, so each deploy is visible and cheap:
#
#   signed commit     → switched, logged `done`, ntfy ping, no email
#   unsigned commit   → refused, nothing changes
#   eval failure      → nothing changes, no hook
#   failing switch    → logged `failed`, ntfy + email
#   signed commit     → switched again
#   moved to follow another repository → comin restarted, and that one deployed
{ self, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      vmTest,
      ...
    }:
    let
      vm = ../testing/_fixtures/vm;
      system = pkgs.stdenv.hostPlatform.system;

      repoFlake = pkgs.replaceVars ./_vm-repo/flake.nix {
        inherit system;
        busybox = pkgs.pkgsStatic.busybox;
      };

      # Records every POST (path, headers, body) as a JSON line.
      stub = pkgs.writers.writePython3 "notify-stub" { } ''
        import http.server
        import json


        class Handler(http.server.BaseHTTPRequestHandler):
            def do_POST(self):
                length = int(self.headers.get("Content-Length", 0))
                body = self.rfile.read(length).decode()
                with open("/var/log/notify-stub.jsonl", "a") as log:
                    log.write(json.dumps({
                        "path": self.path,
                        "headers": dict(self.headers),
                        "body": body,
                    }) + "\n")
                self.send_response(202)
                self.end_headers()


        http.server.HTTPServer(("127.0.0.1", 8090), Handler).serve_forever()
      '';
    in
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        vm-auto-update = vmTest {
          name = "vm-auto-update";

          nodes.machine = {
            imports = [
              self.nixosModules.auto-update
            ];

            # the same machine after its fleet has moved to a repository of its own, with no history
            # in common
            specialisation.moved.configuration = {
              neusis.auto-update = {
                url = lib.mkForce "/var/lib/neusis-moved";
                deployKeyFile = lib.mkForce null;
              };
              # which the switch check lets through
              system.configurationRevision = lib.mkForce "0123456789012345678901234567890123456789-dirty";
            };

            # a commit nobody pushed, for the switch check
            system.configurationRevision = "0123456789012345678901234567890123456789";

            neusis.auto-update = {
              enable = true;
              url = "ssh://git@localhost/var/lib/neusis-repo";
              deployKeyFile = "/etc/neusis-test/deploy_key";
              knownHosts = "localhost ${lib.fileContents (vm + "/server_host_key.pub")}";
              branch = "deploy/canary";
              pollPeriod = 2;
              signers = [
                {
                  principal = "ci@example.com";
                  key = lib.concatStringsSep " " (
                    lib.take 2 (lib.splitString " " (lib.fileContents (vm + "/signing_key.pub")))
                  );
                }
              ];
              notify = {
                environmentFile = "/etc/neusis-notify.env";
                ntfyUrl = "http://127.0.0.1:8090";
                emailFrom = "bot@example.com";
                emailTo = [ "alice@example.com" ];
              };
            };

            environment.etc."neusis-notify.env".text = ''
              NTFY_TOPIC=deploys
              POSTMARK_API_KEY=fake-key
              POSTMARK_URL=http://127.0.0.1:8090/email
            '';
            environment.etc."neusis-test/signing_key" = {
              source = vm + "/signing_key";
              mode = "0600";
            };
            environment.etc."neusis-test/deploy_key" = {
              source = vm + "/build_key";
              mode = "0600";
            };
            environment.etc."neusis-test/host_key" = {
              source = vm + "/server_host_key";
              mode = "0600";
            };
            services.openssh = {
              enable = true;
              hostKeys = [
                {
                  type = "ed25519";
                  path = "/etc/neusis-test/host_key";
                }
              ];
            };
            users.groups.git = { };
            users.users.git = {
              isSystemUser = true;
              group = "git";
              shell = pkgs.bashInteractive;
              openssh.authorizedKeys.keys = [
                ''restrict,command="${pkgs.git}/bin/git -c safe.directory=* upload-pack /var/lib/neusis-repo" ${
                  lib.fileContents (vm + "/build_key.pub")
                }''
              ];
            };
            # git signs with `ssh-keygen -Y sign`
            environment.systemPackages = [
              pkgs.git
              pkgs.jq
              pkgs.openssh
            ];

            # No network, so no registry lookups.
            nix.settings = {
              flake-registry = "";
              experimental-features = [
                "nix-command"
                "flakes"
              ];
            };

            systemd.services.notify-stub = {
              wantedBy = [ "multi-user.target" ];
              serviceConfig.ExecStart = "${stub}";
            };
          };

          testScript =
            { nodes, ... }:
            ''
              import json

              repo = "/var/lib/neusis-repo"
              work = "/root/work"


              def git(args):
                  return machine.succeed(f"cd {work} && git {args}").strip()


              def push(state, signed=True):
                  machine.succeed(f"cat > {work}/state.nix <<'EOF'\n{state}\nEOF")
                  git("add -A")
                  git(f"commit -q {'-S' if signed else '--no-gpg-sign'} -m 'state: {state}'")
                  git(f"push -q {repo} HEAD:refs/heads/deploy/canary")
                  return git("rev-parse HEAD")


              def jsonl(path):
                  out = machine.succeed(f"cat {path} 2>/dev/null || true")
                  return [json.loads(line) for line in out.splitlines() if line.strip()]


              def deploys():
                  return jsonl("/var/log/neusis/auto-update.jsonl")


              def notifications():
                  return jsonl("/var/log/notify-stub.jsonl")


              def marker():
                  return machine.succeed("cat /run/neusis-marker 2>/dev/null || true").strip()


              def wait_for_deploy(sha, count):
                  machine.wait_until_succeeds(
                      f"[ $(grep -c . /var/log/neusis/auto-update.jsonl) -ge {count} ]", timeout=240
                  )
                  last = deploys()[-1]
                  assert last["sha"] == sha, f"expected a deploy of {sha}, got {last}"
                  return last


              def wait_until_seen(sha):
                  machine.wait_until_succeeds(f"journalctl -u comin | grep -q {sha}", timeout=240)


              start_all()
              machine.wait_for_unit("notify-stub.service")
              machine.wait_for_unit("comin.service")

              machine.succeed(
                  f"git init -q --bare {repo}",
                  f"mkdir -p {work}",
                  f"cd {work} && git init -q -b main",
                  f"cd {work} && git config user.email ci@example.com",
                  f"cd {work} && git config user.name CI",
                  f"cd {work} && git config gpg.format ssh",
                  f"cd {work} && git config user.signingkey /etc/neusis-test/signing_key",
                  f"cp ${repoFlake} {work}/flake.nix",
                  f"echo '{{ marker = \"v0\"; switch = true; }}' > {work}/state.nix",
                  f"cd {work} && git add -A && nix flake lock",
              )

              with subtest("a signed commit is deployed, logged and announced"):
                  v1 = push('{ marker = "v1"; switch = true; }')
                  d = wait_for_deploy(v1, 1)
                  assert d["status"] == "done", d
                  assert d["ref"] == "origin/deploy/canary", d
                  assert d["brew"] is None, d
                  assert marker() == "v1"
                  machine.wait_until_succeeds("grep -q /deploys /var/log/notify-stub.jsonl", timeout=60)
                  ping = notifications()[-1]
                  assert ping["headers"]["Priority"] == "min", ping
                  assert not any(n["path"] == "/email" for n in notifications()), "a success must not email"

              with subtest("the switch check reads the repository with the same key, and that key alone"):
                  check = "${nodes.machine.system.preSwitchChecks.neusis-auto-update}"
                  assert "refusing to activate" in machine.fail(f"{check} 2>&1")
                  machine.fail("GIT_SSH_COMMAND='ssh -o BatchMode=yes -o StrictHostKeyChecking=no' git ls-remote ssh://git@localhost/var/lib/neusis-repo")

              with subtest("an unsigned head is refused"):
                  v2 = push('{ marker = "v2"; switch = true; }', signed=False)
                  machine.wait_until_succeeds(
                      f"journalctl -u comin | grep -q 'commit {v2} is not evaluated because it is not signed'",
                      timeout=240,
                  )
                  machine.sleep(6)
                  assert marker() == "v1"
                  assert len(deploys()) == 1

              with subtest("a commit that fails to evaluate changes nothing"):
                  broken = push('throw "broken on purpose"')
                  wait_until_seen(broken)
                  machine.sleep(10)
                  assert marker() == "v1"
                  assert len(deploys()) == 1

              with subtest("a failing switch is logged and alerted by ntfy and email"):
                  v4 = push('{ marker = "v4"; switch = false; }')
                  d = wait_for_deploy(v4, 2)
                  assert d["status"] == "failed", d
                  assert marker() == "v1"
                  machine.wait_until_succeeds("grep -q '\"/email\"' /var/log/notify-stub.jsonl", timeout=60)
                  sent = notifications()
                  mail = [n for n in sent if n["path"] == "/email"][-1]
                  assert mail["headers"]["X-Postmark-Server-Token"] == "fake-key", mail
                  body = json.loads(mail["body"])
                  assert body["From"] == "neusis <bot@example.com>", body
                  assert body["To"] == "alice@example.com", body
                  assert body["MessageStream"] == "outbound", body
                  assert "failed" in body["Subject"], body
                  assert any(n["path"] == "/deploys" and n["headers"]["Priority"] == "high" for n in sent), sent

              with subtest("the next signed commit deploys again"):
                  v5 = push('{ marker = "v5"; switch = true; }')
                  d = wait_for_deploy(v5, 3)
                  assert d["status"] == "done", d
                  assert marker() == "v5"

              with subtest("moved to another repository, it follows that one"):
                  machine.succeed(
                      "git init -q --bare /var/lib/neusis-moved",
                      "cp -r /root/work /root/moved && rm -rf /root/moved/.git",
                      "cd /root/moved && git init -q -b main",
                      "cd /root/moved && git config user.email ci@example.com && git config user.name CI",
                      "cd /root/moved && git config gpg.format ssh && git config user.signingkey /etc/neusis-test/signing_key",
                      "echo '{ marker = \"moved\"; switch = true; }' > /root/moved/state.nix",
                      "cd /root/moved && git add -A && git commit -q -S -m moved",
                      "cd /root/moved && git push -q /var/lib/neusis-moved HEAD:refs/heads/deploy/canary",
                  )
                  pid = machine.succeed("systemctl show -p MainPID --value comin").strip()
                  # by hand, as at a move, with nothing done to comin
                  machine.succeed("${nodes.machine.system.build.toplevel}/specialisation/moved/bin/switch-to-configuration test")
                  machine.wait_until_succeeds(f"[ $(systemctl show -p MainPID --value comin) != {pid} ]", timeout=30)
                  machine.wait_until_succeeds("grep -q moved /run/neusis-marker", timeout=120)
                  machine.succeed("test -e /var/lib/comin/store.json.before-move")
                  # and only that once: started again, it knows what it has deployed
                  deployed = "jq '.deployments | length' /var/lib/comin/store.json"
                  before = machine.succeed(deployed)
                  machine.succeed("systemctl restart comin && sleep 3")
                  assert machine.succeed(deployed) == before
            '';
        };
      };
    };
}

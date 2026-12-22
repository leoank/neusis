# T3: distributed builds end to end. `server` runs the agnostic
# build-server module (dedicated nix-trusted user, our test build key
# authorised, a pinned host key); `client` runs build-client pointing at
# it. The client must reach the server's store over ssh-ng and really
# offload a build. `runtime` keeps its builders in the runtime file
# (EXP-20261218-g76ptd) and edits them with `neusis builders`, no switch.
{ self, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      self',
      ...
    }:
    let
      t = self.neusis.lib.tests;
      vm = ../_fixtures/vm;
      system = pkgs.stdenv.hostPlatform.system;
      serverHostPubkey = lib.removeSuffix "\n" (builtins.readFile (vm + "/server_host_key.pub"));
      nix = "nix --extra-experimental-features nix-command";
      serverBuilder = {
        hostName = "server";
        sshUser = "nixremote";
        systems = [ system ];
        maxJobs = 2;
        speedFactor = 1;
        supportedFeatures = [ ];
        mandatoryFeatures = [ ];
        hostPubkey = serverHostPubkey;
      };
      buildKey = {
        source = vm + "/build_key";
        mode = "0600";
      };
      offload = name: ''
        ${nix} build --max-jobs 0 --no-link --print-out-paths --expr 'derivation { name = "${name}"; system = "${system}"; builder = "/bin/sh"; args = [ "-c" "echo ''${NONCE:-x} > $out" ]; }'
      '';
    in
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        vm-build-cluster = t.mkVmTest pkgs {
          name = "vm-build-cluster";

          nodes.server = {
            imports = [ self.nixosModules.build-server ];
            neusis.services.build-server = {
              enable = true;
              authorizedKeyFiles = [ (vm + "/build_key.pub") ];
            };
            services.openssh.enable = true;
            # present the TEST-ONLY host key the client pins
            services.openssh.hostKeys = [
              {
                path = "/etc/ssh/ssh_host_ed25519_key";
                type = "ed25519";
              }
            ];
            environment.etc."ssh/ssh_host_ed25519_key" = {
              source = vm + "/server_host_key";
              mode = "0600";
            };
          };

          nodes.client = {
            imports = [ self.nixosModules.build-client ];
            neusis.services.build-client = {
              enable = true;
              builders = [ serverBuilder ];
            };
            # the module's default sshKey path; root-only like the real key
            environment.etc."nix/remote-build-key" = buildKey;
          };

          nodes.runtime = {
            imports = [ self.nixosModules.build-client ];
            neusis.services.build-client = {
              enable = true;
              builders = [ serverBuilder ];
              runtimeFile = "/etc/nix/builders";
            };
            environment.etc."nix/remote-build-key" = buildKey;
            environment.systemPackages = [ self'.packages.neusis ];
          };

          testScript = ''
            start_all()
            server.wait_for_unit("sshd.service")
            client.wait_for_unit("multi-user.target")

            with subtest("server: dedicated, trusted build user"):
                server.succeed("id nixremote")
                assert "nixremote" in server.succeed("grep trusted-users /etc/nix/nix.conf")
                server.succeed("grep -q 'neusis test build key' /etc/ssh/authorized_keys.d/nixremote")

            with subtest("client: builder offered, host key pinned"):
                assert "ssh-ng://nixremote@server" in client.succeed("cat /etc/nix/machines")
                client.succeed("grep -q '^server ' /etc/ssh/ssh_known_hosts")

            with subtest("client reaches the server's store over ssh-ng"):
                # `nix store info` does not read the machines file, so name the
                # key explicitly; builds below get it from nix.buildMachines.
                client.wait_until_succeeds(
                    "${nix} store info --store 'ssh-ng://nixremote@server?ssh-key=/etc/nix/remote-build-key'",
                    timeout=120,
                )

            with subtest("a build is offloaded to the server"):
                # --max-jobs 0 forbids local builds: success means the server
                # built it (the sandbox hostname is always `localhost`, so the
                # output cannot name the host).
                out = client.succeed(
                    "${nix} build --max-jobs 0 --no-link --print-out-paths --expr "
                    "'derivation { name = \"offloaded\"; system = \"${system}\"; builder = \"/bin/sh\"; "
                    "args = [ \"-c\" \"echo offloaded > $out\" ]; }'"
                ).strip()
                assert client.succeed(f"cat {out}").strip() == "offloaded", "unexpected output of the offloaded build"
                client.fail("${nix} build --max-jobs 0 --builders \"\" --no-link --expr "
                            "'derivation { name = \"local-only\"; system = \"${system}\"; builder = \"/bin/sh\"; args = [ \"-c\" \"echo x > $out\" ]; }'")

            with subtest("runtime: the builders file is seeded and is what nix reads"):
                runtime.wait_for_unit("multi-user.target")
                assert runtime.succeed("cat /etc/nix/builders") == runtime.succeed("cat /etc/nix/builders.default")
                assert "ssh-ng://nixremote@server" in runtime.succeed("cat /etc/nix/builders")
                assert runtime.succeed("${nix} config show builders").strip() == "@/etc/nix/builders"
                assert "ConnectTimeout=10" in runtime.succeed("systemctl show -P Environment nix-daemon")
                runtime.succeed("""NONCE=r1 ${offload "runtime-seeded"}""")

            with subtest("runtime: neusis builders rm, add (by IP, its key in the file) and reset apply to the next build"):
                runtime.succeed("neusis builders rm server")
                runtime.fail("""NONCE=r2 ${offload "runtime-removed"}""")
                ip = server.succeed("ip -4 -o addr show eth1 | awk '{print $4}' | cut -d/ -f1").strip()
                runtime.fail(f"grep -q {ip} /etc/ssh/ssh_known_hosts")
                runtime.succeed(f"neusis builders add nixremote@{ip} -s ${system} --host-key '${serverHostPubkey}'")
                runtime.succeed("""NONCE=r3 ${offload "runtime-added"}""")
                runtime.succeed("neusis builders reset")
                assert runtime.succeed("cat /etc/nix/builders") == runtime.succeed("cat /etc/nix/builders.default")
                runtime.succeed("""NONCE=r4 ${offload "runtime-reset"}""")

            with subtest("runtime: a switch keeps the edited file"):
                runtime.succeed("neusis builders rm server")
                runtime.succeed("/run/current-system/activate")
                assert "server" not in runtime.succeed("cat /etc/nix/builders")
          '';
        };
      };
    };
}

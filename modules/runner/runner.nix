# GitHub Actions runners that belong to an account rather than to a system, so that a machine
# somebody else administers can run a repository's jobs too (EXP-20261224-g96vxj): a systemd user
# service on Linux, a launchd agent on a Mac, and on a machine without systemd whatever starts the
# home's services (`neusis.proot-home.services`).
#
#   neusis.runner = {
#     enable = true;                          # for the lab's repository, named after the machine
#     labels = [ "aarch64-linux" "kvm" ];     # what a workflow's `runs-on` asks for
#     count = 4;                              # jobs at a time
#   };
#
# Nothing is registered by a switch. `neusis runner register`, once on each machine, takes a token
# that is good for an hour; after that the runner has credentials of its own, for taking jobs and
# nothing else. So no machine holds a key to the repository's settings.
#
# A job runs as this account, and can read and do whatever the account can. So for the lab's own
# repository only a commit that one of the lab's signers signed runs jobs (job-started.sh), as only
# such a commit is deployed; for another repository, whoever can push to it can run anything here.
# Never give a runner to a public one, where a pull request from anyone runs jobs. A job has a home of
# its own, but that keeps settings apart, it is no protection.
#
# GitHub gives no jobs to a runner more than a month behind its latest release, and one from nix
# does not update itself: a machine has to be switched to a newer nixpkgs at least that often. The
# runner then starts again by itself, between jobs.
{ self, ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      packages.neusis-runner = pkgs.writeShellApplication {
        name = "neusis-runner";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gawk
          pkgs.unixtools.ps
        ];
        text = builtins.readFile ./neusis-runner.sh;
        meta.description = "Register, list and run an account's GitHub Actions runners";
      };
    };

  flake.homeModules.runner =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.runner;
      inherit (config.neusis) lab host;
      inherit (pkgs.stdenv.hostPlatform) isDarwin system;
      program = self.packages.${system}.neusis-runner;

      # the lab's repository, whose commits have signers and may need a key to be read
      ofLab = lab != null && lab.repo.url != null && github lab.repo.url == github cfg.url;
      verifies = cfg.signers != [ ];
      deployKey = import ../auto-update/_deploy-key.nix {
        inherit lib pkgs cfg;
        lab = if ofLab then lab else null;
        age = config.age or null;
        prefix = "neusis.runner";
      };
      # its name ends in .sh, by which the runner knows how to run it
      jobStarted = pkgs.writeShellScript "neusis-runner-job-started.sh" ''
        export PATH=${
          lib.makeBinPath [
            pkgs.coreutils
            pkgs.git
            pkgs.jq
            pkgs.openssh
            pkgs.unixtools.ps
          ]
        }
        export URL=${lib.escapeShellArg (if ofLab then lab.repo.url else cfg.url)}
        export SIGNERS=${
          pkgs.writeText "neusis-allowed-signers" (
            lib.concatMapStrings (s: "${s.principal} namespaces=\"git\" ${s.key}\n") cfg.signers
          )
        }
        ${deployKey.gitEnvironment}${builtins.readFile ./job-started.sh}
      '';
      # what a service runs, by a path that a switch does not change
      serve = pkgs.writeShellScript "neusis-runner-serve" ''
        export PATH=${path}
        export NEUSIS_RUNNER_CONFIG=${settings} NEUSIS_RUNNER_SERVED=$0
        ${lib.optionalString verifies "export ACTIONS_RUNNER_HOOK_JOB_STARTED=${jobStarted}"}
        exec ${lib.getExe program} serve "$@"
      '';
      served = "${config.xdg.configHome}/neusis/runner-serve";

      settings = pkgs.writeText "neusis-runner" (
        lib.concatStrings (
          lib.mapAttrsToList (n: v: "${n}=${lib.escapeShellArg (toString v)}\n") {
            URL = cfg.url;
            NAME = cfg.name;
            LABELS = lib.concatStringsSep "," cfg.labels;
            COUNT = cfg.count;
            STATE = cfg.stateDir;
            LISTENER = "${cfg.package}/bin/Runner.Listener";
          }
        )
      );

      # `owner/repository` on GitHub, from any way of writing its url
      github =
        url:
        let
          m = builtins.match "(https://|ssh://git@|git@)github.com[/:]([^/]+/[^/]+)" (
            lib.removeSuffix ".git" url
          );
        in
        if m == null then null else lib.elemAt m 1;

      runners = map (n: {
        inherit n;
        unit = "neusis-runner" + lib.optionalString (n > 1) "-${toString n}";
      }) (lib.range 1 cfg.count);

      # the machine's nix, wherever it is, after what a job may count on; and one of ours where it
      # has none, as in a proot home, before whatever its distribution calls nix
      path = lib.concatStringsSep ":" [
        (lib.makeBinPath cfg.packages)
        "${config.home.homeDirectory}/.nix-profile/bin"
        "/etc/profiles/per-user/${config.home.username}/bin"
        "/run/current-system/sw/bin"
        "/nix/var/nix/profiles/default/bin"
        (lib.makeBinPath [ pkgs.nix ])
        "/usr/bin"
        "/bin"
        "/usr/sbin"
        "/sbin"
      ];
    in
    {
      imports = [
        self.homeModules.context
        self.homeModules.cli
      ];

      options.neusis.runner = {
        enable = lib.mkEnableOption "GitHub Actions runners that run jobs as this account";
        url = lib.mkOption {
          type = lib.types.str;
          default =
            let
              repo = if lab == null || lab.repo.url == null then null else github lab.repo.url;
            in
            if repo == null then
              throw "neusis.runner.url: not set, and there is no lab with a repository on GitHub to take it from"
            else
              "https://github.com/${repo}";
          defaultText = lib.literalMD "the lab's `repo.url`, as its page on GitHub";
          example = "https://github.com/example/fleet";
          description = "The repository (or organization) whose jobs are run.";
        };
        name = lib.mkOption {
          type = lib.types.str;
          default =
            if host != null then
              host.name
            else
              throw "neusis.runner.name: not set, and this home is on no machine of a lab";
          defaultText = lib.literalMD "the machine's name";
          description = "What the first runner is called; the others are `<name>-2` and so on.";
        };
        labels = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ system ];
          defaultText = lib.literalMD "the platform, as nix names it";
          example = [
            "x86_64-linux"
            "kvm"
          ];
          description = ''
            What a workflow chooses the runner by, besides GitHub's own (`self-hosted`, `Linux`…).
            They are given at registration: after a change, `neusis runner remove` and `register`.
          '';
        };
        count = lib.mkOption {
          type = lib.types.ints.positive;
          default = 1;
          description = "How many runners, each taking one job at a time.";
        };
        package = lib.mkPackageOption pkgs "github-runner" { };
        packages = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [
            pkgs.bashInteractive
            pkgs.coreutils
            pkgs.curl
            pkgs.findutils
            pkgs.gawk
            pkgs.gh
            pkgs.git
            pkgs.gnugrep
            pkgs.gnused
            pkgs.gnutar
            pkgs.gzip
            pkgs.jq
            pkgs.openssh
          ];
          defaultText = lib.literalMD "bash, the usual text and file tools, git, gh, jq, curl, ssh";
          description = "What is on a job's PATH, before the machine's own programs, nix among them.";
        };
        stateDir = lib.mkOption {
          type = lib.types.str;
          default = "${config.xdg.stateHome}/neusis/runner";
          defaultText = lib.literalExpression ''"''${config.xdg.stateHome}/neusis/runner"'';
          description = "The runners' registrations, and where their jobs run.";
        };
        signers = lib.mkOption {
          type = lib.types.listOf lib.types.attrs;
          default = if ofLab then lab.signers else [ ];
          defaultText = lib.literalMD "the lab's `signers`, for the lab's repository";
          description = ''
            Whose signature a commit needs before its jobs run here, each `{ principal; key; }`.
            Empty checks nothing.
          '';
        };
        inherit (deployKey.options) deployKeyFile knownHosts;
        services = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          readOnly = true;
          default = map (r: r.unit) runners;
          defaultText = lib.literalMD "`neusis-runner`, `neusis-runner-2`…";
          description = "The runners' services, for `neusis.proot-home.services`.";
        };
      };

      config = lib.mkMerge [
        # the key to a private repository, to see who signed a job's commit
        (lib.optionalAttrs (options ? age) {
          age.secrets = lib.mkIf (cfg.enable && verifies) deployKey.secrets;
        })
        (lib.mkIf cfg.enable {
          neusis.cli.enable = true;
          home.packages = [ program ];
          xdg.configFile."neusis/runner".source = settings;
          xdg.configFile."neusis/runner-serve".source = serve;

          systemd.user.services = lib.mkIf (!isDarwin) (
            lib.listToAttrs (
              map (
                r:
                lib.nameValuePair r.unit {
                  Unit = {
                    Description = "GitHub Actions runner ${toString r.n} for ${cfg.url}";
                  };
                  Service = {
                    ExecStart = "${served} ${toString r.n}";
                    Restart = "always";
                    RestartSec = 10;
                  };
                  Install.WantedBy = [ "default.target" ];
                }
              ) runners
            )
          );

          launchd.agents = lib.mkIf isDarwin (
            lib.listToAttrs (
              map (
                r:
                lib.nameValuePair r.unit {
                  enable = true;
                  config = {
                    ProgramArguments = [
                      served
                      (toString r.n)
                    ];
                    RunAtLoad = true;
                    KeepAlive = true;
                    ThrottleInterval = 30;
                    # a stopped runner ends its job first
                    ExitTimeOut = 60;
                    StandardOutPath = "${config.home.homeDirectory}/Library/Logs/${r.unit}.log";
                    StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/${r.unit}.log";
                  };
                }
              ) runners
            )
          );
        })
      ];
    };
}

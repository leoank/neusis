# home-manager's systemd user services as dinit services, for homes without systemd
# (homeModules/proot-home.nix; dinit chosen in EXP-20261207-k9yf4e). Translates the subset
# that maps faithfully and reports everything else as a problem, which the module turns into a
# failed assertion: nothing is dropped silently.
#
#   Service  ExecStart, ExecStartPre, Environment, EnvironmentFile, WorkingDirectory,
#            Type (simple, exec -> process; oneshot -> scripted), RemainAfterExit,
#            Restart (no, always -> yes, on-failure), RestartSec -> restart-delay
#   Unit     Requires -> depends-on, Wants -> waits-for, After -> after, for the services
#            translated with it; targets are dropped, and so are the units the launcher does
#            itself (`handled`: agenix, mounted before dinit starts). Description, Documentation
#            and home-manager's X-* keys are ignored, and so is Install (`names` chooses).
#   %h %u %% everywhere, %t (XDG_RUNTIME_DIR) in commands. ${VAR} in a command is expanded at
#   start from the service's environment, inside quotes too, as systemd does (agenix's secret
#   paths are ${XDG_RUNTIME_DIR}/agenix/<name>, often inside a quoted `bash -c`).
{
  lib,
  pkgs,
  units, # config.systemd.user.services
  names, # the services to translate
  home,
  user,
  logDir,
  handled ? [ "agenix.service" ],
}:
let
  serviceKeys = [
    "ExecStart"
    "ExecStartPre"
    "Environment"
    "EnvironmentFile"
    "WorkingDirectory"
    "Type"
    "RemainAfterExit"
    "Restart"
    "RestartSec"
  ];
  unitKeys = [
    "Description"
    "Documentation"
    "After"
    "Wants"
    "Requires"
  ];
  set = v: v != null && v != [ ] && v != "";
  list = v: if set v then lib.toList v else [ ];
  # keys a section sets, apart from home-manager's X-* bookkeeping
  setKeys = sec: lib.filter (k: !(lib.hasPrefix "X-" k) && set sec.${k}) (builtins.attrNames sec);

  badSpecifiers =
    allowed: s:
    lib.unique (
      map lib.head (
        lib.filter (c: lib.isList c && !(lib.elem (lib.head c) allowed)) (builtins.split "%(.)" s)
      )
    );
  specs = lib.replaceStrings [ "%%" "%h" "%u" ] [ "%" home user ];
  execSpecs = s: lib.replaceStrings [ "%t" ] [ "\${XDG_RUNTIME_DIR}" ] (specs s);
  # a command line for bash, prefixed (`exec `); with ${VAR} in it, expanded first by `_sd`
  command =
    prefix: l:
    let
      c = execSpecs l;
    in
    if lib.hasInfix "\${" c then ''eval "${prefix}$(_sd ${lib.escapeShellArg c})"'' else prefix + c;
  # systemd's ${VAR}: replaced by the variable's value wherever it stands, before bash parses
  expandVars = ''
    _sd() {
      local s=$1 o= m n
      while [[ $s =~ \$\{([A-Za-z_][A-Za-z0-9_]*)\} ]]; do
        m=''${BASH_REMATCH[0]} n=''${BASH_REMATCH[1]}
        o+=''${s%%"$m"*}''${!n-}
        s=''${s#*"$m"}
      done
      printf '%s' "$o$s"
    }
  '';

  deps = u: k: list (u.Unit.${k} or null);
  isOurs = d: lib.hasSuffix ".service" d && lib.elem (lib.removeSuffix ".service" d) names;
  dropped = d: lib.hasSuffix ".target" d || lib.elem d handled;

  problemsOf =
    name:
    let
      u = units.${name};
      s = u.Service or { };
      type = s.Type or null;
      restart = s.Restart or null;
      starts = list (s.ExecStart or null);
      lines = starts ++ list (s.ExecStartPre or null);
      env =
        list (s.Environment or null)
        ++ list (s.EnvironmentFile or null)
        ++ list (s.WorkingDirectory or null);
    in
    if !(units ? ${name}) then
      [ "is not a systemd.user.services entry" ]
    else
      map (k: "Service.${k} is not translated") (lib.subtractLists serviceKeys (setKeys s))
      ++ map (k: "Unit.${k} is not translated") (lib.subtractLists unitKeys (setKeys (u.Unit or { })))
      ++ lib.optional (
        !(lib.elem type [
          null
          "simple"
          "exec"
          "oneshot"
        ])
      ) "Type=${toString type} is not translated"
      ++ lib.optional (
        !(lib.elem restart [
          null
          "no"
          "always"
          "on-failure"
        ])
      ) "Restart=${toString restart} is not translated"
      ++ lib.optional (
        set (s.RestartSec or null) && !(builtins.isInt s.RestartSec)
      ) "RestartSec is not a whole number of seconds"
      ++ lib.optional (
        type != "oneshot" && builtins.length starts != 1
      ) "needs exactly one ExecStart (it has ${toString (builtins.length starts)})"
      ++ lib.optional (starts == [ ]) "has no ExecStart"
      ++ map (l: "command prefix in `${l}` is not translated") (
        lib.filter (
          l:
          lib.elem (builtins.substring 0 1 l) [
            "-"
            "@"
            "+"
            "!"
            ":"
          ]
        ) lines
      )
      ++ map (c: "specifier %${c} is not translated") (
        lib.unique (
          lib.concatMap (badSpecifiers [
            "%"
            "h"
            "u"
            "t"
          ]) lines
          ++ lib.concatMap (badSpecifiers [
            "%"
            "h"
            "u"
          ]) env
        )
      )
      ++ map (d: "depends on ${d}, which neither dinit nor the launcher runs") (
        lib.filter (d: !(isOurs d) && !(dropped d)) (
          lib.unique (deps u "After" ++ deps u "Wants" ++ deps u "Requires")
        )
      );

  scriptOf =
    name:
    let
      s = units.${name}.Service;
      oneshot = (s.Type or null) == "oneshot";
      cmds = list (s.ExecStartPre or null) ++ list s.ExecStart;
      envFile =
        f:
        if lib.hasPrefix "-" f then
          "[ -r ${lib.escapeShellArg (specs (lib.removePrefix "-" f))} ] && . ${lib.escapeShellArg (specs (lib.removePrefix "-" f))}"
        else
          ". ${lib.escapeShellArg (specs f)}";
    in
    ''
      # ${name}.service of home-manager, under dinit (homeModules/proot-home.nix)
      ${lib.optionalString oneshot "set -e"}
      ${lib.optionalString (lib.any (l: lib.hasInfix "\${" (execSpecs l)) cmds) expandVars}
      ${lib.concatMapStringsSep "\n" (e: "export ${lib.escapeShellArg (specs e)}") (
        list (s.Environment or null)
      )}
      ${lib.optionalString (set (s.EnvironmentFile or null)) ''
        set -a
        ${lib.concatMapStringsSep "\n" envFile (list s.EnvironmentFile)}
        set +a
      ''}
      ${lib.optionalString (set (
        s.WorkingDirectory or null
      )) "cd ${lib.escapeShellArg (specs s.WorkingDirectory)}"}
      ${lib.concatMapStringsSep "\n" (command "") (list (s.ExecStartPre or null))}
      ${
        if oneshot then
          lib.concatMapStringsSep "\n" (command "") (list s.ExecStart)
        else
          command "exec " (lib.head (list s.ExecStart))
      }
    '';
  wrapper = name: pkgs.writeShellScript "dinit-${name}" (scriptOf name);

  textOf =
    name:
    let
      u = units.${name};
      s = u.Service;
      oneshot = (s.Type or null) == "oneshot";
      ours = k: map (lib.removeSuffix ".service") (lib.filter isOurs (deps u k));
      restart =
        {
          "always" = "yes";
          "on-failure" = "on-failure";
        }
        .${s.Restart or "no"} or "no";
    in
    lib.concatStringsSep "\n" (
      [
        "# ${name}.service of home-manager (homeModules/proot-home.nix)"
        "type = ${if oneshot then "scripted" else "process"}"
        "command = ${wrapper name}"
      ]
      ++ map (d: "depends-on = ${d}") (ours "Requires")
      ++ map (d: "waits-for = ${d}") (ours "Wants")
      ++ map (d: "after = ${d}") (ours "After")
      ++ lib.optionals (!oneshot) (
        [ "restart = ${restart}" ]
        ++ lib.optional (set (s.RestartSec or null)) "restart-delay = ${toString s.RestartSec}"
      )
      ++ [ "logfile = ${logDir}/${name}.log" ]
    )
    + "\n";
in
rec {
  problems = lib.filterAttrs (_: p: p != [ ]) (lib.genAttrs names problemsOf);
  # each service's wrapper script, as text
  scripts = lib.genAttrs names scriptOf;
  # `boot` starts at dinit's start and waits for every service, so one failing does not stop it
  texts = lib.genAttrs names textOf // {
    boot =
      lib.concatStringsSep "\n" (
        [
          "# what dinit starts: every service of the home (homeModules/proot-home.nix)"
          "type = internal"
        ]
        ++ map (n: "waits-for = ${n}") names
      )
      + "\n";
  };
  dir = pkgs.linkFarm "neusis-dinit-services" (
    lib.mapAttrsToList (name: text: {
      inherit name;
      path = pkgs.writeText "dinit-${name}" text;
    }) texts
  );
}

# The lab: its people and what each may do. The machine is server.nix.
let
  site = import ./site.nix;

  # what everyone who computes here gets; a user adds bundles of their own
  labUser =
    { pkgs, ... }:
    {
      home.packages = [
        pkgs.nvitop # who is using which GPU
        pkgs.ripgrep
      ];
      neusis.supercharged-git.enable = true;
    };
in
{
  flake.neusis.users = {
    alice = {
      fullName = "Alice Example";
      sshKeys = [ ./keys/alice.pub ];
      homes.${site.hostName} = [
        labUser
        {
          neusis.supercharged-git = {
            userName = "Alice Example";
            userEmail = "alice@example.org";
          };
        }
      ];
    };
    bob = {
      fullName = "Bob Example";
      sshKeys = [ ./keys/bob.pub ];
      homes.${site.hostName} = [
        labUser
        {
          neusis.supercharged-git = {
            userName = "Bob Example";
            userEmail = "bob@example.org";
          };
        }
      ];
    };
    carol = {
      fullName = "Carol Example";
      sshKeys = [ ./keys/carol.pub ];
    };
    dave = {
      fullName = "Dave Example";
      sshKeys = [ ./keys/dave.pub ];
    };
  };

  flake.neusis.labs.example = {
    homeStateVersion = "26.11";

    access = {
      roles = {
        admin = [
          "login"
          "sudo"
          "nix-trusted"
          "data"
          "containers"
          "virt"
          "ipmi"
        ];
        member = [
          "login"
          "data"
          "containers"
        ];
        guest = [ "login" ];
      };
      bindings = [
        {
          users = [ "alice" ];
          role = "admin";
        }
        {
          users = [
            "bob"
            "carol"
          ];
          role = "member";
        }
        {
          users = [ "dave" ];
          role = "guest";
        }
      ];
      # Carol has left. Her account is closed and her data stays, until an administrator runs
      # `neusis data archive carol` on the server and takes her out here.
      forbids = [
        {
          users = [ "carol" ];
          permission = "login";
        }
      ];
    };
  };
}

# T2: gclb (modules/supercharged-git/gclb/) against a local file:// bare upstream
# inside the build sandbox. Verifies upstream tracking on the initial
# worktree, DWIM tracking on future worktrees, push.autoSetupRemote on
# new branches, and shallow (--depth 1) clones.
{ ... }:
{
  perSystem =
    {
      pkgs,
      config,
      ...
    }:
    {
      checks.gclb-cases =
        pkgs.runCommand "gclb-cases"
          {
            nativeBuildInputs = [
              config.packages.gclb
              pkgs.git
            ];
          }
          ''
            set -euo pipefail
            export HOME=$TMPDIR/home
            mkdir -p "$HOME"
            git config --global user.name "Test User"
            git config --global user.email "test@example.com"
            git config --global init.defaultBranch main

            # 1. Seed a bare upstream repo with `main` and `feature-x`.
            git init --bare "$TMPDIR/upstream.git"
            git clone "$TMPDIR/upstream.git" "$TMPDIR/seed"
            (
              cd "$TMPDIR/seed"
              echo "init" > README.md
              git add README.md
              git commit -m "initial"
              git push -u origin main
              git checkout -b feature-x
              echo "feat" > feat.txt
              git add feat.txt
              git commit -m "feature"
              git push -u origin feature-x
            )
            # Ensure upstream HEAD points at main.
            git -C "$TMPDIR/upstream.git" symbolic-ref HEAD refs/heads/main

            # 2. Clone via gclb.
            mkdir -p "$TMPDIR/work"
            (
              cd "$TMPDIR/work"
              gclb "file://$TMPDIR/upstream.git"
            )

            REPO="$TMPDIR/work/upstream"
            test -d "$REPO/.bare"
            test -f "$REPO/.git"
            test -d "$REPO/main"

            # 3. Initial worktree: upstream tracking, git pull, git push, repo config.
            test "$(git -C "$REPO/main" rev-parse --abbrev-ref --symbolic-full-name '@{u}')" = "origin/main"
            test "$(git -C "$REPO/main" config --get push.autoSetupRemote)" = "true"
            test "$(git -C "$REPO/main" config --get worktree.guessRemote)" = "true"
            test "$(git -C "$REPO/main" config --get-all remote.origin.fetch)" = "+refs/heads/*:refs/remotes/origin/*"

            # Advance upstream and verify plain `git pull` works.
            (
              cd "$TMPDIR/seed"
              git checkout main
              echo "upstream-update" >> README.md
              git commit -am "upstream update"
              git push
            )
            git -C "$REPO/main" pull
            grep -q "upstream-update" "$REPO/main/README.md"

            # Commit locally and verify plain `git push` works.
            (
              cd "$REPO/main"
              echo "local-update" >> README.md
              git commit -am "local update"
              git push
            )

            # 4. Existing remote branch worktree DWIM-tracks origin/feature-x.
            git -C "$REPO" worktree add feature-x
            test "$(git -C "$REPO/feature-x" rev-parse --abbrev-ref --symbolic-full-name '@{u}')" = "origin/feature-x"
            git -C "$REPO/feature-x" pull

            # 5. Brand-new branch pushes without `-u` thanks to per-repo push.autoSetupRemote.
            git -C "$REPO" worktree add -b new-branch new-branch
            (
              cd "$REPO/new-branch"
              echo "new" > new.txt
              git add new.txt
              git commit -m "new branch"
              git push
              test "$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}')" = "origin/new-branch"
            )

            # 6. Shallow clone (--depth 1) preserves upstream tracking without failing.
            (
              cd "$TMPDIR/work"
              gclb "file://$TMPDIR/upstream.git" -l "$TMPDIR/work/shallow/.bare" --depth 1
            )
            test "$(git -C "$TMPDIR/work/shallow/main" rev-parse --abbrev-ref --symbolic-full-name '@{u}')" = "origin/main"
            git -C "$TMPDIR/work/shallow/main" pull

            touch "$out"
          '';
    };
}

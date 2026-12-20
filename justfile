set positional-arguments

host := `uname -n`
checks := ".#checks.x86_64-linux"

[private]
default:
    @just --list --unsorted

# Build without activating
build machine=host:
    nh os build -H "$1" .

# Show the package diff against the running system
diff machine=host:
    nh os build -H "$1" --diff always .

# Build and activate on this machine
switch:
    nh os switch .

# Run all flake checks
check:
    nix flake check

# Check the README index and workaround markers
check-docs:
    nix build --no-link "{{checks}}.docs"

check-host machine=host:
    nix build --no-link "{{checks}}.eval-$1" "{{checks}}.system-$1"

check-theme machine=host:
    nix build --no-link "{{checks}}.system-$1"

check-shell machine=host user="lex":
    nix build --no-link "{{checks}}.hyprland-$1-$2" "{{checks}}.quickshell-$1-$2" "{{checks}}.quickshell-behavior"

check-provider name:
    nix build --no-link ".#omp-provider-$1"

fmt:
    nix fmt .

# The tools Ceres is built, tested and proved with, for `nix develop` (or
# direnv's `use flake`, see .envrc). flake.lock pins each of them: updating
# one is a commit.
#
#   nix develop                 enter the shell
#   nix flake update nixpkgs    move the nixpkgs tools forward
#
# What is not here:
#
# - Rust itself. rustup is, and installs the toolchains: the one
#   rust-toolchain.toml pins for ceres (on first use, with llvm-tools for
#   coverage), and the nightlies Kani asks for. nixpkgs's rustup patches
#   the toolchains it downloads to run on NixOS.
# - Kani, which `cargo install` builds and `cargo kani setup` completes by
#   downloading CBMC; on NixOS those binaries need programs.nix-ld. The shell
#   checks that the installed version is kaniVersion below. It installs in
#   KANI_HOME ($HOME/.kani), which kani.sh follows. nixpkgs has no Kani
#   (checked 2026-12): a package would build kani-compiler against its
#   pinned nightly's rustc-dev and lay out KANI_HOME in the store, to redo
#   at each upgrade, for what one `cargo install` per machine does.
# - Lean, which elan installs at the version lean/lean-toolchain names.
{
  description = "Ceres: the tools to build, test and prove it";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Charon and Aeneas at the nightly lean/translate.sh and lean/lakefile.toml
    # name. Aeneas's flake pins the Charon it is built with (5376a9cf, the
    # commit translate.sh names), so both come from it. Its nixpkgs is left
    # its own: the pair is built as Aeneas tests it.
    aeneas.url = "github:AeneasVerif/aeneas/nightly-2026.11.26-69280e0";
  };

  outputs =
    { nixpkgs, aeneas, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      # The version verify/kani/kani.sh's verdicts are run with. Change it
      # with the verdicts: `cargo install --locked kani-verifier --version
      # <it>` and `cargo kani setup`, then `verify/kani/kani.sh rerun` what it
      # should.
      kaniVersion = "0.68.0";

      # kani.sh's solver, whose version is in every harness's program hash:
      # 4.0.5 (verify/kani/README.md says why), which the nixpkgs locked here
      # has not. Drop the override with a nixpkgs that has it.
      kissat = pkgs.kissat.overrideAttrs {
        version = "4.0.5";
        src = pkgs.fetchFromGitHub {
          owner = "arminbiere";
          repo = "kissat";
          tag = "rel-4.0.5";
          hash = "sha256-Jpn6hMoyoHXCrDBpK9kePKWktdv/+b6G2TKuy803Txk=";
        };
      };

      # rumdl and tombi at the versions .github/workflows/lint.yml pins, from
      # their releases (nixpkgs has others, which format differently).
      release =
        {
          pname,
          version,
          url,
          hash,
          bin,
        }:
        pkgs.stdenvNoCC.mkDerivation {
          inherit pname version;
          src = pkgs.fetchurl { inherit url hash; };
          sourceRoot = ".";
          installPhase = ''
            install -Dm755 ${bin} $out/bin/${pname}
          '';
        };
      rumdl = release rec {
        pname = "rumdl";
        version = "0.3.7";
        url = "https://github.com/rvben/rumdl/releases/download/v${version}/rumdl-v${version}-x86_64-unknown-linux-musl.tar.gz";
        hash = "sha256-d/IrhAjbED45oia/gD40/9/JdVUPj3knaz85c47Cw+U=";
        bin = "rumdl";
      };
      tombi = release rec {
        pname = "tombi";
        version = "1.11.3";
        url = "https://github.com/tombi-toml/tombi/releases/download/v${version}/tombi-cli-${version}-x86_64-unknown-linux-musl.tar.gz";
        hash = "sha256-NmciedBfCTRV8B+lonmajMIWKpGVy7sj8PjREH0N5Jc=";
        bin = "tombi-cli-${version}-x86_64-unknown-linux-musl/tombi";
      };

      # What winit, wgpu and glow open at run time (ceres-winit, ceres-egui).
      runtimeLibs = with pkgs; [
        libGL
        libxkbcommon
        vulkan-loader
        wayland
        libx11
        libxcursor
        libxi
        libxrandr
      ];
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          # Rust (see above), and what CI runs on it.
          rustup
          cargo-nextest
          cargo-llvm-cov
          cargo-deny
          # The Python scripts' lint, format and types (verify/agents/,
          # verify/probe/; verify/changed.sh runs them).
          ruff
          ty
          # Where ceres spends its time (ceres-test-runner/bench.sh): the
          # kernel's perf_event_paranoid of 2 lets it sample one's own
          # processes in user space.
          perf

          # The frontends' libraries (ceres-std's gamepads, gilrs, take
          # libudev).
          pkg-config
          gtk4
          libadwaita
          alsa-lib
          udev

          # The boot ROMs and the test ROMs (ceres-test-runner's build.rs
          # downloads the collection with curl and unzips it).
          rgbds
          unzip

          # hdl/: dmg-sim on Icarus (13, which smoke.sha256 was taken
          # with), the readable model on nvc, the knowledge base on Soufflé,
          # and the VHDL language server editors run (vhdl_ls.toml). The C
          # compiler (runts.c, the Gambatte oracle), make, awk, sed, grep and
          # coreutils come with mkShell.
          iverilog
          nvc
          souffle
          vhdl-ls
          # kani.sh's solver (verify/kani/kissat-unsat); pgrep (procps) tells
          # it whether a run is going, taskset (util-linux) takes KANI_CORES.
          # Its memory cap is the host's systemd-run.
          kissat
          procps
          util-linux

          # lean/: elan installs Lean; Lake fetches with git and curl.
          elan
          git
          curl
          aeneas.packages.${system}.charon
          aeneas.packages.${system}.aeneas
          # The Lean language server's MCP for Claude Code (.mcp.json):
          # uvx runs lean-lsp-mcp on this Python (UV_PYTHON_DOWNLOADS
          # below: uv's own builds do not run on NixOS).
          uv
          python3

          # The Markdown, TOML and shell linters.
          rumdl
          tombi
          shellcheck
          # The paper on the proof (doc/paper/; verify/changed.sh compiles it),
          # with the Typst package it draws its diagrams with, so that no
          # compile downloads it. Its font is TYPST_FONT_PATHS below.
          (typst.withPackages (p: [ p.fletcher ]))
        ];

        LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath runtimeLibs;
        # The allocator kani.sh runs CBMC with (verify/kani/src/main.rs's
        # Config::preload): on a glue and a CPU harness, a sixth less time
        # than with glibc's and a tenth less memory.
        KANI_PRELOAD = "${pkgs.jemalloc}/lib/libjemalloc.so";
        UV_PYTHON_DOWNLOADS = "never";
        # Computer Modern's typewriter face, for the paper's code: Typst has the
        # others built in.
        TYPST_FONT_PATHS = "${pkgs.newcomputermodern}";

        shellHook = ''
          # cargo install's binaries (Kani), after the shell's own tools.
          export PATH="$PATH:''${CARGO_HOME:-$HOME/.cargo}/bin"

          kani=$(cargo kani --version 2>/dev/null | awk '/^Kani/ { print $4 }')
          if [ -z "$kani" ]; then
            echo "ceres: no Kani: cargo install --locked kani-verifier --version ${kaniVersion} && cargo kani setup" >&2
          elif [ "$kani" != "${kaniVersion}" ]; then
            echo "ceres: Kani is $kani, flake.nix pins ${kaniVersion}" >&2
          fi
          unset kani
        '';
      };
    };
}
